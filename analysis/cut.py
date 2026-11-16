#!/usr/bin/env python3
"""Slice the live capture since the previous cut into a labeled pcap and print D-Command events.

  tcpdump -i en11 -U -w captures/live.pcap 'ether proto 0x885f'    # running in background
  python analysis/cut.py LABEL [--device dcmd]    # writes captures/<device>__<LABEL>.pcap
  python analysis/cut.py --discard                # advance the cut without saving (clear noise)
  python analysis/cut.py LABEL --device artistctl --live captures/eucon_en0.pcap --live captures/eucon_en11.pcap
                                                  # several live files are merged by timestamp
"""

from __future__ import annotations

import argparse
import struct
import sys
from pathlib import Path

import dpkt

from constants import ETHERTYPE_DCMD, LIVE_CAPTURE, LIVE_MAX_HOST_LINES
from dcmd import announce_name, describe
from frames import parse_frame


def read_growing(path: str) -> list[tuple[float, bytes]]:
    """Read a pcap that tcpdump is still writing; a trailing partial record is ignored."""
    packets = []
    with open(path, "rb") as f:
        try:
            for ts, buf in dpkt.pcap.Reader(f):
                packets.append((ts, buf))
        except (dpkt.NeedData, struct.error, ValueError):
            pass
    return packets


def read_cut(state: Path) -> float:
    try:
        return float(state.read_text())
    except FileNotFoundError:
        return 0.0


def print_events(all_packets: list[tuple[float, bytes]], sliced: list[tuple[float, bytes]],
                 verbose: bool) -> None:
    names, host_lines = {}, 0
    for ts, buf in all_packets:
        f = parse_frame(ts, buf)
        if f and f.ethertype == ETHERTYPE_DCMD and (name := announce_name(f.payload)):
            names[f.src_mac] = name
    t0 = sliced[0][0]
    for ts, buf in sliced:
        f = parse_frame(ts, buf)
        if not f or f.ethertype != ETHERTYPE_DCMD:
            continue
        from_unit = f.src_mac in names
        direction = f"{names[f.src_mac]} >" if from_unit else f"> {names.get(f.dst_mac, f.dst_mac)}"
        for line in describe(f.payload):
            if not from_unit:
                host_lines += 1
                if host_lines > LIVE_MAX_HOST_LINES and not verbose:
                    continue
            print(f"{ts - t0:8.3f}  {direction:<11} {line}")
    if host_lines > LIVE_MAX_HOST_LINES and not verbose:
        print(f"  ... {host_lines - LIVE_MAX_HOST_LINES} more host->unit lines (use -v)")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("label", nargs="?")
    parser.add_argument("--device", default="dcmd", choices=("dcmd", "artistctl", "ctldesktop", "ipadctl"))
    parser.add_argument("--discard", action="store_true")
    parser.add_argument("--live", action="append", help=f"live pcap(s) to slice (default {LIVE_CAPTURE})")
    parser.add_argument("-v", "--verbose", action="store_true", help="print every host->unit line")
    args = parser.parse_args()
    if not args.label and not args.discard:
        parser.error("give a LABEL or --discard")

    live = [Path(p) for p in args.live or [LIVE_CAPTURE]]
    state = live[0].with_suffix(".cut")
    packets = sorted((pkt for path in live for pkt in read_growing(path)), key=lambda pkt: pkt[0])
    last_cut = read_cut(state)
    sliced = [(ts, buf) for ts, buf in packets if ts > last_cut]
    if not sliced:
        sys.exit("no new packets since the last cut")
    state.write_text(repr(sliced[-1][0]))
    if args.discard:
        print(f"discarded {len(sliced)} packets")
        return

    out = live[0].parent / f"{args.device}__{args.label}.pcap"
    if out.exists():
        sys.exit(f"{out} already exists; pick another label")
    with open(out, "wb") as f:
        writer = dpkt.pcap.Writer(f, linktype=dpkt.pcap.DLT_EN10MB)
        for ts, buf in sliced:
            writer.writepkt(buf, ts)
    print(f"{out}: {len(sliced)} packets, {sliced[-1][0] - sliced[0][0]:.1f}s")
    print_events(packets, sliced, args.verbose)


if __name__ == "__main__":
    main()
