"""EUCON meter values -> D-Command meter bitmasks (docs/protocol-dcommand.md "Meters")."""

from __future__ import annotations

import struct
from collections.abc import Iterator

from bridge.constants import (
    GR_OBJECT_BASE, GR_TOP_BIT, GR_UNITS_PER_DB, GR_UNITY, METER_CLIP_BIT, METER_RECORD_LEAD, METER_RECORD_LEN,
    METER_SEGMENT_ANCHORS, LEVEL_BYTE_ANCHORS, LEVEL_BYTE_MASK, LEVEL_CLIP_FLAG,
    LEVEL_COUNT_OFFSET, LEVEL_ENTRIES_OFFSET, LEVEL_ENTRY_LEN,
)


def parse_levels(msg: bytes) -> Iterator[tuple[str, int, int]]:
    """Yield ("level", object, raw level byte) from a 0x95 live level message."""
    count = struct.unpack_from("!I", msg, LEVEL_COUNT_OFFSET)[0]
    for i in range(LEVEL_ENTRIES_OFFSET, min(len(msg), LEVEL_ENTRIES_OFFSET + count * LEVEL_ENTRY_LEN), LEVEL_ENTRY_LEN):
        yield "level", msg[i + 1], msg[i]


def level_db(raw: int) -> float | None:
    """dBFS for a level byte; None = silence."""
    value = raw & LEVEL_BYTE_MASK
    if value == 0:
        return None
    (b0, d0), (b1, d1) = LEVEL_BYTE_ANCHORS
    return d0 + (value - b0) * (d1 - d0) / (b1 - b0)


def parse_container(msg: bytes) -> Iterator[tuple[str, int, int]]:
    """Yield ("gr", object, raw) records from a 9a 01 meter container (its level records are slow; see 0x95)."""
    i = 8
    while i + 8 <= len(msg) and msg[i] == METER_RECORD_LEAD and msg[i + 1] in METER_RECORD_LEN:
        kind, obj = msg[i + 1], struct.unpack_from("!I", msg, i + 4)[0]
        if kind == 0x03:
            yield "gr", obj - GR_OBJECT_BASE, struct.unpack_from("!I", msg, i + 16)[0]
        i += METER_RECORD_LEN[kind]


def level_bits(raw: int) -> int:
    """Thermometer bitmask for a 0x95 level byte, plus the Clip LED when its clip flag is set."""
    clip = (1 << METER_CLIP_BIT) if raw & LEVEL_CLIP_FLAG else 0
    db = level_db(raw)
    if db is None:
        return clip
    segments = METER_SEGMENT_ANCHORS[-1][1] if db >= 0 else 0
    for (d0, s0), (d1, s1) in zip(METER_SEGMENT_ANCHORS, METER_SEGMENT_ANCHORS[1:]):
        if d0 <= db <= d1:
            segments = round(s0 + (s1 - s0) * (db - d0) / (d1 - d0))
            break
    return (1 << segments) - 1 | clip


def gr_bits(raw: int) -> int:
    """Gain reduction drawn top-down from just below the Clip LED (manual p.130)."""
    leds = min(GR_TOP_BIT + 1, round(max(0, GR_UNITY - raw) / GR_UNITS_PER_DB))
    return sum(1 << (GR_TOP_BIT - k) for k in range(leds))
