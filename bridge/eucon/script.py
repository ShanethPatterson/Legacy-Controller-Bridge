"""Surface-side handshake replayed from a local iPad capture, re-personalized for the bridge.

The bytes come from the user's own capture at runtime (captures/ is not committed). Identity fields
(surface ID, IP, name) are swapped for the bridge's own.
"""

from __future__ import annotations

import socket
import struct
from collections import defaultdict
from dataclasses import dataclass, replace
from pathlib import Path

import dpkt
from dpkt.utils import inet_to_str

from bridge.constants import (
    GREETING_LEN, INIT_WINDOW_S, IPAD_LMAC, SURFACE_GOODBYE, SURFACE_NAME_PREFIX, USER_ACTION_KNOB_KINDS,
    SESSION_OBJECT_PARAMS, USER_ACTION_PARAMS,
)
from bridge.eucon.framing import iter_messages

GREETING_LEAD = bytes.fromhex("00031c")
CONTROL_LEAD = 0x82
KNOB_LEAD = 0x8D
HELLO_REPLY_LEAD = 0x0B
# Replayed message groups by lead byte, for bisecting what EuControl actually needs (docs/handshake-synthesis.md).
REPLAY_GROUPS = {"state": 0x00, "descriptor": 0x0D, "controls": 0x82, "slots": 0x88, "views": 0x8D}


@dataclass(frozen=True)
class SurfaceScript:
    greeting: bytes
    reply: bytes
    init: list[bytes]
    tail: list[bytes]                  # everything the surface sent after the init window
    lmac: bytes
    ip: bytes

    @property
    def name(self) -> bytes:
        return surface_name(self.lmac).encode()


def surface_name(lmac: bytes) -> str:
    return SURFACE_NAME_PREFIX + lmac[-2:].hex().upper()


def _surface_streams(path: Path) -> list[tuple[str, list[tuple[float, bytes]]]]:
    """(surface IP, [(ts, segment)] in order) for each surface->host stream that starts with a greeting."""
    segs: dict[tuple, dict[int, tuple[float, bytes]]] = defaultdict(dict)
    isn: dict[tuple, int] = {}
    with open(path, "rb") as f:
        for ts, buf in dpkt.pcap.UniversalReader(f):
            ip = dpkt.ethernet.Ethernet(buf).data
            if not isinstance(ip, dpkt.ip.IP) or not isinstance(ip.data, dpkt.tcp.TCP):
                continue
            tcp, key = ip.data, (inet_to_str(ip.src), ip.data.sport, ip.data.dport)
            if tcp.flags & dpkt.tcp.TH_SYN:
                isn[key] = tcp.seq + 1
            elif tcp.data:
                segs[key].setdefault(tcp.seq, (ts, bytes(tcp.data)))
    out = []
    for key, by_seq in segs.items():
        pos, ordered = isn.get(key), []
        while pos in by_seq:
            ordered.append(by_seq[pos])
            pos += len(by_seq[pos][1])
        if ordered and ordered[0][1].startswith(GREETING_LEAD):
            out.append((key[0], ordered))
    return out


def is_user_action(msg: bytes) -> bool:
    """True for things a person did on the recorded surface, and for per-track subscriptions (they name the
    recording's object ids; the server subscribes the live ones). None of these may be replayed."""
    if msg == SURFACE_GOODBYE:          # replaying the app's goodbye makes EuControl drop the connection
        return True
    if msg[0] == CONTROL_LEAD:
        return struct.unpack_from("!I", msg, 8)[0] in USER_ACTION_PARAMS | SESSION_OBJECT_PARAMS
    return msg[0] == KNOB_LEAD and msg[1] in USER_ACTION_KNOB_KINDS


def load(path: str | Path, drop_binding: bool = False, drop_groups: frozenset[str] = frozenset()) -> SurfaceScript:
    streams = _surface_streams(Path(path))
    if not streams:
        raise ValueError(f"{path}: no surface data connection with a greeting (needs the SYN)")
    surface_ip, segments = streams[0]
    data, starts = b"", []
    for ts, seg in segments:
        starts.append((len(data), ts))
        data += seg
    ts_of = lambda off: max(t for o, t in starts if o <= off)
    messages = [(ts_of(off), msg) for off, msg in iter_messages(data)]
    reply_ts, reply = next((t, m) for t, m in messages if m[0] == HELLO_REPLY_LEAD)
    messages = [(t, m) for t, m in messages if not is_user_action(m)]
    if drop_binding:     # strip-binding 0x82s name objects of the recorded connection; ids differ per connection
        messages = [(t, m) for t, m in messages if m[0] != CONTROL_LEAD]
    dropped_leads = {REPLAY_GROUPS[g] for g in drop_groups}
    messages = [(t, m) for t, m in messages if m[0] not in dropped_leads]
    init = [m for t, m in messages if reply_ts < t <= reply_ts + INIT_WINDOW_S]
    tail = [m for t, m in messages if t > reply_ts + INIT_WINDOW_S]
    return SurfaceScript(data[:GREETING_LEN], reply, init, tail, IPAD_LMAC, socket.inet_aton(surface_ip))


def personalize(script: SurfaceScript, lmac: bytes, ip: bytes) -> SurfaceScript:
    """Swap surface ID, IP and name in every replayed message."""
    swaps = [(script.lmac, lmac), (script.ip, ip), (script.name, surface_name(lmac).encode())]

    def patch(msg: bytes) -> bytes:
        for old, new in swaps:
            msg = msg.replace(old, new)
        return msg

    return replace(script, reply=patch(script.reply), init=[patch(m) for m in script.init],
                   tail=[patch(m) for m in script.tail], lmac=lmac, ip=ip)


def load_window(paths: list[str | Path], surface_ip: str, start: float, end: float) -> list[bytes]:
    """Surface -> EuControl messages sent between two wall-clock timestamps, from (live) captures that
    may start mid-connection. Picks the surface's busiest stream in the window (the data connection)."""
    segs: dict[tuple, dict[int, tuple[float, bytes]]] = defaultdict(dict)
    for path in paths:
        with open(path, "rb") as f:
            try:
                for ts, buf in dpkt.pcap.UniversalReader(f):
                    if not start <= ts <= end:
                        continue
                    ip = dpkt.ethernet.Ethernet(buf).data
                    if isinstance(ip, dpkt.ip.IP) and isinstance(ip.data, dpkt.tcp.TCP) and ip.data.data \
                            and inet_to_str(ip.src) == surface_ip:
                        segs[(ip.data.sport, ip.data.dport)].setdefault(ip.data.seq, (ts, bytes(ip.data.data)))
            except dpkt.NeedData:              # live file: trailing partial record
                pass
    if not segs:
        return []
    by_seq = max(segs.values(), key=lambda d: sum(len(v[1]) for v in d.values()))
    pos, data = min(by_seq), b""
    while pos in by_seq:
        data += by_seq[pos][1]
        pos += len(by_seq[pos][1])
    return [msg for _, msg in iter_messages(data)]

