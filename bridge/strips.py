"""What every strip shows, computed in one place from what EuControl reported plus local state (bank position,
touched faders, blink phase, status message).

Event handlers repaint just the part they changed (update()); paint_all() repaints everything and runs on bank,
renumbering, status changes and every SYNC_REFRESH_S, so a path that forgets a field is corrected within a second.
The console layer (dcmd/state.py) only sends real changes, so repainting a correct strip costs nothing on the wire.
"""

from __future__ import annotations

from typing import TYPE_CHECKING

from bridge.constants import (
    GR_UNITY, LED_OFF, NAME_CELL, PARAM_FADER, PARAM_INPUT_MONITOR, PARAM_MUTE, PARAM_REC_ENABLE,
    PARAM_SELECT, PARAM_SOLO, SOLO_CLEAR, STRIP_AUTO_LEDS,
)
from bridge.meters import gr_bits, level_bits
from bridge.taper import eucon_to_dcmd
from bridge.text import abbreviate, fit_value

if TYPE_CHECKING:
    from bridge.bridge import Bridge

TRACK_PARAMS = {"track.mute": PARAM_MUTE, "track.solo": PARAM_SOLO, "track.select": PARAM_SELECT,
                "track.rec": PARAM_REC_ENABLE, "track.input": PARAM_INPUT_MONITOR}   # strip action -> EUCON param


class Strips:
    def __init__(self, bridge: Bridge):
        self.bridge = bridge

    def update(self, obj: int, *parts) -> None:
        """Repaint the given parts (e.g. self.name) of the strip showing obj, if it is on the surface."""
        if (where := self.bridge.strip_for(obj)) is not None:
            for part in parts:
                part(*where, obj)

    def paint(self, unit: str, strip: int) -> None:
        if (slot := self.bridge.sends.slot(unit, strip)) is not None:
            self.leds(unit, strip, None)
            self.bridge.encoders.paint_strip(unit, strip, None)
            self.bridge.sends.paint(unit, strip, slot)
            return
        obj = self.bridge.object_for(unit, strip)
        for part in (self.fader, self.leds, self.name, self.meter, self.bridge.encoders.paint_strip):
            part(unit, strip, obj)

    def paint_all(self) -> None:
        for where in self.bridge.hw.strips:
            self.paint(*where)
        self.main_leds()

    def leds_all(self) -> None:
        """Every strip's LEDs: implied mutes and the blink phase depend on the whole session."""
        for unit, strip in self.bridge.hw.strips:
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
        lit = {}
        for switch, action in bridge.strip_map.items():          # a switch lights for the state its action toggles
            if (param := TRACK_PARAMS.get(action)) == PARAM_MUTE:
                lit[switch] = LED_OFF if obj is None else bridge.mutes.mute_led(obj, bridge.blink_on)
            elif param is not None:
                lit[switch] = int(bool(controls.get(param)))
        auto = bridge.automation.strip_leds_lit(bridge.automation.mode(obj)) if obj is not None else set()
        lit.update({b: int(b in auto) for b in STRIP_AUTO_LEDS})
        bridge.command(unit, lambda st: [st.set_led(strip, b, v) for b, v in lit.items()])

    def name(self, unit: str, strip: int, obj: int | None) -> None:
        """Status message while there is no track data; else the fader's dB while touched (manual p.47), else the
        track name."""
        bridge = self.bridge
        if bridge.status is not None:
            i = bridge.hw.index(unit, strip)
            text = bridge.status[i] if i < len(bridge.status) else ""
        elif (unit, strip) in bridge.touched and obj in bridge.fader_texts:
            text = fit_value(bridge.fader_texts[obj])
        else:
            text = abbreviate(bridge.names[obj]) if obj in bridge.names else ""
        bridge.command(unit, lambda st: st.set_text(strip, NAME_CELL, text))

    def meter(self, unit: str, strip: int, obj: int | None) -> None:
        """The two meter columns by preference. Defaults: stereo L/R; mono level left, gain reduction right (manual
        p.89/130). Where level and GR share a column (lr_gr) both light, as on a real meter."""
        if obj is None:
            words = (0, 0, 0, 0)
        else:
            prefs, inputs = self.bridge.prefs, self.bridge.meter_inputs.get(obj, {})
            compact, clip = prefs.get("meter_range") == "compact", bool(inputs.get("clip"))
            level = lambda raw: level_bits(raw, clip, compact)
            left, right = level(inputs.get("left", 0)), level(inputs.get("right", 0))
            gr = gr_bits(inputs.get("gr", GR_UNITY), compact)
            if "right" in inputs:
                both = level(max(inputs.get("left", 0), inputs["right"]))
                columns = {"lr": (left, right), "lr_gr": (left | gr, right | gr), "sum_gr": (both, gr)}
                a, b = columns[prefs.get("meter_stereo", "lr")]
            else:
                a, b = {"level_gr": (left, gr), "level": (left, left), "gr": (gr, gr)}[prefs.get("meter_mono", "level_gr")]
            words = (a, 0, b, 0)
        self.bridge.command(unit, lambda st: st.set_meter(strip, words))

    def main_leds(self) -> None:
        any_solo = bool(self.bridge.mutes.soloed)            # Solo Clear lights while anything is soloed
        self.bridge.command(self.bridge.hw.main, lambda st: st.set_led(*SOLO_CLEAR, any_solo))
        self.bridge.automation.global_leds()
