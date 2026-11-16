"""D-Command message encode/decode (docs/protocol-dcommand.md: header, records, meters)."""

from __future__ import annotations

import struct
from dataclasses import dataclass

from bridge.constants import (
    COUNTER_ADDR, COUNTER_DIGITS, COUNTER_SEPARATORS, DYN_SECTION, EQ_SECTION, ETHERTYPE_DCMD, HEADER_FORMAT,
    HEADER_LEN, KIND_DYN_METER, KIND_EQ_METER, KIND_FADER_MOTOR, KIND_RING, KIND_SEGMENTS, KIND_SWITCH, KIND_TEXT,
    METER_HEADER, METER_SLOT_LEN, METER_STRIPS, SECTION_METER_ADDR, SEVEN_SEGMENT, TEXT_CELL_CHARS, TEXT_FLAG_ON,
)

ETH_HEADER = struct.Struct("!6s6sH")


@dataclass(frozen=True)
class Message:
    src: bytes
    dst: bytes
    seq: int
    ack: int
    type: int
    count: int
    body: bytes


def encode(mtype: int, seq: int, body: bytes = b"", count: int = 0, ack: int = 0) -> bytes:
    header = struct.pack(HEADER_FORMAT, HEADER_LEN + len(body), sum(body) & 0xFFFF, seq, ack, 0, mtype, count)
    return header + body


def frame(dst: bytes, src: bytes, payload: bytes) -> bytes:
    return ETH_HEADER.pack(dst, src, ETHERTYPE_DCMD) + payload   # the NIC pads to 60 bytes


def decode(raw: bytes) -> Message | None:
    """Parse an Ethernet frame; None if it isn't a valid D-Command message."""
    if len(raw) < ETH_HEADER.size + HEADER_LEN:
        return None
    dst, src, ethertype = ETH_HEADER.unpack_from(raw)
    if ethertype != ETHERTYPE_DCMD:
        return None
    payload = raw[ETH_HEADER.size:]
    length, checksum, seq, ack, _, mtype, count = struct.unpack_from(HEADER_FORMAT, payload)
    body = payload[HEADER_LEN:length]
    if length > len(payload) or sum(body) & 0xFFFF != checksum:
        return None
    return Message(src, dst, seq, ack, mtype, count, body)


def records(body: bytes) -> list[bytes]:
    out, i = [], 0
    while i + 2 <= len(body) and body[i + 1] >= 2:
        out.append(body[i:i + body[i + 1]])
        i += body[i + 1]
    return out


def record(kind: int, a: int, b: int, value: bytes) -> bytes:
    return bytes([kind, 4 + len(value), a, b]) + value


def led(a: int, b: int, value: int | bool) -> bytes:
    """value: 0 off, 1 on, 2 flash (HYPOTHESIS); bools map to off/on."""
    return record(KIND_SWITCH, a, b, bytes([int(value)]))


def text(a: int, b: int, s: str) -> bytes:
    cell = s[:TEXT_CELL_CHARS].ljust(TEXT_CELL_CHARS).encode("latin1")
    return record(KIND_TEXT, a, b, bytes([TEXT_FLAG_ON]) + cell)


def counter(text: str) -> bytes:
    """Counter text such as "1:06.313" or "38| 2| 262", right-aligned; separators become dots."""
    glyphs, dots = [], 0
    for ch in reversed(text):
        if ch in SEVEN_SEGMENT:
            glyphs.append(SEVEN_SEGMENT[ch])
        elif ch in COUNTER_SEPARATORS and glyphs:
            dots |= 1 << (COUNTER_DIGITS - 1 - len(glyphs))   # dot bits count from the left; it sits right of a digit
    glyphs = (glyphs + [0] * COUNTER_DIGITS)[:COUNTER_DIGITS]
    return record(KIND_SEGMENTS, *COUNTER_ADDR, bytes([dots & 0xFF] + glyphs))


def eq_meter(bits: int) -> bytes:
    return record(KIND_EQ_METER, EQ_SECTION, SECTION_METER_ADDR, bytes([bits, bits]))   # PT sent both bytes equal


def dyn_meter(word: int) -> bytes:
    return record(KIND_DYN_METER, DYN_SECTION, SECTION_METER_ADDR, struct.pack("!I", word))


def ring(a: int, b: int, led: int | None) -> bytes:
    """LED ring at a/b with one LED lit (u32 one-hot), or all off for None."""
    return record(KIND_RING, a, b, struct.pack("!I", 0 if led is None else 1 << led))


def motor(strip: int, position: int) -> bytes:
    """Motor target, 10-bit position (0..1023) split as lo 2 bits / hi 8 bits."""
    return record(KIND_FADER_MOTOR, strip, 0, bytes([position & 0x3, position >> 2]))


def meter_body(slots: dict[int, tuple[int, int, int, int]]) -> bytes:
    """slots: strip -> (left bar, left peak, right bar, right peak) bitmasks."""
    body = bytearray(METER_HEADER + bytes(METER_STRIPS * METER_SLOT_LEN))
    for strip, words in slots.items():
        off = len(METER_HEADER) + strip * METER_SLOT_LEN
        body[off:off + METER_SLOT_LEN] = struct.pack("!IIII", *words)
    return bytes(body)


def batch(recs: list[bytes], max_message_len: int) -> list[list[bytes]]:
    """Split records into groups whose encoded message stays within max_message_len."""
    groups, current, size = [], [], HEADER_LEN
    for r in recs:
        if current and size + len(r) > max_message_len:
            groups.append(current)
            current, size = [], HEADER_LEN
        current.append(r)
        size += len(r)
    if current:
        groups.append(current)
    return groups


def thermometer(segments: int) -> int:
    """Bar bitmask with the lowest `segments` LEDs lit."""
    return (1 << segments) - 1
