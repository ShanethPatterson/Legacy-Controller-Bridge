#!/usr/bin/env python3
"""Isolate packets unique to an action capture and hexdump them byte-aligned.

  Action vs baseline:
    python analysis/diff.py BASELINE ACTION [--flow SUBSTR]

  Value sweep (captures ordered by control value, e.g. fader 0%, 50%, 100%):
    python analysis/diff.py --values CAP_0 CAP_50 CAP_100 [--baseline IDLE] [--flow SUBSTR]

A packet is "unique to the action" if its (flow, length) never appears in the
baseline, or if it differs from the baseline at a byte position that is constant
throughout the baseline. Bytes that vary in the baseline (counters, sequence
numbers) are treated as wildcards so they don't flag every packet.
"""

from __future__ import annotations

import argparse
from collections import defaultdict

from constants import (
    EPHEMERAL_PORT_MIN, HEXDUMP_WIDTH, MAX_FIELD_CANDIDATES, MAX_ROWS_PER_GROUP, VALUE_FIELD_WIDTHS,
)
from frames import Frame, capture_label, load

GroupKey = tuple[str, int]          # (stable flow, payload length)
Template = list[int | None]         # None = wildcard byte


def stable_flow(f: Frame) -> str:
    """Flow label with ephemeral ports wildcarded so flows match across captures."""
    label = f.flow
    for port in (f.sport, f.dport):
        if port is not None and port >= EPHEMERAL_PORT_MIN:
            label = label.replace(f":{port}", ":*")
    return label


def group(frames: list[Frame], flow_filter: str | None) -> dict[GroupKey, list[bytes]]:
    groups: dict[GroupKey, list[bytes]] = defaultdict(list)
    for f in frames:
        flow = stable_flow(f)
        if flow_filter is None or flow_filter in flow:
            groups[(flow, len(f.payload))].append(f.payload)
    return groups


def template(payloads: list[bytes]) -> Template:
    return [col[0] if len(set(col)) == 1 else None for col in zip(*payloads)]


def matches(tmpl: Template, payload: bytes) -> bool:
    return all(t is None or t == b for t, b in zip(tmpl, payload))


def unique_to_action(baseline: dict[GroupKey, list[bytes]],
                     action: dict[GroupKey, list[bytes]]) -> dict[GroupKey, list[bytes]]:
    templates = {key: template(p) for key, p in baseline.items()}
    unique = {}
    for key, payloads in action.items():
        tmpl = templates.get(key)
        kept = payloads if tmpl is None else [p for p in payloads if not matches(tmpl, p)]
        if kept:
            unique[key] = kept
    return unique


def varying_offsets(payloads: list[bytes]) -> set[int]:
    return {i for i, col in enumerate(zip(*payloads)) if len(set(col)) > 1}


def print_aligned(title: str, payloads: list[bytes], labels: list[str] | None = None) -> None:
    """Stack payloads row-by-row so changing offsets line up; '^^' marks varying bytes."""
    shown = payloads[:MAX_ROWS_PER_GROUP]
    labels = labels or [f"#{i}" for i in range(len(shown))]
    varying = varying_offsets(shown)
    hidden = len(payloads) - len(shown)
    print(f"\n--- {title}  (n={len(payloads)}{f', showing {len(shown)}' if hidden else ''}) ---")
    print("        " + " ".join(f"{i:02x}" for i in range(HEXDUMP_WIDTH)))
    for row in range(0, len(shown[0]), HEXDUMP_WIDTH):
        for label, p in zip(labels, shown):
            chunk = p[row:row + HEXDUMP_WIDTH]
            print(f"  {row:04x}  {chunk.hex(' '):<{HEXDUMP_WIDTH * 3}} {label}")
        marks = " ".join("^^" if i in varying else "  "
                         for i in range(row, min(row + HEXDUMP_WIDTH, len(shown[0]))))
        if marks.strip():
            print(f"        {marks}")
    if varying:
        print(f"  varying offsets: {', '.join(f'0x{o:02x}' for o in sorted(varying))}")


def field_candidates(payloads: list[bytes]) -> list[str]:
    """Integer interpretations of varying bytes that are monotonic across the ordered captures."""
    results, seen = [], set()
    length = len(payloads[0])
    starts = sorted({s for o in varying_offsets(payloads) for w in VALUE_FIELD_WIDTHS
                     for s in range(o - w + 1, o + 1) if 0 <= s and s + w <= length})
    for width in VALUE_FIELD_WIDTHS:
        for start in starts:
            if start + width > length:
                continue
            for endian, signed in (("big", False), ("little", False), ("big", True), ("little", True)):
                if width == 1 and endian == "little":
                    continue
                values = [int.from_bytes(p[start:start + width], endian, signed=signed) for p in payloads]
                if tuple(values) in seen:      # same numbers as a narrower/unsigned reading
                    continue
                diffs = [b - a for a, b in zip(values, values[1:])]
                if all(d > 0 for d in diffs) or all(d < 0 for d in diffs):
                    seen.add(tuple(values))
                    full_scale = (1 << (8 * width)) - 1
                    frac = " ".join(f"{v / full_scale:.3f}" for v in values)
                    kind = f"{'i' if signed else 'u'}{8 * width}{'' if width == 1 else endian[0] + 'e'}"
                    results.append(f"  @0x{start:02x} {kind:<6} values={values}  frac_of_full_scale=[{frac}]")
    return results[:MAX_FIELD_CANDIDATES]


def run_action_diff(baseline_path: str, action_path: str, flow_filter: str | None) -> None:
    unique = unique_to_action(group(load(baseline_path), flow_filter), group(load(action_path), flow_filter))
    print(f"{len(unique)} (flow, length) group(s) in {capture_label(action_path)} "
          f"not explained by {capture_label(baseline_path)}")
    for (flow, length), payloads in sorted(unique.items(), key=lambda kv: -len(kv[1])):
        print_aligned(f"{flow}  len={length}", payloads)


def run_value_sweep(paths: list[str], baseline_path: str | None, flow_filter: str | None) -> None:
    baseline = group(load(baseline_path), flow_filter) if baseline_path else {}
    # Last packet per group = the settled value at the end of each capture.
    settled = []
    for path in paths:
        groups = group(load(path), flow_filter)
        if baseline:
            groups = unique_to_action(baseline, groups)
        settled.append({key: payloads[-1] for key, payloads in groups.items()})
    shared = set.intersection(*(set(s) for s in settled))
    labels = [capture_label(p) for p in paths]
    print(f"{len(shared)} (flow, length) group(s) present in all {len(paths)} captures")
    for key in sorted(shared):
        payloads = [s[key] for s in settled]
        if not varying_offsets(payloads):
            continue
        print_aligned(f"{key[0]}  len={key[1]}", payloads, labels)
        candidates = field_candidates(payloads)
        print("  monotonic field candidates:" if candidates else "  no monotonic field candidates")
        print("\n".join(candidates))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("captures", nargs="+")
    parser.add_argument("--values", action="store_true", help="value-sweep mode; captures ordered by value")
    parser.add_argument("--baseline", help="idle capture to subtract in --values mode")
    parser.add_argument("--flow", help="only flows whose label contains this substring")
    args = parser.parse_args()
    if args.values:
        if len(args.captures) < 2:
            parser.error("--values needs at least 2 captures (3+ to judge monotonicity)")
        run_value_sweep(args.captures, args.baseline, args.flow)
    elif len(args.captures) == 2:
        run_action_diff(*args.captures, args.flow)
    else:
        parser.error("expected BASELINE ACTION, or --values CAP...")


if __name__ == "__main__":
    main()
