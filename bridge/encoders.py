"""Strip encoders (two touch-sensitive knobs per strip, rings, two 6-char displays) <-> EUCON track parameters.

Pan mode (the D-Command default): the upper knob is the track's pan (stereo: left), the lower knob shows the stereo
right pan. Commands follow the iPad (E5): touch = param 46 1/0, value = param 44 target; EuControl reports position
0..999 (param 44 / 47) and text (45 / 48). The command for stereo right pan has not been captured, so the lower knob only
displays it. Inserts / Sends modes come later.
"""

from __future__ import annotations

import logging
from collections.abc import Callable

from bridge.constants import (
    CONTROL_FLAGS_PAN, ENCODER_ACCEL, ENCODER_STEP, KNOB_MAX, PAN_CENTER, PARAM_PAN, PARAM_PAN_RIGHT,
    PARAM_PAN_RIGHT_TEXT, PARAM_PAN_TEXT, PARAM_PAN_TOUCH, STRIP_KNOB_LOWER, STRIP_KNOB_UPPER, STRIP_KNOB_CELL,
)
from bridge.sections import ring_bit

log = logging.getLogger(__name__)
Where = tuple[str, int]                                    # (unit, strip)
POSITION_PARAMS = {PARAM_PAN: STRIP_KNOB_UPPER, PARAM_PAN_RIGHT: STRIP_KNOB_LOWER}
TEXT_PARAMS = {PARAM_PAN_TEXT: STRIP_KNOB_UPPER, PARAM_PAN_RIGHT_TEXT: STRIP_KNOB_LOWER}


def pan_label(text: str) -> str:
    """'-100' -> '<100', '35' -> '35>', '0' -> '<C>' (6-char cell)."""
    try:
        value = int(float(text))
    except ValueError:
        return text[:6]
    return "<C>" if value == 0 else f"<{-value}" if value < 0 else f"{value}>"


class StripEncoders:
    def __init__(self, send_control, command, object_for: Callable[[str, int], int | None],
                 strip_for: Callable[[int], Where | None]):
        self.send_control, self.command = send_control, command    # EUCON send; worker.command(unit, fn)
        self.object_for, self.strip_for = object_for, strip_for
        self.positions: dict[tuple[int, int], int] = {}            # (object, row) -> 0..999 from EuControl
        self.texts: dict[tuple[int, int], str] = {}                # (object, row) -> value text
        self.targets: dict[Where, int] = {}                        # touched upper knob -> our running target

    def clear(self) -> None:
        self.positions.clear()
        self.texts.clear()
        self.targets.clear()

    # ---------- EuControl -> console ----------
    def on_control(self, obj: int, param: int, value: int) -> None:
        if param in POSITION_PARAMS:
            self.positions[(obj, POSITION_PARAMS[param])] = value
            self.paint(obj)

    def on_text(self, obj: int, param: int, text: str) -> None:
        if param in TEXT_PARAMS:
            self.texts[(obj, TEXT_PARAMS[param])] = text
            self.paint(obj)

    def paint(self, obj: int) -> None:
        if (where := self.strip_for(obj)) is not None:
            self.paint_strip(*where, obj)

    def paint_strip(self, unit: str, strip: int, obj: int | None) -> None:
        cells = {}
        for row in (STRIP_KNOB_UPPER, STRIP_KNOB_LOWER):
            position = self.positions.get((obj, row)) if obj is not None else None
            if row == STRIP_KNOB_UPPER and (unit, strip) in self.targets:
                position = self.targets[(unit, strip)]          # follow the hand, not EuControl's lagging echo
            text = self.texts.get((obj, row)) if obj is not None else None
            cells[row] = (None if position is None else ring_bit(position), pan_label(text) if text else "")
        def draw(st) -> None:
            for row, (bit, label) in cells.items():
                st.set_ring(strip, row, bit)
                st.set_text(strip, STRIP_KNOB_CELL[row], label)
        self.command(unit, draw)

    def repaint(self, strips: list[Where]) -> None:
        for unit, strip in strips:
            self.paint_strip(unit, strip, self.object_for(unit, strip))

    # ---------- console -> EuControl ----------
    async def touch(self, unit: str, strip: int, row: int, pressed: bool) -> None:
        obj = self.object_for(unit, strip)
        if obj is None or row != STRIP_KNOB_UPPER:
            return
        if pressed:
            self.targets[(unit, strip)] = self.positions.get((obj, row), PAN_CENTER)
        else:
            self.targets.pop((unit, strip), None)
        await self.send_control(obj, PARAM_PAN_TOUCH, int(pressed), CONTROL_FLAGS_PAN)

    async def turn(self, unit: str, strip: int, row: int, delta: int) -> None:
        obj = self.object_for(unit, strip)
        if obj is None or row != STRIP_KNOB_UPPER:
            return
        step = ENCODER_STEP * delta * (abs(delta) if ENCODER_ACCEL else 1)
        start = self.targets.get((unit, strip), self.positions.get((obj, row), PAN_CENTER))
        target = max(0, min(KNOB_MAX, start + step))
        self.targets[(unit, strip)] = target
        await self.send_control(obj, PARAM_PAN, target, CONTROL_FLAGS_PAN)
        self.paint_strip(unit, strip, obj)
