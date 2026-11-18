"""The coordinator: D-Command events <-> the emulated Avid Control's EUCON traffic.

  D-Command fader touch + move  -> EUCON touch (param 12) + fader value (param 9) for that strip's track
  EuControl fader value         -> D-Command motor, unless that fader is being touched
  Strip switches                -> EUCON taps; EuControl's state -> the switch LEDs
  Names, meters, counter, transport, automation, EQ/DYN sections and strip encoders, see the modules they delegate to.
"""

from __future__ import annotations

import asyncio
import logging
import time

from bridge.automation import Automation
from bridge.constants import (
    APP_NAME_PLACEHOLDERS, BLINK_HALF_PERIOD_S, CONTROL_FLAGS_RESET, CONTROL_FLAGS_TAP, COUNTER_MODE_LED,
    COUNTER_SHOWN, DYN_SECTION, EQ_SECTION, FLASH_S, GR_UNITY, IDLE_LEDS, LED_OFF, MAIN_UNIT, NAME_CELL,
    PARAM_AUTOMATION, PARAM_FADER, PARAM_FADER_TEXT, PARAM_FADER_TOUCH, PARAM_FOCUS_TRACK, PARAM_INPUT_MONITOR,
    PARAM_MUTE, PARAM_REC_ENABLE, PARAM_RESET, PARAM_SELECT, PARAM_SOLO, PARAM_TRACK_NAME, PARAM_TRACK_NUMBER,
    READOUT_HOLD_S, RENUMBER_REPAINT_S, SELECT_TAP_VALUE, SOFTKEY_DISPLAY_TOP, SOLO_CLEAR, STATUS_NO_TRACKS,
    STATUS_REFRESH_S, STATUS_WAITING_EUCON, STRIP_KNOB_ROWS, STRIP_TRACKS, SWITCH_AUTO_MODE, SWITCH_AUTO_TRIM, SWITCH_INPUT_MONITOR,
    SWITCH_MUTE, SWITCH_REC_ENABLE, SWITCH_SELECT, SWITCH_SOLO, TEXT_CELL_CHARS, UNIT_STRIPS,
)
from bridge.dcmd.surface import EncoderTurn, FaderMove, Switch, is_fader_touch, is_knob
from bridge.dcmd.worker import ConsoleWorker
from bridge.encoders import StripEncoders
from bridge.eucon.server import Surface
from bridge.mapping import (
    AUTOMATION_ACTIONS, DEFAULT_MAPPING, DEFAULT_PREFS, HELD_ACTIONS, parse_softkey, TRANSPORT_ACTIONS, TRANSPORT_HOLD_ACTIONS, Address,
)
from bridge.meters import gr_bits, level_bits, section_gr_bits, section_output_bits
from bridge.mutes import MuteSolo
from bridge.sections import Sections
from bridge.taper import dcmd_to_eucon, eucon_to_dcmd
from bridge.text import abbreviate, fit_value

log = logging.getLogger("bridge")
SECTION_UNIT = MAIN_UNIT               # EQ and DYN sections live on the main unit
LAG_REPORT_EVERY = 30

GANG_PARAMS = (PARAM_MUTE, PARAM_SOLO, PARAM_REC_ENABLE, PARAM_INPUT_MONITOR)   # Do to All/Selected applies
SWITCH_TO_PARAM = {SWITCH_MUTE: PARAM_MUTE, SWITCH_SOLO: PARAM_SOLO, SWITCH_SELECT: PARAM_SELECT,
                   SWITCH_REC_ENABLE: PARAM_REC_ENABLE, SWITCH_INPUT_MONITOR: PARAM_INPUT_MONITOR}
STATE_TO_SWITCH = {param: switch for switch, param in SWITCH_TO_PARAM.items()}
BANK_STRIPS = sum(UNIT_STRIPS.values())
BANK_STEPS = {"bank.left": -BANK_STRIPS, "bank.right": BANK_STRIPS, "nudge.left": -1, "nudge.right": 1}
ALL_STRIPS = [(unit, strip) for unit, count in UNIT_STRIPS.items() for strip in range(count)]


