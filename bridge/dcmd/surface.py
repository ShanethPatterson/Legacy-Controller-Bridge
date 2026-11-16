"""Typed console input events, decoded from unit -> host data records (docs/protocol-dcommand.md)."""

from __future__ import annotations

from dataclasses import dataclass

from bridge.constants import (
    ENCODER_BIAS, ENCODER_RECORD_LEN, FADER_RECORD_LEN, FADER_TOUCH_B, KIND_ENCODER, KIND_FADER_POS,
    KIND_SWITCH, METER_STRIPS, SECTION_KNOBS, STRIP_KNOB_ROWS, SWITCH_RECORD_LEN,
)
from bridge.dcmd import codec


@dataclass(frozen=True)
class FaderMove:
    unit: str
    strip: int
    position: int          # 0..1023


@dataclass(frozen=True)
class Switch:
    """Button press/release, or touch on a fader (b == FADER_TOUCH_B) or touch-sensitive knob."""
    unit: str
    a: int
    b: int
    pressed: bool


@dataclass(frozen=True)
class EncoderTurn:
    unit: str
    a: int
    b: int
    delta: int


Event = FaderMove | Switch | EncoderTurn


def decode_events(unit: str, msg: codec.Message) -> list[Event]:
    events: list[Event] = []
    for r in codec.records(msg.body):
        kind, size = r[0], len(r)
        if kind == KIND_FADER_POS and size == FADER_RECORD_LEN:
            events.append(FaderMove(unit, r[2], (r[5] << 2) | r[4]))
        elif kind == KIND_SWITCH and size == SWITCH_RECORD_LEN:
            events.append(Switch(unit, r[2], r[3], bool(r[4])))
        elif kind == KIND_ENCODER and size == ENCODER_RECORD_LEN:
            events.append(EncoderTurn(unit, r[2], r[3], r[4] - ENCODER_BIAS))
    return events


def is_knob(a: int, b: int) -> bool:
    return (a < METER_STRIPS and b in STRIP_KNOB_ROWS) or b in SECTION_KNOBS.get(a, ())


def is_fader_touch(event: Event) -> bool:
    return isinstance(event, Switch) and event.b == FADER_TOUCH_B and event.a < METER_STRIPS


def is_touch(event: Event) -> bool:
    """Touch sensor (fader or knob) rather than a button."""
    return isinstance(event, Switch) and (is_fader_touch(event) or is_knob(event.a, event.b))
