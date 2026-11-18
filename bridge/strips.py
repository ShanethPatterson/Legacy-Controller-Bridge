"""What every strip shows, computed in one place from what EuControl reported plus local state (bank position,
touched faders, blink phase, status message).

Event handlers repaint just the part they changed (update()); paint_all() repaints everything and runs on bank,
renumbering, status changes and every SYNC_REFRESH_S, so a path that forgets a field is corrected within a second.
The console layer (dcmd/state.py) only sends real changes, so repainting a correct strip costs nothing on the wire.
"""

from __future__ import annotations

from typing import TYPE_CHECKING

from bridge.constants import (
    GR_UNITY, LED_OFF, MAIN_UNIT, NAME_CELL, PARAM_FADER, PARAM_INPUT_MONITOR, PARAM_MUTE, PARAM_REC_ENABLE,
    PARAM_SELECT, PARAM_SOLO, SOLO_CLEAR, STRIP_AUTO_LEDS, SWITCH_INPUT_MONITOR, SWITCH_MUTE, SWITCH_REC_ENABLE,
    SWITCH_SELECT, SWITCH_SOLO, UNIT_STRIPS,
)
from bridge.meters import gr_bits, level_bits
from bridge.taper import eucon_to_dcmd
from bridge.text import abbreviate, fit_value

if TYPE_CHECKING:
    from bridge.bridge import Bridge

SWITCH_TO_PARAM = {SWITCH_MUTE: PARAM_MUTE, SWITCH_SOLO: PARAM_SOLO, SWITCH_SELECT: PARAM_SELECT,
                   SWITCH_REC_ENABLE: PARAM_REC_ENABLE, SWITCH_INPUT_MONITOR: PARAM_INPUT_MONITOR}
STATE_TO_SWITCH = {param: switch for switch, param in SWITCH_TO_PARAM.items()}
ALL_STRIPS = [(unit, strip) for unit, count in UNIT_STRIPS.items() for strip in range(count)]
STRIP_INDEX = {where: i for i, where in enumerate(ALL_STRIPS)}     # position in a status message


class Strips:
    def __init__(self, bridge: Bridge):
        self.bridge = bridge

    def update(self, obj: int, *parts) -> None:
        """Repaint the given parts (e.g. self.name) of the strip showing obj, if it is on the surface."""
        if (where := self.bridge.strip_for(obj)) is not None:
            for part in parts:
                part(*where, obj)

    def paint(self, unit: str, strip: int) -> None:
        obj = self.bridge.object_for(unit, strip)
        for part in (self.fader, self.leds, self.name, self.meter, self.bridge.encoders.paint_strip):
            part(unit, strip, obj)

    def paint_all(self) -> None:
        for where in ALL_STRIPS:
            self.paint(*where)
        self.main_leds()

    def leds_all(self) -> None:
        """Every strip's LEDs: implied mutes and the blink phase depend on the whole session."""
        for unit, strip in ALL_STRIPS:
            self.leds(unit, strip, self.bridge.object_for(unit, strip))
        self.main_leds()

    # ---------- parts: (unit, strip, object or None) -> console state ----------
    def fader(self, unit: str, strip: int, obj: int | None) -> None:
        value = self.bridge.controls.get(obj, {}).get(PARAM_FADER)
        if value is not None and (unit, strip) not in self.bridge.touched:   # unknown: leave the motor where it is
            self.bridge.command(unit, lambda st: st.set_fader(strip, eucon_to_dcmd(value)))

    def leds(self, unit: str, strip: int, obj: int | None) -> None:
        bridge = self.bridge
        controls = bridge.controls.get(obj, {})
        lit = {switch: int(bool(controls.get(param))) for param, switch in STATE_TO_SWITCH.items()}
        lit[SWITCH_MUTE] = LED_OFF if obj is None else bridge.mutes.mute_led(obj, bridge.blink_on)
        auto = bridge.automation.strip_leds_lit(bridge.automation.mode(obj)) if obj is not None else set()
        lit.update({b: int(b in auto) for b in STRIP_AUTO_LEDS})
        bridge.command(unit, lambda st: [st.set_led(strip, b, v) for b, v in lit.items()])

    def name(self, unit: str, strip: int, obj: int | None) -> None:
        """Status message while there is no track data; else the fader's dB while touched (manual p.47), else the
        track name."""
        bridge = self.bridge
        if bridge.status is not None:
            i = STRIP_INDEX[(unit, strip)]
            text = bridge.status[i] if i < len(bridge.status) else ""
        elif (unit, strip) in bridge.touched and obj in bridge.fader_texts:
            text = fit_value(bridge.fader_texts[obj])
        else:
            text = abbreviate(bridge.names[obj]) if obj in bridge.names else ""
        bridge.command(unit, lambda st: st.set_text(strip, NAME_CELL, text))

    def meter(self, unit: str, strip: int, obj: int | None) -> None:
        """Stereo tracks: L/R on the two columns. Mono: level left, dynamics gain reduction right (manual p.89/130)."""
        if obj is None:
            words = (0, 0, 0, 0)
        else:
            inputs = self.bridge.meter_inputs.get(obj, {})
            clip = bool(inputs.get("clip"))
            right = level_bits(inputs["right"], clip) if "right" in inputs else gr_bits(inputs.get("gr", GR_UNITY))
            words = (level_bits(inputs.get("left", 0), clip), 0, right, 0)
        self.bridge.command(unit, lambda st: st.set_meter(strip, words))

    def main_leds(self) -> None:
        any_solo = bool(self.bridge.mutes.soloed)            # Solo Clear lights while anything is soloed
        self.bridge.command(MAIN_UNIT, lambda st: st.set_led(*SOLO_CLEAR, any_solo))
        self.bridge.automation.global_leds()
