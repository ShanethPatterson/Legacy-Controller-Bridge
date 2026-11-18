"""Strip encoders (two touch-sensitive knobs per strip, rings, two 6-char displays) <-> EUCON track parameters.

Pan mode (the D-Command default): mono tracks pan on the lower knob; stereo tracks show left on the upper knob and
right on the lower. Commands follow the iPad: touch 46 + value 44 for left/mono (E5), touch 49 + value 47 for right (I2);
EuControl reports position 0..999 (44 / 47) and text (45 / 48). Inserts / Sends modes come later.
"""

from __future__ import annotations

import logging
from collections.abc import Callable

from bridge.constants import (
    CONTROL_FLAGS_PAN, ENCODER_ACCEL, ENCODER_STEP, KNOB_MAX, PAN_CENTER, PARAM_PAN, PARAM_PAN_RIGHT,
    PARAM_PAN_RIGHT_TEXT, PARAM_PAN_RIGHT_TOUCH, PARAM_PAN_TEXT, PARAM_PAN_TOUCH, STRIP_KNOB_LOWER, STRIP_KNOB_UPPER, STRIP_KNOB_CELL,
)
from bridge.sections import ring_bit

log = logging.getLogger(__name__)
Where = tuple[str, int]                                    # (unit, strip)
TEXT_FOR = {PARAM_PAN: PARAM_PAN_TEXT, PARAM_PAN_RIGHT: PARAM_PAN_RIGHT_TEXT}
TOUCH_FOR = {PARAM_PAN: PARAM_PAN_TOUCH, PARAM_PAN_RIGHT: PARAM_PAN_RIGHT_TOUCH}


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
        self.values: dict[tuple[int, int], int | str] = {}         # (object, EUCON param) -> position or text
        self.targets: dict[tuple[str, int, int], int] = {}         # (unit, strip, param) of a held knob -> target

    def clear(self) -> None:
        self.values.clear()
        self.targets.clear()

    def layout(self, obj: int | None) -> dict[int, int]:
        """Knob row -> pan param: mono = one pan on the lower knob; stereo = left upper, right lower (user's choice)."""
        if obj is None or (obj, PARAM_PAN) not in self.values:
            return {}
        if (obj, PARAM_PAN_RIGHT) in self.values:
            return {STRIP_KNOB_UPPER: PARAM_PAN, STRIP_KNOB_LOWER: PARAM_PAN_RIGHT}
        return {STRIP_KNOB_LOWER: PARAM_PAN}

    # ---------- EuControl -> console ----------
    def on_control(self, obj: int, param: int, value: int) -> None:
        if param in TEXT_FOR:
            self.values[(obj, param)] = value
            self.paint(obj)

    def on_text(self, obj: int, param: int, text: str) -> None:
        if param in TEXT_FOR.values():
            self.values[(obj, param)] = text
            self.paint(obj)

    def paint(self, obj: int) -> None:
        if (where := self.strip_for(obj)) is not None:
            self.paint_strip(*where, obj)

    def paint_strip(self, unit: str, strip: int, obj: int | None) -> None:
        layout = self.layout(obj)
        cells = {}
        for row in (STRIP_KNOB_UPPER, STRIP_KNOB_LOWER):
            param = layout.get(row)
            position = self.values.get((obj, param)) if param else None
            if (unit, strip, param) in self.targets:
                position = self.targets[(unit, strip, param)]   # follow the hand, not EuControl's lagging echo
            text = self.values.get((obj, TEXT_FOR[param])) if param else None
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
    def pan_knob(self, unit: str, strip: int, row: int) -> tuple[int, int] | None:
        """(object, pan param) this knob drives, if any."""
        obj = self.object_for(unit, strip)
        param = self.layout(obj).get(row)
        return (obj, param) if param else None

    async def touch(self, unit: str, strip: int, row: int, pressed: bool) -> None:
        if (knob := self.pan_knob(unit, strip, row)) is None:
            return
        obj, param = knob
        if pressed:
            self.targets[(unit, strip, param)] = self.values.get((obj, param), PAN_CENTER)
        else:
            self.targets.pop((unit, strip, param), None)
        await self.send_control(obj, TOUCH_FOR[param], int(pressed), CONTROL_FLAGS_PAN)

    async def turn(self, unit: str, strip: int, row: int, delta: int) -> None:
        if (knob := self.pan_knob(unit, strip, row)) is None:
            return
        obj, param = knob
        step = ENCODER_STEP * delta * (abs(delta) if ENCODER_ACCEL else 1)
        start = self.targets.get((unit, strip, param), self.values.get((obj, param), PAN_CENTER))
        target = max(0, min(KNOB_MAX, start + step))
        self.targets[(unit, strip, param)] = target
        await self.send_control(obj, param, target, CONTROL_FLAGS_PAN)
        self.paint_strip(unit, strip, obj)
