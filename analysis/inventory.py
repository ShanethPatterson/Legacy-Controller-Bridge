#!/usr/bin/env python3
"""Per-capture inventory: L2 vs IP mix, ethertypes, protocols/ports, endpoints,
discovery traffic, per-flow counts/rates, and periodic (keepalive-like) flows.

usage: python analysis/inventory.py captures/*.pcap*
"""

from __future__ import annotations

import argparse
import statistics
from collections import Counter, defaultdict
from dataclasses import dataclass

from constants import (
    BROADCAST_MAC, DISCOVERY_ETHERTYPES, DISCOVERY_PORTS, IP_PROTO_NAMES,
    KEEPALIVE_MAX_DISTINCT_SIZES, LLC_STP_SAP, PERIODIC_MAX_CV, PERIODIC_MIN_PACKETS,
)
from frames import Frame, capture_label, ethertype_name, load


@dataclass
class FlowStats:
    packets: int
    bytes: int
    duration: float
    pps: float
    sizes: Counter
    period: float | None      # median inter-arrival if periodic, else None
    keepalive: bool


def is_multicast(mac: str) -> bool:
    return int(mac[:2], 16) & 1 == 1


def discovery_kind(f: Frame) -> str | None:
    if f.is_ip:
        for port in (f.sport, f.dport):
            if (f.ip_proto, port) in DISCOVERY_PORTS:
                return DISCOVERY_PORTS[(f.ip_proto, port)]
    elif f.ethertype is None:
        if f.payload[:1] == bytes([LLC_STP_SAP]):
            return "STP"
    elif f.ethertype in DISCOVERY_ETHERTYPES:
        return DISCOVERY_ETHERTYPES[f.ethertype]
    if f.dst_mac == BROADCAST_MAC:
        return "broadcast"
    if is_multicast(f.dst_mac):
        return "multicast"
    return None


def flow_stats(frames: list[Frame]) -> FlowStats:
    times = [f.ts for f in frames]
    duration = times[-1] - times[0]
    sizes = Counter(len(f.payload) for f in frames)
    gaps = [b - a for a, b in zip(times, times[1:])]
    period = None
    if len(frames) >= PERIODIC_MIN_PACKETS:
        mean = statistics.fmean(gaps)
        if mean > 0 and statistics.pstdev(gaps) / mean < PERIODIC_MAX_CV:
            period = statistics.median(gaps)
    return FlowStats(
        packets=len(frames),
        bytes=sum(len(f.payload) for f in frames),
        duration=duration,
        pps=len(frames) / duration if duration > 0 else 0.0,
        sizes=sizes,
        period=period,
        keepalive=period is not None and len(sizes) <= KEEPALIVE_MAX_DISTINCT_SIZES,
    )


def print_counter(title: str, counter: Counter) -> None:
    print(f"  {title}:")
    for key, count in counter.most_common():
        print(f"    {count:7d}  {key}")


def endpoints(frames: list[Frame]) -> dict[str, set[str]]:
    """MAC -> set of IPs it sourced (empty set for L2-only talkers)."""
    table: dict[str, set[str]] = {}
    for f in frames:
        ips = table.setdefault(f.src_mac, set())
        if f.src_ip:
            ips.add(f.src_ip)
    return table


def print_flows(by_flow: dict[str, list[Frame]]) -> None:
    rows = sorted(((flow, flow_stats(fs)) for flow, fs in by_flow.items()),
                  key=lambda r: -r[1].packets)
    width = max(len(flow) for flow, _ in rows)
    print(f"  flows ({len(rows)}):")
    print(f"    {'flow':<{width}}  {'pkts':>6} {'bytes':>8} {'pps':>7} {'period':>8}  sizes")
    for flow, s in rows:
        period = f"{s.period:.3f}s" if s.period else "-"
        tag = " KEEPALIVE?" if s.keepalive else ""
        sizes = ",".join(f"{size}x{n}" for size, n in s.sizes.most_common(4))
        more = "…" if len(s.sizes) > 4 else ""
        print(f"    {flow:<{width}}  {s.packets:6d} {s.bytes:8d} {s.pps:7.2f} {period:>8}  {sizes}{more}{tag}")


def summarize(path: str) -> None:
    frames = load(path)
    print(f"\n=== {capture_label(path)} ===")
    if not frames:
        print("  (no frames)")
        return
    duration = frames[-1].ts - frames[0].ts
    ip_count = sum(f.is_ip for f in frames)
    vlans = Counter(f.vlan for f in frames if f.vlan is not None)
    print(f"  frames: {len(frames)}  duration: {duration:.2f}s  "
          f"IP: {ip_count}  non-IP L2: {len(frames) - ip_count}  "
          f"VLANs: {dict(vlans) or 'untagged'}")

    print_counter("ethertypes", Counter(ethertype_name(f.ethertype) for f in frames))
    ip_frames = [f for f in frames if f.is_ip]
    if ip_frames:
        print_counter("IP protocol / lowest port", Counter(
            f"{IP_PROTO_NAMES.get(f.ip_proto, f.ip_proto)} {min(f.sport, f.dport) if f.sport is not None else ''}"
            for f in ip_frames))

    print("  endpoints (MAC -> IPs):")
    for mac, ips in sorted(endpoints(frames).items()):
        print(f"    {mac}  {', '.join(sorted(ips)) or '(L2 only)'}")

    print_counter("discovery / non-unicast", Counter(
        f"{kind:<14} {f.flow}" for f in frames if (kind := discovery_kind(f))))

    by_flow: dict[str, list[Frame]] = defaultdict(list)
    for f in frames:
        by_flow[f.flow].append(f)
    print_flows(by_flow)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("captures", nargs="+")
    for path in parser.parse_args().captures:
        summarize(path)


if __name__ == "__main__":
    main()
