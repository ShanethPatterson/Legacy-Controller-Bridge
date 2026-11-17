"""EUCON stream framing (docs/protocol-eucon.md "Framing"): no envelope; the lead byte decides the size."""

from __future__ import annotations

import struct
from collections.abc import Iterator

# Keyed by lead byte. Verified to frame every byte of all captured iPad sessions (E1–E10).
FIXED_LEN = {0x00: 8, 0x03: 4, 0x04: 4, 0x0C: 4, 0x23: 4, 0x0A: 80, 0x82: 16, 0x83: 12, 0x8D: 20, 0x90: 52, 0x93: 12,
             0x99: 12}   # 0x99: fixed header-like message; bytes 8-11 (0x397) are not a length
LEN_FIELD = {                          # u32 BE total size at this offset
    0x80: 4, 0x84: 4, 0x88: 4, 0x89: 4, 0x87: 4, 0x8A: 4, 0x8B: 4, 0x8C: 4, 0x95: 4, 0x9A: 4, 0x9B: 4, 0x9C: 4, 0x9E: 4, 0x9F: 4, 0x0B: 4, 0x0D: 4,
    0x86: 12, 0x8E: 16, 0x8F: 20,
}
HEADER_PLUS_LEN = {0x96: (16, 12)}    # (header size, offset of u32 payload length)
MIN_MESSAGE_LEN = 4


def message_length(data: bytes, i: int) -> int | None:
    """Size of the message at data[i]; None if the lead is unknown or the message is incomplete."""
    lead = data[i]
    if lead in FIXED_LEN:
        n = FIXED_LEN[lead]
    elif lead in LEN_FIELD and i + LEN_FIELD[lead] + 4 <= len(data):
        n = struct.unpack_from("!I", data, i + LEN_FIELD[lead])[0]
    elif lead in HEADER_PLUS_LEN and i + HEADER_PLUS_LEN[lead][0] <= len(data):
        header, len_offset = HEADER_PLUS_LEN[lead]
        n = header + struct.unpack_from("!I", data, i + len_offset)[0]
    else:
        return None
    return n if MIN_MESSAGE_LEN <= n and i + n <= len(data) else None


def iter_messages(data: bytes, start: int = 0) -> Iterator[tuple[int, bytes]]:
    """Yield (offset, message) until the end or the first unframeable/incomplete message."""
    i = start
    while i < len(data) and (n := message_length(data, i)):
        yield i, data[i:i + n]
        i += n


def is_known_lead(lead: int) -> bool:
    return lead in FIXED_LEN or lead in LEN_FIELD or lead in HEADER_PLUS_LEN
