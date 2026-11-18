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
    APP_NAME_PLACEHOLDERS, BLINK_HALF_PERIOD_S, CONTROL_FLAGS_FOLDER, CONTROL_FLAGS_RESET, CONTROL_FLAGS_TAP, COUNTER_MODE_LED,
    COUNTER_SHOWN, DYN_SECTION, EQ_SECTION, FLASH_S, IDLE_LEDS, PARAM_AUTOMATION, PARAM_FADER, PARAM_FOLDER_MEMBER, PARAM_FOLDER_OPEN,
    PARAM_FADER_TEXT, PARAM_FADER_TOUCH, PARAM_FOCUS_TRACK, PARAM_INPUT_MONITOR, PARAM_MUTE, PARAM_REC_ENABLE,
    PARAM_RESET, PARAM_SELECT, PARAM_SOLO, PARAM_TRACK_NAME, PARAM_TRACK_NUMBER, READOUT_HOLD_S, FOLDER_OPEN_WAIT_S, RENUMBER_REPAINT_S,
    SELECT_TAP_VALUE, SOFTKEY_DISPLAY_TOP, SOLO_CLEAR, STATUS_NO_TRACKS, STATUS_REFRESH_S, STATUS_WAITING_EUCON,
    STRIP_KNOB_ROWS, SWITCH_AUTO_MODE, SWITCH_AUTO_TRIM, SYNC_REFRESH_S, TEXT_CELL_CHARS,
)
from bridge.dcmd.surface import EncoderTurn, FaderMove, Switch, is_fader_touch, is_knob
from bridge.dcmd.worker import ConsoleWorker
from bridge.encoders import StripEncoders
from bridge.gestures import Gestures
from bridge.hardware import Hardware
from bridge.eucon.server import Surface
from bridge.mapping import (
    AUTOMATION_ACTIONS, HELD_ACTIONS, Profile, parse_softkey, softkey_label, TRACK_ACTIONS, TRANSPORT_ACTIONS, TRANSPORT_HOLD_ACTIONS, Address,
)
from bridge.meters import section_gr_bits, section_output_bits
from bridge.mutes import MuteSolo
from bridge.sections import Sections
from bridge.sends import Sends
from bridge.strips import TRACK_PARAMS, Strips
from bridge.taper import dcmd_to_eucon

log = logging.getLogger("bridge")
LAG_REPORT_EVERY = 30

GANG_PARAMS = (PARAM_MUTE, PARAM_SOLO, PARAM_REC_ENABLE, PARAM_INPUT_MONITOR)   # Do to All/Selected applies
BANK_STEPS = {"bank.left": -1, "bank.right": 1}       # in banks of every strip; nudge moves by one strip
NUDGE_STEPS = {"nudge.left": -1, "nudge.right": 1}
SYNC_EVERY_TICKS = max(1, round(SYNC_REFRESH_S / BLINK_HALF_PERIOD_S))