class Bridge:
    def __init__(self, loop: asyncio.AbstractEventLoop, surface: Surface, mapping: dict[Address, str] | None = None,
                 prefs: dict[str, str] | None = None):
        self.loop = loop
        self.surface = surface
        self.mapping = DEFAULT_MAPPING if mapping is None else mapping   # main-unit switch -> action (bridge/mapping.py)
        self.prefs = DEFAULT_PREFS if prefs is None else prefs
        self.transport_leds = {TRANSPORT_ACTIONS.get(act, TRANSPORT_HOLD_ACTIONS.get(act)): address
                               for address, act in self.mapping.items() if act.startswith("transport.")}
        self.touched: set[tuple[str, int]] = set()
        self.names: dict[int, str] = {}               # object -> track name (may arrive before its track number)
        self.fader_texts: dict[int, str] = {}         # object -> fader dB readout
        self.controls: dict[int, dict[int, int]] = {}   # object -> param -> last EuControl value (repaint on bank)
        self.meter_inputs: dict[int, dict[str, int]] = {}   # object -> latest left/right/gr/clip values
        self.bank_offset = 0                           # tracks scrolled off the left edge
        self.focus_obj: int | None = None              # track shown in the EQ/DYN sections (EUCON param 17)
        self.status: tuple[str, ...] | None = None    # message on the name cells while there is no track data
        self.blink_on = True
        self.renumbered: asyncio.TimerHandle | None = None   # pending repaint after tracks were renumbered
        self.held: set[str] = set()                   # held actions: modifiers, Do to All/Selected
        self.console_lag: list[float] = []
        self.mutes = MuteSolo()
        self.automation = Automation(self)
        self.worker = ConsoleWorker(tuple(STRIP_TRACKS), self.from_console_thread)
        self.sections = Sections(self.surface_send, self.section_ring, self.section_text, self.section_led)
        self.encoders = StripEncoders(self.surface_control, self.command, self.object_for, self.strip_for)
        surface.on_control = self.from_eucon
        surface.on_text = self.text_from_eucon
        surface.on_label = self.sections.on_label
        surface.on_knob = self.sections.on_knob
        surface.on_meter = self.meter_from_eucon
        surface.on_session_start = self.forget_objects
        surface.on_transport = self.transport_from_eucon
        surface.on_counter = self.counter_from_eucon
        surface.on_app = self.app_from_eucon

    # --- plumbing ---
    def command(self, unit: str, fn) -> None:
        """Queue a change to a unit's desired state (applied on the console thread)."""
        self.worker.command(unit, fn)

    def from_console_thread(self, event) -> None:
        received = time.monotonic()
        self.loop.call_soon_threadsafe(lambda: self.loop.create_task(self.from_console_guarded(event, received)))

    async def from_console_guarded(self, event, received: float) -> None:
        """EuControl can drop between the ready check and the send; that loses one press, not the bridge."""
        try:
            await self.from_console(event, received)
        except ConnectionError as e:
            log.warning("console %s not sent: %s", event, e)

    async def surface_control(self, obj: int, param: int, value: int, flags: bytes) -> None:
        if self.surface.ready.is_set():
            await self.surface.send_control(obj, param, value, flags)

    async def surface_send(self, msg: bytes) -> None:
        if self.surface.ready.is_set():
            await self.surface.send_raw(msg)

    def section_ring(self, section: int, addr_b: int, bit: int | None) -> None:
        self.command(SECTION_UNIT, lambda st: st.set_ring(section, addr_b, bit))

    def section_led(self, section: int, addr_b: int, lit: bool) -> None:
        self.command(SECTION_UNIT, lambda st: st.set_led(section, addr_b, lit))

    def section_text(self, section: int, cell: int, text: str) -> None:
        self.command(SECTION_UNIT, lambda st: st.set_text(section, cell, text))

    def flash(self, unit: str, address: tuple[int, int]) -> None:
        self.command(unit, lambda st: st.set_led(*address, True))
        self.loop.call_later(FLASH_S, lambda: self.command(unit, lambda st: st.set_led(*address, False)))

    # --- D-Command -> EUCON ---
    async def from_console(self, event, received: float = 0.0) -> None:
        if event.unit == SECTION_UNIT and not isinstance(event, FaderMove) and event.a in (EQ_SECTION, DYN_SECTION) \
                and is_knob(event.a, event.b):
            await self.section_knob(event, received)
        elif not isinstance(event, FaderMove) and event.b in STRIP_KNOB_ROWS and event.a < UNIT_STRIPS[event.unit]:
            if isinstance(event, EncoderTurn):
                await self.encoders.turn(event.unit, event.a, event.b, event.delta)
            else:
                await self.encoders.touch(event.unit, event.a, event.b, event.pressed)
        elif isinstance(event, Switch) and event.unit == SECTION_UNIT and event.a in (EQ_SECTION, DYN_SECTION):
            if event.pressed and self.surface.ready.is_set():
                await self.sections.press(event.a, event.b)
        elif isinstance(event, Switch) and event.unit == MAIN_UNIT and await self.main_switch(event):
            pass
        elif isinstance(event, Switch):
            await self.strip_switch(event)
        elif isinstance(event, FaderMove):
            # The motor returns to its last target on release, so follow the hand like PT does (S7 echo).
            unit, strip, position = event.unit, event.strip, event.position
            self.command(unit, lambda st: st.set_fader(strip, position))
            obj = self.object_for(event.unit, event.strip)
            if obj is not None and self.surface.ready.is_set():
                await self.surface.send_control(obj, PARAM_FADER, dcmd_to_eucon(event.position))

    async def section_knob(self, event, received: float) -> None:
        if isinstance(event, EncoderTurn):
            self.console_lag.append(time.monotonic() - received)
            if len(self.console_lag) >= LAG_REPORT_EVERY:
                lag = sorted(self.console_lag)
                log.info("console event -> bridge handler: median %.1f ms, max %.1f ms",
                         1000 * lag[len(lag) // 2], 1000 * lag[-1])
                self.console_lag.clear()
            await self.sections.turn(event.a, event.b, event.delta)
        else:
            await self.sections.touch(event.a, event.b, event.pressed)

    async def strip_switch(self, event: Switch) -> None:
        on_strip = event.a < UNIT_STRIPS[event.unit]
        if event.pressed and on_strip and event.b in (SWITCH_AUTO_MODE, SWITCH_AUTO_TRIM):
            if (obj := self.object_for(event.unit, event.a)) is not None and self.surface.ready.is_set():
                await self.automation.strip_switch(obj, event.b, backward="modifier.shift" in self.held)
        elif is_fader_touch(event):
            key, obj = (event.unit, event.a), self.object_for(event.unit, event.a)
            (self.touched.add if event.pressed else self.touched.discard)(key)
            if obj is not None:
                if event.pressed:
                    self.show_label(obj)
                else:
                    self.loop.call_later(READOUT_HOLD_S, self.show_label, obj)
            if obj is not None and self.surface.ready.is_set():
                await self.surface.send_control(obj, PARAM_FADER_TOUCH, int(event.pressed))
                if event.pressed and "modifier.option" in self.held:   # Option + touch: fader to 0 dB (E5 reset)
                    await self.surface.send_control(obj, PARAM_RESET, 0, CONTROL_FLAGS_RESET)
        elif event.pressed and on_strip and event.b in SWITCH_TO_PARAM:
            obj, param = self.object_for(event.unit, event.a), SWITCH_TO_PARAM[event.b]
            if obj is not None and self.surface.ready.is_set():
                if param == PARAM_MUTE:
                    self.mutes.mute_pressed(obj)
                await self.tap_strip_switch(obj, param)

    async def tap_strip_switch(self, obj: int, param: int) -> None:
        """Tap one track's switch, or with Do to All/Selected (Option, Option+Shift) set every target track to the
        state the pressed track is toggling to."""
        scope = self.scope() if param in GANG_PARAMS else None
        targets = self.scope_objects(scope) if scope else [obj]
        wanted = not self.controls.get(obj, {}).get(param)
        for o in targets:
            if o == obj or bool(self.controls.get(o, {}).get(param)) != wanted:
                await self.surface.send_control(o, param, SELECT_TAP_VALUE.get(param, 1), CONTROL_FLAGS_TAP[param])

    def scope(self) -> str | None:
        """'all', 'selected' or None, from Do to All/Selected or the Pro Tools Option / Option+Shift convention."""
        option, shift = "modifier.option" in self.held, "modifier.shift" in self.held
        if "do_to_all" in self.held or (option and not shift):
            return "all"
        if "do_to_selected" in self.held or (option and shift):
            return "selected"
        return None

    def scope_objects(self, scope: str) -> list[int]:
        objects = list(self.surface.track_objects.values())
        return objects if scope == "all" else [o for o in objects if self.controls.get(o, {}).get(PARAM_SELECT)]

    async def main_switch(self, event: Switch) -> bool:
        """A main-unit switch with an action in the mapping (transport, automation, Solo Clear, bank, held keys)."""
        action = self.mapping.get((event.a, event.b))
        if action is None:
            return False
        if action in HELD_ACTIONS:
            (self.held.add if event.pressed else self.held.discard)(action)
        elif (softkey := parse_softkey(action)) is not None:        # EuControl soft key: press and release
            if self.surface.ready.is_set():
                await self.surface.send_softkey(*softkey, event.pressed)
        elif action in TRANSPORT_HOLD_ACTIONS:                      # Rewind / FF run while held
            if self.surface.ready.is_set():
                await self.surface.send_transport(TRANSPORT_HOLD_ACTIONS[action], int(event.pressed))
        elif not event.pressed:
            pass
        elif action in BANK_STEPS:
            self.flash(event.unit, (event.a, event.b))
            self.bank(BANK_STEPS[action])
        elif not self.surface.ready.is_set():
            pass
        elif action in TRANSPORT_ACTIONS:
            await self.surface.send_transport(TRANSPORT_ACTIONS[action])
        elif action in AUTOMATION_ACTIONS or action == "automation.trim":
            await self.automation.global_mode(AUTOMATION_ACTIONS.get(action))
        elif action == "solo_clear":
            for obj in sorted(self.mutes.soloed):
                await self.surface.send_control(obj, PARAM_SOLO, 1, CONTROL_FLAGS_TAP[PARAM_SOLO])
        return True

    # --- strip <-> track mapping, Bank / Nudge (the bridge scrolls its map; EuControl streams every track) ---
    def object_for(self, unit: str, strip: int) -> int | None:
        return self.surface.track_objects.get(STRIP_TRACKS[unit] + strip + self.bank_offset)

    def strip_of(self, track: int) -> tuple[str, int] | None:
        for unit, first in STRIP_TRACKS.items():
            if 0 <= track - self.bank_offset - first < UNIT_STRIPS[unit]:
                return unit, track - self.bank_offset - first
        return None

    def track_for(self, obj: int) -> int | None:
        return next((t for t, o in self.surface.track_objects.items() if o == obj), None)

    def strip_for(self, obj: int) -> tuple[str, int] | None:
        track = self.track_for(obj)
        return self.strip_of(track) if track else None

    def bank_range(self) -> tuple[int, int]:
        """Lowest and highest strip offset. Right-justified, a session smaller than the surface ends on the last strip
        (offset < 0 leaves the first strips empty); a bigger one banks as usual."""
        spare = max(self.surface.track_objects, default=0) - BANK_STRIPS
        lowest = min(0, spare) if self.prefs["bank_align"] == "right" else 0
        return lowest, max(lowest, spare)

    def bank(self, step: int) -> None:
        lowest, highest = self.bank_range()
        self.set_bank_offset(max(lowest, min(self.bank_offset + step, highest)))

    def justify(self) -> None:
        """Starting position once track data arrives: the first bank, right-justified if preferred."""
        self.set_bank_offset(self.bank_range()[0])

    def set_bank_offset(self, offset: int) -> None:
        if offset != self.bank_offset and not self.touched:
            self.bank_offset = offset
            log.info("bank: strip 1 now shows track %d", offset + 1)
            self.repaint_strips()

    def repaint_strips(self) -> None:
        for unit, strip in ALL_STRIPS:
            obj = self.object_for(unit, strip)
            controls = self.controls.get(obj, {})
            fader = eucon_to_dcmd(controls[PARAM_FADER]) if PARAM_FADER in controls else None
            leds = {switch: bool(controls.get(param)) for param, switch in STATE_TO_SWITCH.items() if param != PARAM_MUTE}
            def paint(st, s=strip, f=fader, leds=leds):
                if f is not None:                  # unknown position: leave the motor where it is
                    st.set_fader(s, f)
                for switch, on in leds.items():    # mute LEDs come from refresh_mute_leds()
                    st.set_led(s, switch, on)
                st.set_text(s, NAME_CELL, "")
                st.set_meter(s, (0, 0, 0, 0))
            self.command(unit, paint)
            if obj is not None:
                self.show_label(obj)
                self.push_meter(obj)
        self.refresh_mute_leds()
        self.automation.refresh_leds(ALL_STRIPS)
        self.encoders.repaint(ALL_STRIPS)

    # --- status on the name cells until EuControl delivers track data ---
    def forget_objects(self) -> None:
        """EuControl assigns new object ids per connection, so cached per-object state is stale."""
        for cache in (self.names, self.fader_texts, self.controls, self.meter_inputs):
            cache.clear()
        self.mutes = MuteSolo()
        self.encoders.clear()
        self.sections.reset()

    async def show_status(self) -> None:
        while True:
            status = STATUS_WAITING_EUCON if not self.surface.ready.is_set() else STATUS_NO_TRACKS if not self.names else None
            if status != self.status:
                self.status = status
                log.info("status: %s", " ".join(status) if status else "track data")
                idle = status is not None
                self.command(MAIN_UNIT, lambda st, on=idle: [st.set_led(a, b, on) for a, b in IDLE_LEDS])
                if status is None:
                    self.justify()
                    self.repaint_strips()
                    self.loop.create_task(self.sections.prime())
                else:
                    for i, (unit, strip) in enumerate(ALL_STRIPS):
                        text = status[i] if i < len(status) else ""
                        self.command(unit, lambda st, s=strip, t=text: st.set_text(s, NAME_CELL, t))
            await asyncio.sleep(STATUS_REFRESH_S)

    # --- software flash: solo-implied mutes and Write mode (no hardware flash is known) ---
    async def blink(self) -> None:
        while True:
            await asyncio.sleep(BLINK_HALF_PERIOD_S)
            if self.mutes.soloed or self.automation.writing():
                self.blink_on = not self.blink_on
            elif self.blink_on:
                continue
            else:
                self.blink_on = True
            self.refresh_mute_leds()
            self.automation.refresh_leds(ALL_STRIPS)

    def refresh_mute_leds(self) -> None:
        for unit, strip in ALL_STRIPS:                     # every strip: un-muted ones must turn off too
            obj = self.object_for(unit, strip)
            value = LED_OFF if obj is None else self.mutes.mute_led(obj, self.blink_on)
            # Bind now: these run later on the worker thread, after the loop variables have moved on.
            self.command(unit, lambda st, s=strip, v=value: st.set_led(s, SWITCH_MUTE, v))

    # --- EUCON -> D-Command ---
    def from_eucon(self, obj: int, param: int, value: int) -> None:
        if param == PARAM_FOCUS_TRACK:
            self.focus_changed(obj, bool(value))
        self.controls.setdefault(obj, {})[param] = value
        self.encoders.on_control(obj, param, value)
        if param == PARAM_AUTOMATION:
            self.automation.refresh_leds(ALL_STRIPS)
        if param in (PARAM_MUTE, PARAM_SOLO):
            # Every track, on screen or not: implied mutes and Solo Clear depend on the whole session.
            if param == PARAM_MUTE:
                self.mutes.update_mute(obj, bool(value))
            else:
                self.mutes.update_solo(obj, bool(value))
                any_solo = bool(self.mutes.soloed)    # Solo Clear lights while anything is soloed
                self.command(MAIN_UNIT, lambda st: st.set_led(*SOLO_CLEAR, any_solo))
            self.refresh_mute_leds()
        where = self.strip_for(obj)
        if where is None:
            return
        unit, strip = where
        if param == PARAM_FADER and where not in self.touched:
            self.command(unit, lambda st: st.set_fader(strip, eucon_to_dcmd(value)))
        elif param in STATE_TO_SWITCH and param != PARAM_MUTE:   # mute LEDs come from refresh_mute_leds()
            self.command(unit, lambda st: st.set_led(strip, STATE_TO_SWITCH[param], bool(value)))

    def focus_changed(self, obj: int, focused: bool) -> None:
        """EuControl sets param 17 on the newly focused track; it need not clear the old one, so compare with ours."""
        if focused and obj != self.focus_obj:
            self.focus_obj = obj
            if not self.status:
                self.loop.create_task(self.sections.prime())     # EQ/DYN now follow this track
        elif not focused and obj == self.focus_obj:
            self.focus_obj = None
        self.push_section_meters()
        self.automation.refresh_leds(ALL_STRIPS)

    def counter_from_eucon(self, which: int, text: str) -> None:
        if which == COUNTER_SHOWN:
            self.command(MAIN_UNIT, lambda st: (st.set_counter(text), st.set_led(*COUNTER_MODE_LED[which], True)))

    def app_from_eucon(self, name: str) -> None:
        log.info("EuControl focused application: %r", name)

    def show_front_app(self, name: str) -> None:
        """Frontmost application on the soft key display's top row, one word per 6-char cell."""
        words = [] if name in APP_NAME_PLACEHOLDERS else name.split()
        cells = [w[:TEXT_CELL_CHARS] for w in words][:len(SOFTKEY_DISPLAY_TOP)]
        cells += [""] * (len(SOFTKEY_DISPLAY_TOP) - len(cells))
        log.info("front application: %r", name)
        self.command(MAIN_UNIT, lambda st: [st.set_text(a, b, t) for (a, b), t in zip(SOFTKEY_DISPLAY_TOP, cells)])

    def transport_from_eucon(self, button: int, state: int) -> None:
        if button in self.transport_leds:
            a, b = self.transport_leds[button]
            self.command(MAIN_UNIT, lambda st: st.set_led(a, b, bool(state)))

    # --- meters: strips (stereo L/R, mono level + GR) and the EQ/DYN sections (focused track) ---
    def meter_from_eucon(self, kind: str, obj: int, value: int) -> None:
        self.meter_inputs.setdefault(obj, {})[kind] = value
        self.push_meter(obj)

    def push_section_meters(self) -> None:
        inputs = self.meter_inputs.get(self.focus_obj, {})
        output = section_output_bits(max(inputs.get("left", 0), inputs.get("right", 0)))
        word = section_gr_bits(inputs.get("gr")) | output
        self.command(SECTION_UNIT, lambda st: st.set_section_meters(output, word))

    def push_meter(self, obj: int) -> None:
        """Stereo tracks: L/R on the two columns. Mono: level left, dynamics gain reduction right (manual p.89/130)."""
        if obj == self.focus_obj:
            self.push_section_meters()
        inputs = self.meter_inputs.get(obj, {})
        where = self.strip_for(obj)
        if where is None:
            return
        clip = bool(inputs.get("clip"))
        right = level_bits(inputs["right"], clip) if "right" in inputs else gr_bits(inputs.get("gr", GR_UNITY))
        unit, strip, words = *where, (level_bits(inputs.get("left", 0), clip), 0, right, 0)
        self.command(unit, lambda st: st.set_meter(strip, words))

    # --- names ---
    def text_from_eucon(self, obj: int, param: int, text: str) -> None:
        self.encoders.on_text(obj, param, text)
        if param == PARAM_TRACK_NAME:
            self.names[obj] = text
        elif param == PARAM_FADER_TEXT:
            self.fader_texts[obj] = text
        if param == PARAM_TRACK_NUMBER and self.status is None:
            # Strip -> object changed for every shifted track; repaint once the burst is over.
            if self.renumbered is None:
                self.renumbered = self.loop.call_later(RENUMBER_REPAINT_S, self.repaint_after_renumber)
        elif param in (PARAM_TRACK_NAME, PARAM_TRACK_NUMBER, PARAM_FADER_TEXT):
            self.show_label(obj)

    def repaint_after_renumber(self) -> None:
        self.renumbered = None
        self.bank(0)                                   # re-clamp: the session may have grown past the old range
        self.repaint_strips()

    def show_label(self, obj: int) -> None:
        """Name cell: the fader's dB while it is touched (manual p.47), otherwise the track name."""
        where = self.strip_for(obj)
        if where is None:
            return
        if where in self.touched and obj in self.fader_texts:
            text = fit_value(self.fader_texts[obj])
        elif obj in self.names:
            text = abbreviate(self.names[obj])
        else:
            return
        unit, strip = where
        self.command(unit, lambda st: st.set_text(strip, NAME_CELL, text))
