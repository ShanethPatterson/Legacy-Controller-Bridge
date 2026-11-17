"""Synthesized surface handshake: greeting + the 80-byte identity reply, nothing replayed.

Live bisection on 2026-11-16 (docs/handshake-synthesis.md) showed EuControl delivers track names, fader/mute/solo
state, meters, transport and automation with none of the replayed init/tail messages. The bridge's own subscriptions
(82 params 2/3) do the rest. The reply template is the user's own iPad reply (E1/E2 captures), kept as data: surface ID at
offset 16 and IPv4 address at 24 are filled in. Bytes 32..79 vary between iPad sessions (pointer-like values) and are
kept as captured.
"""

from __future__ import annotations

from bridge.eucon.script import SurfaceScript

GREETING = bytes.fromhex("00031c0000000000")
REPLY_TEMPLATE = bytes.fromhex(
    "0b5466070000005000151000000000ff"
    "673399cce6f30100c000027c00000000"
    "6863242d010000004063242d01000000"
    "38922d2e01000000a85d166b000003ff"
    "0000306b01000000f87ad00401000000")
REPLY_LMAC_OFFSET, REPLY_IP_OFFSET = 16, 24
TEMPLATE_LMAC = REPLY_TEMPLATE[REPLY_LMAC_OFFSET:REPLY_LMAC_OFFSET + 6]
TEMPLATE_IP = REPLY_TEMPLATE[REPLY_IP_OFFSET:REPLY_IP_OFFSET + 4]


def synthesized() -> SurfaceScript:
    """A script with nothing to replay; Surface personalizes the reply's surface ID and IP per connection."""
    return SurfaceScript(GREETING, REPLY_TEMPLATE, [], [], TEMPLATE_LMAC, TEMPLATE_IP)
