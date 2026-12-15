"""EUCON meter values -> D-Command meter bitmasks (docs/protocol-dcommand.md "Meters")."""

from __future__ import annotations

import struct
from collections.abc import Iterator

from bridge.constants import (
    GR_OBJECT_BASE, GR_TOP_BIT, GR_UNITS_PER_DB, GR_UNITY, LEVEL_BYTE_ANCHORS, LEVEL_CLIP_FLAG, LEVEL_COUNT_OFFSET,
    LEVEL_ENTRIES_OFFSET, LEVEL_ENTRY_LEN, LEVEL_SAMPLE_OFFSETS, METER_CLIP_BIT, METER_GREEN_SEGMENTS,
    METER_RECORD_LEAD, METER_RECORD_LEN, METER_SEGMENT_ANCHORS, METER_YELLOW_SEGMENTS, SECTION_GR_SCALE_DB, SECTION_GR_SHIFT, SECTION_OUTPUT_SCALE_DB,
)

GR_RECORD = 0x03
CHANNEL_KINDS = ("left", "right")


def parse_container(msg: bytes) -> Iterator[tuple[str, int, int]]:
    """Yield ("left"|"right", object, level byte) and ("gr", object, raw) from a 9a 01 meter container.
    A "right" record marks the track as stereo."""
    i = 8
    while i + 8 <= len(msg) and msg[i] == METER_RECORD_LEAD and msg[i + 1] in METER_RECORD_LEN:
        kind, obj = msg[i + 1], struct.unpack_from("!I", msg, i + 4)[0]
        if kind == GR_RECORD:
            yield "gr", obj - GR_OBJECT_BASE, struct.unpack_from("!I", msg, i + 16)[0]
        for channel, offset in zip(CHANNEL_KINDS, LEVEL_SAMPLE_OFFSETS.get(kind, ())):
            yield channel, obj, msg[i + offset]
        i += METER_RECORD_LEN[kind]


def parse_clips(msg: bytes) -> Iterator[tuple[str, int, int]]:
    """Yield ("clip", object, 0|1) from a 0x95 level stream message."""
    count = struct.unpack_from("!I", msg, LEVEL_COUNT_OFFSET)[0]
    end = min(len(msg), LEVEL_ENTRIES_OFFSET + count * LEVEL_ENTRY_LEN)
    for i in range(LEVEL_ENTRIES_OFFSET, end, LEVEL_ENTRY_LEN):
        yield "clip", msg[i + 1], int(bool(msg[i] & LEVEL_CLIP_FLAG))


def level_db(level: int) -> float | None:
    """dBFS for a level byte; None = silence."""
    if level == 0:
        return None
    (b0, d0), (b1, d1) = LEVEL_BYTE_ANCHORS
    return d0 + (level - b0) * (d1 - d0) / (b1 - b0)


def segments_lit(db: float) -> int:
    """Channel-meter segments a level of `db` dBFS lights (steady-tone anchors, interpolated)."""
    if db >= 0:
        return METER_SEGMENT_ANCHORS[-1][1]
    for (d0, s0), (d1, s1) in zip(METER_SEGMENT_ANCHORS, METER_SEGMENT_ANCHORS[1:]):
        if d0 <= db <= d1:
            return round(s0 + (s1 - s0) * (db - d0) / (d1 - d0))
    return 0


def level_bits(level: int, clip: bool = False, compact: bool = False) -> int:
    """Thermometer bitmask for a level byte, plus the Clip LED; compact squeezes the scale into the green zone."""
    bits = (1 << METER_CLIP_BIT) if clip else 0
    db = level_db(level)
    if db is None:
        return bits
    segments = segments_lit(db)
    if compact:
        segments = round(segments * METER_GREEN_SEGMENTS / METER_CLIP_BIT)
    return (1 << segments) - 1 | bits


def section_output_bits(level: int) -> int:
    """EQ/DYN Output meter byte: one LED per panel mark the level is above (PT: 0 dBFS sine -> 7f, the 0 LED dark)."""
    db = level_db(level)
    lit = 0 if db is None else sum(db > mark for mark in SECTION_OUTPUT_SCALE_DB)
    return (1 << lit) - 1


def section_gr_bits(raw: int | None) -> int:
    """DYN Gain Reduction (top byte, drawn down from bit 31); None = no dynamics plug-in, meter dark."""
    if raw is None:
        return 0
    reduction = max(0, GR_UNITY - raw) / GR_UNITS_PER_DB
    lit = sum(reduction >= mark for mark in SECTION_GR_SCALE_DB)
    return ((0xFF << (8 - lit)) & 0xFF) << SECTION_GR_SHIFT


def gr_bits(raw: int, compact: bool = False) -> int:
    """Gain reduction drawn top-down from just below the Clip LED (manual p.130); compact: within the yellow zone."""
    # On the printed scale: X dB of reduction lights down to where a -X dBFS level ends (console 2026-12-01).
    reduction = max(0, GR_UNITY - raw) / GR_UNITS_PER_DB
    leds = GR_TOP_BIT + 1 - segments_lit(-reduction) if reduction > 0 else 0
    if compact:
        leds = round(leds * METER_YELLOW_SEGMENTS / (GR_TOP_BIT + 1 - segments_lit(-GR_UNITY / GR_UNITS_PER_DB)))
    return sum(1 << (GR_TOP_BIT - k) for k in range(leds))
