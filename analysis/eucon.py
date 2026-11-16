#!/usr/bin/env python3
"""EUCON stream framing: split reassembled TCP streams into messages and check coverage.

usage: python analysis/eucon.py captures/ipadctl__*.pcap [--types]
"""

from __future__ import annotations

import argparse
import struct
from collections import Counter
from collections.abc import Iterator

from constants import (
    EUCON_FIXED_LEN, EUCON_HEADER_PLUS_LEN, EUCON_LEN_FIELD, EUCON_SYNC_MIN_RUN, EUCON_SYNC_PROBE_BYTES,
)
from tcpstream import tcp_streams


def message_length(data: bytes, i: int) -> int | None:
    """Size of the message starting at data[i], or None if the lead byte is unknown or it overruns."""
    lead = data[i]
    if lead in EUCON_FIXED_LEN:
        n = EUCON_FIXED_LEN[lead]
    elif lead in EUCON_LEN_FIELD and i + EUCON_LEN_FIELD[lead] + 4 <= len(data):
        n = struct.unpack_from("!I", data, i + EUCON_LEN_FIELD[lead])[0]
    elif lead in EUCON_HEADER_PLUS_LEN and i + EUCON_HEADER_PLUS_LEN[lead][0] <= len(data):
        header, len_offset = EUCON_HEADER_PLUS_LEN[lead]
        n = header + struct.unpack_from("!I", data, i + len_offset)[0]
    else:
        return None
    return n if 4 <= n and i + n <= len(data) else None


def iter_messages(data: bytes, start: int = 0) -> Iterator[tuple[int, bytes]]:
    """Yield (offset, message) until the end or the first unframeable byte."""
    i = start
    while i < len(data) and (n := message_length(data, i)):
        yield i, data[i:i + n]
        i += n


def walk_end(data: bytes, start: int = 0) -> int:
    end = start
    for offset, msg in iter_messages(data, start):
        end = offset + len(msg)
    return end


def find_sync(data: bytes) -> int | None:
    """First offset from which framing runs cleanly; for captures that start mid-connection.
    Heuristic: zero-heavy partial data can yield a false boundary (0x00 records accept any 8 bytes)."""
    for i in range(min(EUCON_SYNC_PROBE_BYTES, len(data))):
        end = walk_end(data, i)
        if end == len(data) or end - i >= EUCON_SYNC_MIN_RUN:
            return i
    return None


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("captures", nargs="+")
    parser.add_argument("--types", action="store_true", help="print message counts per lead byte")
    args = parser.parse_args()
    totals: Counter = Counter()
    for path in args.captures:
        print(path)
        for st in tcp_streams(path):
            if not st.data:
                continue
            start = 0 if st.from_syn else find_sync(st.data)
            if start is None:
                print(f"  {st.label:<44} {len(st.data):8d} B  NO SYNC")
                continue
            kinds = Counter(msg[0] for _, msg in iter_messages(st.data, start))
            totals.update(kinds)
            end = walk_end(st.data, start)
            status = "framed" if end == len(st.data) else f"STUCK@{end} [{st.data[end:end + 8].hex(' ')}]"
            gap = "" if st.complete else f"  (TCP gap after {len(st.data)} of {st.captured_bytes} B)"
            print(f"  {st.label:<44} {len(st.data):8d} B  start {start}  {status}{gap}")
    if args.types:
        print("message counts:", {f"0x{k:02x}": v for k, v in sorted(totals.items())})


if __name__ == "__main__":
    main()
