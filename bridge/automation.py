"""Automation: strip and global mode switches -> EUCON (param 20), and the RD/TC/LT/WR/TM + global panel LEDs.

Modes and LED addresses: docs/protocol-eucon.md (E11), docs/protocol-dcommand.md (PT-driven session 16:16–16:17).
"""

from __future__ import annotations

from typing import TYPE_CHECKING

from bridge.constants import (
    AUTO_CYCLE, AUTO_LATCH, AUTO_MODE_LEDS, AUTO_OFF, AUTO_TOUCH, AUTO_TOUCH_LATCH, AUTO_TRIM_BIT, AUTO_WRITE,
    CONTROL_FLAGS_AUTOMATION, GLOBAL_AUTO_MODES, GLOBAL_AUTO_TRIM, GLOBAL_LED_MIRROR, MAIN_UNIT, PARAM_AUTOMATION,
    PARAM_SELECT, STRIP_AUTO_LED_TRIM, STRIP_AUTO_LED_WRITE, STRIP_AUTO_LEDS, SWITCH_AUTO_MODE,
)

if TYPE_CHECKING:
    from bridge.bridge import Bridge


def next_auto(mode: int) -> int:
    """The strip auto switch steps Read -> Touch -> Latch -> Write -> Off, keeping Trim."""
    base = mode & ~AUTO_TRIM_BIT
    step = AUTO_CYCLE[(AUTO_CYCLE.index(base) + 1) % len(AUTO_CYCLE)] if base in AUTO_CYCLE else AUTO_CYCLE[0]
    return step | (mode & AUTO_TRIM_BIT)


class Automation:
    def __init__(self, bridge: Bridge):
        self.bridge = bridge
        self.do_to_all = False                     # Do to All held: global modes hit every track, not just selected

    # ---------- state ----------
    def mode(self, obj: int | None) -> int:
        return self.bridge.controls.get(obj, {}).get(PARAM_AUTOMATION, AUTO_CYCLE[-1])

    def writing(self) -> bool:
        return any(self.mode(o) & ~AUTO_TRIM_BIT == AUTO_WRITE for o in self.bridge.surface.track_objects.values())

    def targets(self) -> list[int]:
        objects = self.bridge.surface.track_objects.values()
        if self.do_to_all:
            return list(objects)
        return [o for o in objects if self.bridge.controls.get(o, {}).get(PARAM_SELECT)]

    # ---------- console -> EuControl ----------
    async def set(self, objects: list[int], modes: list[int]) -> None:
        for obj, mode in zip(objects, modes):
            await self.bridge.surface.send_control(obj, PARAM_AUTOMATION, mode, CONTROL_FLAGS_AUTOMATION)

    async def strip_switch(self, obj: int, switch: int) -> None:
        """Strip auto switch steps the mode; strip trim switch toggles Trim."""
        mode = self.mode(obj)
        await self.set([obj], [next_auto(mode) if switch == SWITCH_AUTO_MODE else mode ^ AUTO_TRIM_BIT])

    async def global_switch(self, address: tuple[int, int]) -> bool:
        """A global auto-mode or Trim switch press; False if the address is neither."""
        targets = self.targets()
        if address in GLOBAL_AUTO_MODES:
            await self.set(targets, [GLOBAL_AUTO_MODES[address] | (self.mode(o) & AUTO_TRIM_BIT) for o in targets])
        elif address == GLOBAL_AUTO_TRIM:
            await self.set(targets, [self.mode(o) ^ AUTO_TRIM_BIT for o in targets])
        else:
            return False
        return True

    # ---------- LEDs ----------
    def strip_leds_lit(self, mode: int) -> set[int]:
        lit = set(AUTO_MODE_LEDS.get(mode & ~AUTO_TRIM_BIT, ()))
        if STRIP_AUTO_LED_WRITE in lit and not self.bridge.blink_on:
            lit.discard(STRIP_AUTO_LED_WRITE)            # Write flashes, as in Pro Tools
        if mode & AUTO_TRIM_BIT:
            lit.add(STRIP_AUTO_LED_TRIM)
        return lit

    def refresh_leds(self, strips: list[tuple[str, int]]) -> None:
        bridge = self.bridge
        for unit, strip in strips:
            obj = bridge.object_for(unit, strip)
            lit = self.strip_leds_lit(self.mode(obj)) if obj is not None else set()
            bridge.worker.command(unit, lambda st, s=strip, l=lit: [st.set_led(s, b, b in l) for b in STRIP_AUTO_LEDS])
        mode = self.mode(bridge.focus_obj) if bridge.focus_obj is not None else AUTO_OFF
        base = mode & ~AUTO_TRIM_BIT
        on = {address for address, m in GLOBAL_AUTO_MODES.items()
              if m == base or (base == AUTO_TOUCH_LATCH and m in (AUTO_TOUCH, AUTO_LATCH))}
        if base == AUTO_WRITE and not bridge.blink_on:
            on = set()
        if mode & AUTO_TRIM_BIT:
            on.add(GLOBAL_AUTO_TRIM)
        leds = [(address, address in on) for address in (*GLOBAL_AUTO_MODES, GLOBAL_AUTO_TRIM)]
        bridge.worker.command(MAIN_UNIT, lambda st: [st.set_led(a, b, lit) or st.set_led(GLOBAL_LED_MIRROR, b, lit)
                                                     for (a, b), lit in leds])