class Bridge:
    def __init__(self, loop: asyncio.AbstractEventLoop, surface: Surface, profile: Profile | None = None,
                 hardware: Hardware | None = None):
        self.loop = loop
        self.hw = hardware or Hardware()
        self.surface = surface
        profile = profile or Profile()                                  # bridge/mapping.py
        self.mapping, self.gesture_map = profile.main, profile.main_gestures     # main-unit switch -> action
        self.strip_map, self.strip_gesture_map = profile.strip, profile.strip_gestures   # strip template
        self.prefs = profile.prefs
        self.gestures = Gestures(loop, self.fire_gesture)
        self.strip_gestures = Gestures(loop, self.fire_strip_gesture)
        self.transport_leds = {TRANSPORT_ACTIONS.get(act, TRANSPORT_HOLD_ACTIONS.get(act)): address
                               for address, act in self.mapping.items() if act.startswith("transport.")}
        self.touched: set[tuple[str, int]] = set()
        self.names: dict[int, str] = {}               # object -> track name (may arrive before its track number)
        self.fader_texts: dict[int, str] = {}         # object -> fader dB readout
        self.controls: dict[int, dict[int, int]] = {}   # object -> param -> last EuControl value (repaint on bank)
        self.meter_inputs: dict[int, dict[str, int]] = {}   # object -> latest left/right/gr/clip values
        self.bank_offset = 0                           # tracks scrolled off the left edge
        self.layout: list[int | None] | None = None    # explicit strip -> object (None = blank), e.g. a folder spill
        self.focus_obj: int | None = None              # track shown in the EQ/DYN sections (EUCON param 17)
        self.status: tuple[str, ...] | None = None    # message on the name cells while there is no track data
        self.blink_on = True
        self.renumbered: asyncio.TimerHandle | None = None   # pending repaint after tracks were renumbered
        self.held: set[str] = set()                   # held actions: modifiers, Do to All/Selected
        self.console_lag: list[float] = []
        self.mutes = MuteSolo()
        self.automation = Automation(self)
        self.worker = ConsoleWorker(self.hw.units, self.from_console_thread)
        self.sections = Sections(self.surface_send, self.section_ring, self.section_text, self.section_led)
        self.encoders = StripEncoders(self.surface_control, self.command, self.object_for, self.strip_for)
        self.strips = Strips(self)
        self.sends = Sends(self)
        self.sections.on_update = self.sends.on_update
        surface.on_control = self.from_eucon
        surface.on_text = self.text_from_eucon
        surface.on_label = self.sections.on_label
        surface.on_knob = self.sections.on_knob
        surface.on_meter = self.meter_from_eucon
        surface.on_session_start = self.forget_objects
        surface.on_tracks_removed = self.tracks_removed
        surface.on_softkeys = self.softkey_leds
        surface.on_transport = self.transport_from_eucon
        surface.on_counter = self.counter_from_eucon
        surface.on_app = self.app_from_eucon

    # --- plumbing ---
    def command(self, unit: str | None, fn) -> None:
        """Queue a change to a unit's desired state (applied on the console thread); no-op for a unit not fitted."""
        if unit in self.hw.units:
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
        self.command(self.hw.main, lambda st: st.set_ring(section, addr_b, bit))

    def section_led(self, section: int, addr_b: int, lit: bool) -> None:
        self.command(self.hw.main, lambda st: st.set_led(section, addr_b, lit))

    def section_text(self, section: int, cell: int, text: str) -> None:
        self.command(self.hw.main, lambda st: st.set_text(section, cell, text))

    def flash(self, unit: str, address: tuple[int, int]) -> None:
        self.command(unit, lambda st: st.set_led(*address, True))
        self.loop.call_later(FLASH_S, lambda: self.command(unit, lambda st: st.set_led(*address, False)))

    # --- D-Command -> EUCON ---
    async def from_console(self, event, received: float = 0.0) -> None:
        if event.unit == self.hw.main and not isinstance(event, FaderMove) and event.a in (EQ_SECTION, DYN_SECTION) \
                and is_knob(event.a, event.b):
            await self.section_knob(event, received)
        elif not isinstance(event, FaderMove) and event.b in STRIP_KNOB_ROWS and event.a < self.hw.strips_on(event.unit):
            if isinstance(event, EncoderTurn):
                await self.encoders.turn(event.unit, event.a, event.b, event.delta)
            else:
                await self.encoders.touch(event.unit, event.a, event.b, event.pressed)
        elif isinstance(event, Switch) and event.unit == self.hw.main and event.a in (EQ_SECTION, DYN_SECTION):
            if event.pressed and self.surface.ready.is_set():
                await self.sections.press(event.a, event.b)
        elif isinstance(event, Switch) and event.unit == self.hw.main and await self.main_switch(event):
            pass
        elif isinstance(event, Switch):
            await self.strip_switch(event)
        elif isinstance(event, FaderMove):
            # The motor returns to its last target on release, so follow the hand like PT does (S7 echo).
            unit, strip, position = event.unit, event.strip, event.position
            self.command(unit, lambda st: st.set_fader(strip, position))
            if (slot := self.sends.slot(unit, strip)) is not None:
                await self.sends.move(slot, position)
                return
            obj = self.object_for(event.unit, event.strip)
            if obj is not None and self.surface.ready.is_set():
                value = dcmd_to_eucon(event.position)
                # What we sent is the fader's state until EuControl reports otherwise; without this the periodic
                # repaint could pull the motor back to the pre-move value if EuControl does not echo our own moves.
                self.controls.setdefault(obj, {})[PARAM_FADER] = value
                await self.surface.send_control(obj, PARAM_FADER, value)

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
        if is_fader_touch(event):
            key, obj = (event.unit, event.a), self.object_for(event.unit, event.a)
            (self.touched.add if event.pressed else self.touched.discard)(key)
            if (slot := self.sends.slot(*key)) is not None:
                await self.sends.touch(slot, event.pressed)
                return
            if obj is not None:
                if event.pressed:
                    self.strips.update(obj, self.strips.name)
                else:
                    self.loop.call_later(READOUT_HOLD_S, self.strips.update, obj, self.strips.name)
            if obj is not None and self.surface.ready.is_set():
                await self.surface.send_control(obj, PARAM_FADER_TOUCH, int(event.pressed))
                if event.pressed and "modifier.option" in self.held:   # Option + touch: fader to 0 dB (E5 reset)
                    await self.surface.send_control(obj, PARAM_RESET, 0, CONTROL_FLAGS_RESET)
        elif event.a < self.hw.strips_on(event.unit):
            if extra := self.strip_gesture_map.get(event.b):
                self.strip_gestures.feed((event.unit, event.a, event.b), event.pressed, set(extra))
            elif event.pressed and (action := self.strip_map.get(event.b)):
                await self.strip_action(action, event.unit, event.a)

    def fire_strip_gesture(self, key: tuple[str, int, int], gesture: str) -> None:
        unit, strip, switch = key
        action = self.strip_map.get(switch) if gesture == "press" else self.strip_gesture_map[switch].get(gesture)
        if isinstance(action, str):
            self.loop.create_task(self.strip_action(action, unit, strip))

    async def strip_action(self, action: str, unit: str, strip: int) -> None:
        """A strip-template action on that strip's track; any other action works as on the main unit."""
        if action not in TRACK_ACTIONS:
            await self.tap(action, (unit, strip))
            return
        if action == "track.sends_on_faders" and self.sends.obj is not None:   # from any strip: back to tracks
            await self.sends.toggle(self.sends.obj)
            return
        if action == "track.folder_spill" and self.layout is not None:
            self.set_layout(None)
            return
        obj = self.object_for(unit, strip)
        if obj is None or not self.surface.ready.is_set():
            return
        if action == "track.sends_on_faders":
            await self.sends.toggle(obj)
        elif action == "track.folder_spill":
            await self.folder_spill(obj)
        elif action == "track.folder_open":
            await self.surface.send_control(obj, PARAM_FOLDER_OPEN, 1, CONTROL_FLAGS_FOLDER)
        elif action in TRACK_PARAMS:
            if TRACK_PARAMS[action] == PARAM_MUTE:
                self.mutes.mute_pressed(obj)
            await self.tap_strip_switch(obj, TRACK_PARAMS[action])
        else:
            switch = SWITCH_AUTO_MODE if action == "track.automation" else SWITCH_AUTO_TRIM
            await self.automation.strip_switch(obj, switch, backward="modifier.shift" in self.held)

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
        address = (event.a, event.b)
        if extra := self.gesture_map.get(address):
            self.gestures.feed(address, event.pressed, set(extra))
            return True
        if (action := self.mapping.get(address)) is None:
            return False
        await self.run_action(action, event.pressed, address)
        return True

    def fire_gesture(self, address: Address, gesture: str) -> None:
        action = self.mapping.get(address) if gesture == "press" else self.gesture_map[address].get(gesture)
        if isinstance(action, str):
            self.loop.create_task(self.tap(action, address))

    async def tap(self, action: str, address: Address) -> None:
        await self.run_action(action, True, address)
        await self.run_action(action, False, address)

    async def run_action(self, action: str, pressed: bool, address: Address) -> None:
        if action in HELD_ACTIONS:
            (self.held.add if pressed else self.held.discard)(action)
        elif (softkey := self.softkey_for(action)) is not None:     # EuControl soft key: press and release
            if self.surface.ready.is_set():
                await self.surface.send_softkey(*softkey, pressed)
        elif action in TRANSPORT_HOLD_ACTIONS:                      # Rewind / FF run while held
            if self.surface.ready.is_set():
                await self.surface.send_transport(TRANSPORT_HOLD_ACTIONS[action], int(pressed))
        elif not pressed:
            pass
        elif action in BANK_STEPS or action in NUDGE_STEPS:
            self.flash(self.hw.main, address)
            self.bank(BANK_STEPS[action] * len(self.hw.strips) if action in BANK_STEPS else NUDGE_STEPS[action])
        elif not self.surface.ready.is_set():
            pass
        elif action in TRANSPORT_ACTIONS:
            await self.surface.send_transport(TRANSPORT_ACTIONS[action])
        elif action in AUTOMATION_ACTIONS or action == "automation.trim":
            await self.automation.global_mode(AUTOMATION_ACTIONS.get(action))
        elif action == "solo_clear":
            for obj in sorted(self.mutes.soloed):
                await self.surface.send_control(obj, PARAM_SOLO, 1, CONTROL_FLAGS_TAP[PARAM_SOLO])

    # --- EuControl soft keys by label: press the key showing that label, light the switch while the key is lit ---
    def softkey_for(self, action: str) -> tuple[int, int] | None:
        label = softkey_label(action)
        return self.surface.softkeys.find(label) if label else parse_softkey(action)

    def softkey_leds(self) -> None:
        keys = self.surface.softkeys
        for (a, b), action in self.mapping.items():
            if label := softkey_label(action):
                self.command(self.hw.main, lambda st, a=a, b=b, on=keys.lit(label): st.set_led(a, b, on))

    # --- strip <-> track mapping, Bank / Nudge (the bridge scrolls its map; EuControl streams every track) ---
    def object_for(self, unit: str, strip: int) -> int | None:
        """The track on a strip; none while the strip shows a send."""
        if self.sends.slot(unit, strip) is not None:
            return None
        i = self.hw.index(unit, strip)
        if self.layout is not None:
            return self.layout[i] if i < len(self.layout) else None
        return self.surface.track_objects.get(i + 1 + self.bank_offset)

    def strip_of(self, track: int) -> tuple[str, int] | None:
        i = track - 1 - self.bank_offset
        where = self.hw.strips[i] if 0 <= i < len(self.hw.strips) else None
        return where if where and self.sends.slot(*where) is None else None

    def track_for(self, obj: int) -> int | None:
        return next((t for t, o in self.surface.track_objects.items() if o == obj), None)

    def strip_for(self, obj: int) -> tuple[str, int] | None:
        if self.layout is not None:
            where = self.hw.strips[self.layout.index(obj)] if obj in self.layout[:len(self.hw.strips)] else None
            return where if where and self.sends.slot(*where) is None else None
        track = self.track_for(obj)
        return self.strip_of(track) if track else None

    def set_layout(self, layout: list[int | None] | None) -> None:
        self.layout = layout
        self.strips.paint_all()

    async def folder_spill(self, folder: int) -> None:
        """The folder and its members side by side at the sends_align end; again (any strip) to return."""
        if self.layout is not None:
            self.set_layout(None)
            return
        if not self.controls.get(folder, {}).get(PARAM_FOLDER_OPEN):     # closed members have no track numbers
            await self.surface.send_control(folder, PARAM_FOLDER_OPEN, 1, CONTROL_FLAGS_FOLDER)
            await asyncio.sleep(FOLDER_OPEN_WAIT_S)
        members, track = [], self.track_for(folder)
        while track and (o := self.surface.track_objects.get(track + len(members) + 1)) \
                and PARAM_FOLDER_MEMBER in self.controls.get(o, {}):
            members.append(o)
        if not members:
            log.info("folder spill: track %s has no folder members", track)
            return
        spill = [folder, *members][:len(self.hw.strips)]
        blanks = [None] * (len(self.hw.strips) - len(spill))
        self.set_layout(blanks + spill if self.prefs.get("sends_align", "right") == "right" else spill + blanks)

    def bank_range(self) -> tuple[int, int]:
        """Lowest and highest strip offset. Right-justified, a session smaller than the surface ends on the last strip
        (offset < 0 leaves the first strips empty); a bigger one banks as usual."""
        spare = max(self.surface.track_objects, default=0) - len(self.hw.strips)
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
            self.strips.paint_all()

    # --- status on the name cells until EuControl delivers track data ---
    def forget_objects(self) -> None:
        """EuControl assigns new object ids per connection, so cached per-object state is stale."""
        for cache in (self.names, self.fader_texts, self.controls, self.meter_inputs):
            cache.clear()
        self.mutes = MuteSolo()
        self.encoders.clear()
        self.sections.reset()

    def tracks_removed(self, objs: list[int]) -> None:
        for obj in objs:
            for cache in (self.names, self.fader_texts, self.controls, self.meter_inputs):
                cache.pop(obj, None)
            self.mutes.forget(obj)             # a deleted soloed track must not keep Solo Clear lit
        self.bank(0)                           # re-clamp: the session shrank
        self.strips.paint_all()

    async def show_status(self) -> None:
        while True:
            status = STATUS_WAITING_EUCON if not self.surface.ready.is_set() else STATUS_NO_TRACKS if not self.names else None
            if status != self.status:
                self.status = status
                log.info("status: %s", " ".join(status) if status else "track data")
                idle = status is not None
                self.command(self.hw.main, lambda st, on=idle: [st.set_led(a, b, on) for a, b in IDLE_LEDS])
                if status is None:
                    self.justify()
                    self.loop.create_task(self.sections.prime())
                self.strips.paint_all()                # the name cells show the status while there is one
            await asyncio.sleep(STATUS_REFRESH_S)

    # --- software flash (solo-implied mutes, Write mode; no hardware flash is known) and the periodic full repaint ---
    async def tick(self) -> None:
        ticks = 0
        while True:
            await asyncio.sleep(BLINK_HALF_PERIOD_S)
            ticks += 1
            blinking = bool(self.mutes.soloed) or self.automation.writing()
            self.blink_on = not self.blink_on if blinking else True
            if ticks % SYNC_EVERY_TICKS == 0 and self.status is None:
                self.strips.paint_all()
            elif blinking:
                self.strips.leds_all()

    # --- EUCON -> D-Command ---
    def from_eucon(self, obj: int, param: int, value: int) -> None:
        if param == PARAM_FOCUS_TRACK:
            self.focus_changed(obj, bool(value))
        self.controls.setdefault(obj, {})[param] = value
        self.encoders.on_control(obj, param, value)
        if param in (PARAM_MUTE, PARAM_SOLO):
            # Every track, on screen or not: implied mutes and Solo Clear depend on the whole session.
            (self.mutes.update_mute if param == PARAM_MUTE else self.mutes.update_solo)(obj, bool(value))
            self.strips.leds_all()
        elif param == PARAM_AUTOMATION:
            self.strips.update(obj, self.strips.leds)
            self.automation.global_leds()
        elif param in TRACK_PARAMS.values():
            self.strips.update(obj, self.strips.leds)
        elif param == PARAM_FADER:
            self.strips.update(obj, self.strips.fader)

    def focus_changed(self, obj: int, focused: bool) -> None:
        """EuControl sets param 17 on the newly focused track; it need not clear the old one, so compare with ours."""
        if focused and obj != self.focus_obj:
            self.focus_obj = obj
            if not self.status:
                self.loop.create_task(self.sections.prime())     # EQ/DYN now follow this track
        elif not focused and obj == self.focus_obj:
            self.focus_obj = None
        self.push_section_meters()
        self.automation.global_leds()

    def counter_from_eucon(self, which: int, text: str) -> None:
        if which == COUNTER_SHOWN:
            self.command(self.hw.main, lambda st: (st.set_counter(text), st.set_led(*COUNTER_MODE_LED[which], True)))

    def app_from_eucon(self, name: str) -> None:
        log.info("EuControl focused application: %r", name)

    def show_front_app(self, name: str) -> None:
        """Frontmost application on the soft key display's top row, one word per 6-char cell."""
        words = [] if name in APP_NAME_PLACEHOLDERS else name.split()
        cells = [w[:TEXT_CELL_CHARS] for w in words][:len(SOFTKEY_DISPLAY_TOP)]
        cells += [""] * (len(SOFTKEY_DISPLAY_TOP) - len(cells))
        log.info("front application: %r", name)
        self.command(self.hw.main, lambda st: [st.set_text(a, b, t) for (a, b), t in zip(SOFTKEY_DISPLAY_TOP, cells)])

    def transport_from_eucon(self, button: int, state: int) -> None:
        if button in self.transport_leds:
            a, b = self.transport_leds[button]
            self.command(self.hw.main, lambda st: st.set_led(a, b, bool(state)))

    # --- meters: strips (stereo L/R, mono level + GR) and the EQ/DYN sections (focused track) ---
    def meter_from_eucon(self, kind: str, obj: int, value: int) -> None:
        self.meter_inputs.setdefault(obj, {})[kind] = value
        self.push_meter(obj)

    def push_section_meters(self) -> None:
        inputs = self.meter_inputs.get(self.focus_obj, {})
        output = section_output_bits(max(inputs.get("left", 0), inputs.get("right", 0)))
        word = section_gr_bits(inputs.get("gr")) | output
        self.command(self.hw.main, lambda st: st.set_section_meters(output, word))

    def push_meter(self, obj: int) -> None:
        if obj == self.focus_obj:
            self.push_section_meters()
        self.strips.update(obj, self.strips.meter)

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
            self.strips.update(obj, self.strips.name)

    def repaint_after_renumber(self) -> None:
        self.renumbered = None
        self.bank(0)                                   # re-clamp: the session may have grown past the old range
        self.strips.paint_all()
