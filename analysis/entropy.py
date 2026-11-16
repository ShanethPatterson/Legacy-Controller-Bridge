#!/usr/bin/env python3
"""EUCON gate: per-flow plaintext / compressed / encrypted verdict with evidence.

usage: python analysis/entropy.py captures/artistctl__eucontrol_launch*.pcap* [--flow SUBSTR]

Heuristics only. TCP payloads are analysed per segment (no stream reassembly),
which is enough for entropy/structure but can split TLVs across segments.
"""

from __future__ import annotations

import argparse
import math
import re
import struct
from collections import Counter, defaultdict

from constants import (
    COMPRESSION_MAGIC, CONSTANT_BYTE_RATIO, ENTROPY_COMPRESSED, ENTROPY_ENCRYPTED,
    ENTROPY_MIN_BYTES, HEADER_PROBE_BYTES, LENGTH_PREFIX_MAX_OFFSET, LENGTH_PREFIX_MIN_SHARE,
    MIN_STRING_LEN, PRINTABLE_PLAINTEXT_RATIO, TLS_CONTENT_TYPES, TLS_MAJOR_VERSION,
    TLV_HEADER_SKIPS, TLV_MIN_SHARE, TOP_STRINGS,
)
from frames import capture_label, load

ASCII_RUN = re.compile(rb"[\x20-\x7e]{%d,}" % MIN_STRING_LEN)
LENGTH_FORMATS = {"u8": "!B", "u16be": "!H", "u16le": "<H", "u32be": "!I", "u32le": "<I"}
TLV_FORMATS = {"t8/l8": ("!B", 1), "t16/l16be": ("!H", 2), "t16/l16le": ("<H", 2)}


def shannon(data: bytes) -> float:
    counts = Counter(data)
    return -sum(c / len(data) * math.log2(c / len(data)) for c in counts.values())


def printable_ratio(data: bytes) -> float:
    return sum(0x20 <= b < 0x7F or b in (9, 10, 13) for b in data) / len(data)


def length_prefixes(payloads: list[bytes]) -> list[str]:
    """Fields whose value equals payload length (minus a constant) in most packets."""
    found = []
    for name, fmt in LENGTH_FORMATS.items():
        width = struct.calcsize(fmt)
        for offset in range(LENGTH_PREFIX_MAX_OFFSET + 1):
            usable = [p for p in payloads if len(p) >= offset + width]
            if not usable:
                continue
            deltas = Counter(len(p) - struct.unpack_from(fmt, p, offset)[0] for p in usable)
            delta, hits = deltas.most_common(1)[0]
            # Require variable lengths, otherwise any constant field "matches".
            if hits / len(payloads) >= LENGTH_PREFIX_MIN_SHARE and len({len(p) for p in usable}) > 1:
                found.append(f"{name}@{offset} = len{-delta:+d}" if delta else f"{name}@{offset} = len")
    return found


def walks_as_tlv(payload: bytes, fmt: str, width: int, skip: int, inclusive: bool) -> bool:
    """True if payload[skip:] is exactly consumed by [type][len][value] records.
    inclusive: the length field counts the type+len header too."""
    if len(payload) <= skip:
        return False
    i = skip
    while i < len(payload):
        if i + 2 * width > len(payload):
            return False
        length = struct.unpack_from(fmt, payload, i + width)[0]
        step = length if inclusive else 2 * width + length
        if step < 2 * width:
            return False
        i += step
    return i == len(payload)


def tlv_patterns(payloads: list[bytes]) -> list[str]:
    found = []
    for name, (fmt, width) in TLV_FORMATS.items():
        for skip in TLV_HEADER_SKIPS:
            for inclusive in (False, True):
                share = sum(walks_as_tlv(p, fmt, width, skip, inclusive) for p in payloads) / len(payloads)
                if share >= TLV_MIN_SHARE:
                    scope = "len incl. header" if inclusive else "len of value"
                    found.append(f"{name} ({scope}) after {skip}B header ({share:.0%})")
    return found


def constant_header(payloads: list[bytes]) -> str | None:
    columns = zip(*(p[:HEADER_PROBE_BYTES] for p in payloads))
    constant = [i for i, col in enumerate(columns)
                if Counter(col).most_common(1)[0][1] / len(payloads) >= CONSTANT_BYTE_RATIO]
    return f"{len(constant)} constant byte position(s) in first {HEADER_PROBE_BYTES}: {constant[:16]}" if constant else None


def tls_share(payloads: list[bytes]) -> float:
    return sum(len(p) >= 3 and p[0] in TLS_CONTENT_TYPES and p[1] == TLS_MAJOR_VERSION
               for p in payloads) / len(payloads)


def verdict(payloads: list[bytes]) -> tuple[str, list[str]]:
    data = b"".join(payloads)
    evidence = [f"{len(payloads)} pkts, {len(data)} B"]
    if not data:
        return "no payload", evidence
    entropy, printable = shannon(data), printable_ratio(data)
    evidence.append(f"entropy {entropy:.2f} bits/byte, printable {printable:.0%}")

    strings = Counter(m.group().decode() for p in payloads for m in ASCII_RUN.finditer(p))
    if strings:
        evidence.append("strings: " + ", ".join(repr(s) for s, _ in strings.most_common(TOP_STRINGS)))
    structure = [*length_prefixes(payloads), *tlv_patterns(payloads)]
    header = constant_header(payloads)
    if header:
        structure.append(header)
    evidence += [f"structure: {s}" for s in structure]

    if (tls := tls_share(payloads)) >= LENGTH_PREFIX_MIN_SHARE:
        evidence.append(f"TLS record headers on {tls:.0%} of packets")
        return "likely ENCRYPTED (TLS)", evidence
    magic = Counter(name for p in payloads for m, name in COMPRESSION_MAGIC.items() if p.startswith(m))
    if magic:
        evidence.append(f"compression magic: {dict(magic)}")
    if len(data) < ENTROPY_MIN_BYTES:
        return "insufficient data", evidence
    if printable >= PRINTABLE_PLAINTEXT_RATIO or entropy < ENTROPY_COMPRESSED:
        return "likely PLAINTEXT", evidence
    if magic:
        return "likely COMPRESSED", evidence
    if entropy >= ENTROPY_ENCRYPTED:
        return ("likely ENCRYPTED payload inside plaintext framing" if structure
                else "likely ENCRYPTED"), evidence
    return "likely COMPRESSED (or dense binary)", evidence


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("captures", nargs="+")
    parser.add_argument("--flow", help="only flows whose label contains this substring")
    args = parser.parse_args()
    for path in args.captures:
        by_flow: dict[str, list[bytes]] = defaultdict(list)
        for f in load(path):
            if f.payload and (args.flow is None or args.flow in f.flow):
                by_flow[f.flow].append(f.payload)
        print(f"\n=== {capture_label(path)} ===")
        for flow, payloads in sorted(by_flow.items(), key=lambda kv: -sum(map(len, kv[1]))):
            label, evidence = verdict(payloads)
            print(f"\n  {flow}\n    VERDICT: {label}")
            for line in evidence:
                print(f"      - {line}")


if __name__ == "__main__":
    main()
