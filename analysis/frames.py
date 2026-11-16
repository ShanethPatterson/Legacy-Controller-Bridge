"""Load pcap/pcapng files into flat Frame records shared by all analysis tools."""

from __future__ import annotations

import struct
import sys
from dataclasses import dataclass
from pathlib import Path

import dpkt
from dpkt.utils import inet_to_str, mac_to_str

from constants import (
    ETHERTYPE_DCMD, ETHERTYPE_IPV4, ETHERTYPE_IPV6, IP_PROTO_NAMES,
    ETHERTYPE_NAMES, MAX_8023_LENGTH, VLAN_TPIDS,
)


@dataclass(frozen=True)
class Frame:
    ts: float
    src_mac: str
    dst_mac: str
    vlan: int | None
    ethertype: int | None          # None => 802.3/LLC frame
    payload: bytes                 # L4 payload for IP, L2 payload otherwise
    ip_proto: int | None = None
    src_ip: str | None = None
    dst_ip: str | None = None
    sport: int | None = None
    dport: int | None = None

    @property
    def is_ip(self) -> bool:
        return self.ip_proto is not None

    @property
    def flow(self) -> str:
        """Directional flow label: IP 5-tuple, or ethertype + MAC pair for raw L2."""
        if self.is_ip:
            proto = IP_PROTO_NAMES.get(self.ip_proto, str(self.ip_proto))
            src = f"{self.src_ip}:{self.sport}" if self.sport is not None else self.src_ip
            dst = f"{self.dst_ip}:{self.dport}" if self.dport is not None else self.dst_ip
            return f"{proto} {src} > {dst}"
        return f"{ethertype_name(self.ethertype)} {self.src_mac} > {self.dst_mac}"


def ethertype_name(ethertype: int | None) -> str:
    if ethertype is None:
        return "802.3/LLC"
    return ETHERTYPE_NAMES.get(ethertype, f"0x{ethertype:04x}")


def _strip_dcmd_padding(payload: bytes) -> bytes:
    # D-Command header bytes 0-1 carry the message length; the rest is Ethernet padding.
    if len(payload) < 2:
        return payload
    declared = struct.unpack_from("!H", payload)[0]
    return payload[:declared] if declared <= len(payload) else payload


def _parse_ip(ts: float, src_mac: str, dst_mac: str, vlan: int | None,
              ethertype: int, raw: bytes) -> Frame:
    ip = dpkt.ip.IP(raw) if ethertype == ETHERTYPE_IPV4 else dpkt.ip6.IP6(raw)
    l4 = ip.data
    sport = getattr(l4, "sport", None)
    dport = getattr(l4, "dport", None)
    payload = bytes(l4.data) if isinstance(l4, (dpkt.tcp.TCP, dpkt.udp.UDP)) else bytes(l4)
    return Frame(ts, src_mac, dst_mac, vlan, ethertype, payload,
                 ip.p if ethertype == ETHERTYPE_IPV4 else ip.nxt,
                 inet_to_str(ip.src), inet_to_str(ip.dst), sport, dport)


def parse_frame(ts: float, buf: bytes) -> Frame | None:
    """Parse one Ethernet frame. Returns None for runt or undecodable frames."""
    if len(buf) < 14:
        return None
    dst_mac, src_mac = mac_to_str(buf[0:6]), mac_to_str(buf[6:12])
    ethertype, offset, vlan = struct.unpack_from("!H", buf, 12)[0], 14, None
    while ethertype in VLAN_TPIDS and len(buf) >= offset + 4:
        tci, ethertype = struct.unpack_from("!HH", buf, offset)
        vlan = tci & 0x0FFF if vlan is None else vlan   # keep the outer VLAN id
        offset += 4
    raw = buf[offset:]

    if ethertype <= MAX_8023_LENGTH:
        return Frame(ts, src_mac, dst_mac, vlan, None, raw[:ethertype])
    if ethertype in (ETHERTYPE_IPV4, ETHERTYPE_IPV6):
        try:
            return _parse_ip(ts, src_mac, dst_mac, vlan, ethertype, raw)
        except (dpkt.UnpackError, struct.error):
            return Frame(ts, src_mac, dst_mac, vlan, ethertype, raw)
    if ethertype == ETHERTYPE_DCMD:
        raw = _strip_dcmd_padding(raw)
    return Frame(ts, src_mac, dst_mac, vlan, ethertype, raw)


def load(path: str | Path) -> list[Frame]:
    with open(path, "rb") as f:
        reader = dpkt.pcap.UniversalReader(f)
        if reader.datalink() != dpkt.pcap.DLT_EN10MB:
            raise ValueError(f"{path}: unsupported link type {reader.datalink()} (need Ethernet)")
        frames, skipped = [], 0
        for ts, buf in reader:
            frame = parse_frame(ts, buf)
            if frame is None:
                skipped += 1
            else:
                frames.append(frame)
    if skipped:
        print(f"[frames] {Path(path).name}: skipped {skipped} runt frame(s)", file=sys.stderr)
    return frames


def capture_label(path: str | Path) -> str:
    """Filename stem minus extension(s); by convention this is the ground-truth label."""
    name = Path(path).name
    for ext in (".pcapng", ".pcap"):
        name = name.removesuffix(ext)
    return name
