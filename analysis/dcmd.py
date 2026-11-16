"""Decode D-Command (ethertype 0x885F) messages into one-line summaries."""

from __future__ import annotations

from collections.abc import Iterator

from constants import (
    DCMD_ANNOUNCE_NAME_OFFSET, DCMD_ANNOUNCE_TYPES, DCMD_ENCODER_BIAS, DCMD_ENCODER_LEN,
    DCMD_FADER_LEN, DCMD_HEADER_LEN, DCMD_KIND_ENCODER, DCMD_KIND_FADER_MOTOR, DCMD_KIND_FADER_POS, DCMD_KIND_TEXT, DCMD_METER_HEADER_LEN, DCMD_METER_STRIP_STRIDE,
    DCMD_TYPE_ACK, DCMD_TYPE_DATA, DCMD_TYPE_METER, SYSEX_START,
)


def records(payload: bytes) -> Iterator[bytes]:
    body, i = payload[DCMD_HEADER_LEN:], 0
    while i + 2 <= len(body) and body[i + 1] >= 2:
        yield body[i:i + body[i + 1]]
        i += body[i + 1]


def format_record(r: bytes) -> str:
    if r[0] == DCMD_KIND_TEXT and len(r) > 5:
        return f'text {r[2]:02x}/{r[3]:02x} "{r[5:].decode("latin1")}"'
    if r[0] in (DCMD_KIND_FADER_POS, DCMD_KIND_FADER_MOTOR) and len(r) == DCMD_FADER_LEN:
        label = "fader" if r[0] == DCMD_KIND_FADER_POS else "motor"
        return f"{label} {r[2]:02x} {(r[5] << 2) | r[4]}/1023"
    if r[0] == DCMD_KIND_ENCODER and len(r) == DCMD_ENCODER_LEN:
        return f"enc  {r[2]:02x}/{r[3]:02x} {r[4] - DCMD_ENCODER_BIAS:+d}"
    if len(r) >= 4:
        return f"k{r[0]:02x} {r[2]:02x}/{r[3]:02x} {r[4:].hex()}"
    return r.hex()


def announce_name(payload: bytes) -> str | None:
    if len(payload) <= DCMD_HEADER_LEN or payload[14] not in DCMD_ANNOUNCE_TYPES:
        return None
    raw = payload[DCMD_HEADER_LEN + DCMD_ANNOUNCE_NAME_OFFSET:]
    return raw.split(b"\0", 1)[0].decode("latin1").strip() or None


def describe_meters(payload: bytes) -> list[str]:
    """Strips with a non-zero bar or peak word; bar is a thermometer bitmask, so popcount = segments lit."""
    body = payload[DCMD_HEADER_LEN + DCMD_METER_HEADER_LEN:]
    lines = []
    for strip, off in enumerate(range(0, len(body) - 7, DCMD_METER_STRIP_STRIDE)):
        bar = int.from_bytes(body[off:off + 4], "big")
        peak = int.from_bytes(body[off + 4:off + 8], "big")
        if bar or peak:
            lines.append(f"meter {strip:02x} segs={bar.bit_count():2d} bar={bar:08x} peak={peak:08x}")
    return lines


def describe(payload: bytes) -> list[str]:
    """Human-readable lines for a data message; acks/announces/empty return []."""
    if len(payload) <= DCMD_HEADER_LEN or payload[14] in (DCMD_TYPE_ACK, *DCMD_ANNOUNCE_TYPES):
        return []
    if payload[14] == DCMD_TYPE_METER:
        return describe_meters(payload)
    if payload[14] != DCMD_TYPE_DATA:
        return [f"type 0x{payload[14]:02x} len={len(payload)}"]
    if payload[DCMD_HEADER_LEN] == SYSEX_START:
        return [f"sysex {payload[DCMD_HEADER_LEN:].hex(' ')}"]
    return [format_record(r) for r in records(payload)]
