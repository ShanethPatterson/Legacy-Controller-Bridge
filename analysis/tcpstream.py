"""Reassemble TCP payload streams from a pcap (IPv4, in-order, stops at the first gap)."""

from __future__ import annotations

from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path

import dpkt
from dpkt.utils import inet_to_str


@dataclass
class Stream:
    src: str
    sport: int
    dst: str
    dport: int
    data: bytes
    from_syn: bool          # True if the capture includes the SYN (stream starts at byte 0)
    captured_bytes: int     # payload bytes seen, including any past a gap

    @property
    def complete(self) -> bool:
        return len(self.data) == self.captured_bytes

    @property
    def label(self) -> str:
        return f"{self.src}:{self.sport} > {self.dst}:{self.dport}"


def tcp_streams(path: str | Path) -> list[Stream]:
    segments: dict[tuple, dict[int, bytes]] = defaultdict(dict)
    isn: dict[tuple, int] = {}
    with open(path, "rb") as f:
        for _ts, buf in dpkt.pcap.UniversalReader(f):
            try:
                ip = dpkt.ethernet.Ethernet(buf).data
            except dpkt.UnpackError:
                continue
            if not isinstance(ip, dpkt.ip.IP) or not isinstance(ip.data, dpkt.tcp.TCP):
                continue
            tcp = ip.data
            key = (inet_to_str(ip.src), tcp.sport, inet_to_str(ip.dst), tcp.dport)
            if tcp.flags & dpkt.tcp.TH_SYN:
                isn[key] = tcp.seq + 1
            elif tcp.data:
                segments[key].setdefault(tcp.seq, bytes(tcp.data))   # first copy wins over retransmits

    streams = []
    for key, segs in segments.items():
        pos, chunks = isn.get(key, min(segs)), []
        while pos in segs:
            chunks.append(segs[pos])
            pos += len(segs[pos])
        streams.append(Stream(*key, b"".join(chunks), key in isn, sum(map(len, segs.values()))))
    return streams
