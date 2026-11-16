"""The bridge: D-Command <-> emulated Avid Control <-> EuControl <-> Pro Tools.

usage: python -m bridge --capture captures/ipadctl__app_launch_connect__pt_quit__run2.pcap

  D-Command fader touch + move  -> EUCON touch (param 12) + fader value (param 9) for that strip's track
  EuControl fader value         -> D-Command motor, unless that fader is being touched
  Mute / Solo / Select switches -> EUCON taps; EuControl's mute/solo/select state -> the switch LEDs
  EuControl track names         -> bottom scribble cell (6-char abbreviation)
Close the Avid Control app first (EuControl accepts one Avid Control). Pro Tools must be in EUCON mode.
"""

from __future__ import annotations

import argparse
import asyncio
import logging
import signal
import time

from bridge.constants import (
    AUTO_CYCLE, AUTO_LATCH, AUTO_MODE_LEDS, AUTO_OFF, AUTO_TOUCH, AUTO_TOUCH_LATCH, AUTO_TRIM_BIT, AUTO_WRITE,
    BANK_LEFT, BANK_RIGHT, BANK_UNIT, BLINK_HALF_PERIOD_S, CONSOLE_TRANSPORT, CONSOLE_TRANSPORT_HOLD,
    CONTROL_FLAGS_AUTOMATION, CONTROL_FLAGS_TAP, COUNTER_MODE_LED, COUNTER_SHOWN, DO_TO_ALL, DYN_SECTION, EQ_SECTION,
    EUCON_PORT, EXPLICIT_MUTE_WINDOW_S, FLASH_S, GLOBAL_AUTO_MODES, GLOBAL_AUTO_TRIM, GLOBAL_LED_MIRROR, GR_UNITY,
    LED_OFF, LED_ON, MAIN_UNIT, NAME_CELL, NUDGE_LEFT, NUDGE_RIGHT, PARAM_AUTOMATION, PARAM_FADER, PARAM_FADER_TEXT,
    PARAM_FADER_TOUCH, PARAM_FOCUS_TRACK, PARAM_INPUT_MONITOR, PARAM_MUTE, PARAM_REC_ENABLE, PARAM_SELECT, PARAM_SOLO,
    PARAM_TRACK_NAME, PARAM_TRACK_NUMBER, READOUT_HOLD_S, SELECT_TAP_VALUE, SOLO_CLEAR, STATUS_NO_TRACKS,
    STATUS_REFRESH_S, STATUS_WAITING_EUCON, STRIP_AUTO_LEDS, STRIP_AUTO_LED_TRIM, STRIP_AUTO_LED_WRITE,
    STRIP_KNOB_ROWS, STRIP_TRACKS, SWITCH_AUTO_MODE, SWITCH_AUTO_TRIM, SWITCH_INPUT_MONITOR, SWITCH_MUTE,
    SWITCH_REC_ENABLE, SWITCH_SELECT, SWITCH_SOLO, UNIT_STRIPS,
)
from bridge.dcmd.surface import EncoderTurn, FaderMove, Switch, is_fader_touch, is_knob
from bridge.dcmd.worker import ConsoleWorker
from bridge.eucon import script as surface_script
from bridge.eucon.server import Surface, advertise
from bridge.taper import dcmd_to_eucon, eucon_to_dcmd
from bridge.meters import gr_bits, level_bits, section_gr_bits, section_output_bits
from bridge.encoders import StripEncoders
from bridge.sections import Sections
from bridge.text import abbreviate, fit_value

log = logging.getLogger("bridge")
SECTION_UNIT = "D-CMD-M"               # EQ and DYN sections live on the main unit
LAG_REPORT_EVERY = 30

SWITCH_TO_PARAM = {SWITCH_MUTE: PARAM_MUTE, SWITCH_SOLO: PARAM_SOLO, SWITCH_SELECT: PARAM_SELECT,
                   SWITCH_REC_ENABLE: PARAM_REC_ENABLE, SWITCH_INPUT_MONITOR: PARAM_INPUT_MONITOR}
STATE_TO_SWITCH = {param: switch for switch, param in SWITCH_TO_PARAM.items()}
TRANSPORT_SWITCH = {button: address for address, button in (CONSOLE_TRANSPORT | CONSOLE_TRANSPORT_HOLD).items()}
BANK_STRIPS = sum(UNIT_STRIPS.values())
BANK_STEPS = {BANK_LEFT: -BANK_STRIPS, BANK_RIGHT: BANK_STRIPS, NUDGE_LEFT: -1, NUDGE_RIGHT: 1}
ALL_STRIPS = [(unit, strip) for unit, count in UNIT_STRIPS.items() for strip in range(count)]


def next_auto(mode: int) -> int:
    """The strip auto switch steps Read -> Touch -> Latch -> Write -> Off, keeping Trim."""
    base = mode & ~AUTO_TRIM_BIT
    step = AUTO_CYCLE[(AUTO_CYCLE.index(base) + 1) % len(AUTO_CYCLE)] if base in AUTO_CYCLE else AUTO_CYCLE[0]
    return step | (mode & AUTO_TRIM_BIT)


class Bridge:
    def __init__(self, loop: asyncio.AbstractEventLoop, surface: Surface):
        self.loop = loop
        self.surface = surface
        self.touched: set[tuple[str, int]] = set()
        self.names: dict[int, str] = {}               # object -> track name (may arrive before its track number)
        self.fader_texts: dict[int, str] = {}         # object -> fader dB readout
        self.controls: dict[int, dict[int, int]] = {}   # object -> param -> last EuControl value (repaint on bank)
        self.bank_offset = 0                           # tracks scrolled off the left edge
        self.do_to_all = False                         # Do to All held: global automation hits every track
        self.focus_obj: int | None = None              # track shown in the EQ/DYN sections (EUCON param 17)
        self.status: tuple[str, ...] | None = None    # message on the name cells while there is no track data
        # EuControl reports solo-implied mutes as plain mute=1; infer which mutes are explicit (ICON flashes implied).
        self.muted: set[int] = set()                  # tracks with mute state 1
        self.soloed: set[int] = set()
        self.explicit_mutes: set[int] = set()
        self.mute_pressed_at: dict[int, float] = {}
        self.blink_on = True
        self.console_lag: list[float] = []
        self.worker = ConsoleWorker(tuple(STRIP_TRACKS), self.from_console_thread)
        surface.on_control = self.from_eucon
        surface.on_text = self.text_from_eucon
        self.sections = Sections(self.surface_send, self.section_ring, self.section_text, self.section_led)
        surface.on_label = self.sections.on_label
        surface.on_knob = self.sections.on_knob
        surface.on_meter = self.meter_from_eucon
        self.meter_inputs: dict[int, dict[str, int]] = {}   # object -> latest left/right/gr/clip values
        self.encoders = StripEncoders(self.surface_control, self.worker.command, self.object_for, self.strip_for)
        surface.on_session_start = self.forget_objects
        surface.on_transport = self.transport_from_eucon
        surface.on_counter = self.counter_from_eucon

    # --- D-Command -> EUCON (events arrive on the worker thread) ---
    def from_console_thread(self, event) -> None:
        received = time.monotonic()
        self.loop.call_soon_threadsafe(lambda: self.loop.create_task(self.from_console(event, received)))

    async def surface_control(self, obj: int, param: int, value: int, flags: bytes) -> None:
        if self.surface.ready.is_set():
            await self.surface.send_control(obj, param, value, flags)

    async def surface_send(self, msg: bytes) -> None:
        if self.surface.ready.is_set():
            await self.surface.send_raw(msg)

    def section_ring(self, section: int, addr_b: int, bit: int | None) -> None:
        self.worker.command(SECTION_UNIT, lambda st: st.set_ring(section, addr_b, bit))

    def section_led(self, section: int, addr_b: int, lit: bool) -> None:
        self.worker.command(SECTION_UNIT, lambda st: st.set_led(section, addr_b, lit))

    def section_text(self, section: int, cell: int, text: str) -> None:
        self.worker.command(SECTION_UNIT, lambda st: st.set_text(section, cell, text))

    async def from_console(self, event, received: float = 0.0) -> None:
        if event.unit == SECTION_UNIT and not isinstance(event, FaderMove) and event.a in (EQ_SECTION, DYN_SECTION) \
                and is_knob(event.a, event.b):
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
            return
        if not isinstance(event, FaderMove) and event.b in STRIP_KNOB_ROWS and event.a < UNIT_STRIPS[event.unit]:
            if isinstance(event, EncoderTurn):
                await self.encoders.turn(event.unit, event.a, event.b, event.delta)
            else:
                await self.encoders.touch(event.unit, event.a, event.b, event.pressed)
            return
        if isinstance(event, Switch) and event.unit == SECTION_UNIT and event.a in (EQ_SECTION, DYN_SECTION):
            if event.pressed and self.surface.ready.is_set():
                await self.sections.press(event.a, event.b)
            return
        if isinstance(event, Switch) and event.unit == MAIN_UNIT and await self.main_switch(event):
            return
        if isinstance(event, Switch) and event.pressed and event.unit == BANK_UNIT and (event.a, event.b) in BANK_STEPS:
            self.flash(event.unit, (event.a, event.b))
            self.bank(BANK_STEPS[(event.a, event.b)])
        elif isinstance(event, Switch) and event.pressed and event.b in (SWITCH_AUTO_MODE, SWITCH_AUTO_TRIM) \
                and event.a < UNIT_STRIPS[event.unit]:
            if (obj := self.object_for(event.unit, event.a)) is not None:
                mode = self.mode(obj)
                await self.set_automation([obj], next_auto(mode) if event.b == SWITCH_AUTO_MODE else mode ^ AUTO_TRIM_BIT)
        elif isinstance(event, Switch) and is_fader_touch(event):
            key, obj = (event.unit, event.a), self.object_for(event.unit, event.a)
            (self.touched.add if event.pressed else self.touched.discard)(key)
            if obj is not None:
                if event.pressed:
                    self.show_label(obj)
                else:
                    self.loop.call_later(READOUT_HOLD_S, self.show_label, obj)
            if obj is not None and self.surface.ready.is_set():
                await self.surface.send_control(obj, PARAM_FADER_TOUCH, int(event.pressed))
        elif isinstance(event, Switch) and event.pressed and event.b in SWITCH_TO_PARAM and event.a < UNIT_STRIPS[event.unit]:
            obj, param = self.object_for(event.unit, event.a), SWITCH_TO_PARAM[event.b]
            if param == PARAM_MUTE:
                self.mute_pressed_at[STRIP_TRACKS[event.unit] + event.a + self.bank_offset] = time.monotonic()
            if obj is not None and self.surface.ready.is_set():
                await self.surface.send_control(obj, param, SELECT_TAP_VALUE.get(param, 1), CONTROL_FLAGS_TAP[param])
        elif isinstance(event, FaderMove):
            # The motor returns to its last target on release, so follow the hand like PT does (S7 echo).
            unit, strip, position = event.unit, event.strip, event.position
            self.worker.command(unit, lambda st: st.set_fader(strip, position))
            obj = self.object_for(event.unit, event.strip)
            if obj is not None and self.surface.ready.is_set():
                await self.surface.send_control(obj, PARAM_FADER, dcmd_to_eucon(event.position))

    # --- Main-unit switches: transport, global automation, Solo Clear ---
    async def main_switch(self, event: Switch) -> bool:
        """Handle a main-unit switch; False if it is not one of these."""
        address = (event.a, event.b)
        if address == DO_TO_ALL:
            self.do_to_all = event.pressed
        elif address in CONSOLE_TRANSPORT_HOLD:                      # Rewind / FF run while held
            if self.surface.ready.is_set():
                await self.surface.send_transport(CONSOLE_TRANSPORT_HOLD[address], int(event.pressed))
        elif not event.pressed or not self.surface.ready.is_set():
            return address in CONSOLE_TRANSPORT or address in GLOBAL_AUTO_MODES or address in (GLOBAL_AUTO_TRIM, SOLO_CLEAR)
        elif address in CONSOLE_TRANSPORT:
            await self.surface.send_transport(CONSOLE_TRANSPORT[address])
        elif address in GLOBAL_AUTO_MODES:
            targets = self.automation_targets()
            await self.set_automation(targets, [GLOBAL_AUTO_MODES[address] | self.trim(o) for o in targets])
        elif address == GLOBAL_AUTO_TRIM:
            targets = self.automation_targets()
            await self.set_automation(targets, [self.mode(o) ^ AUTO_TRIM_BIT for o in targets])
        elif address == SOLO_CLEAR:
            for track in sorted(self.soloed):
                if (obj := self.surface.track_objects.get(track)) is not None:
                    await self.surface.send_control(obj, PARAM_SOLO, 1, CONTROL_FLAGS_TAP[PARAM_SOLO])
        else:
            return False
        return True

    def mode(self, obj: int) -> int:
        return self.controls.get(obj, {}).get(PARAM_AUTOMATION, AUTO_CYCLE[-1])

    def trim(self, obj: int) -> int:
        return self.mode(obj) & AUTO_TRIM_BIT

    def automation_targets(self) -> list[int]:
        objects = self.surface.track_objects.values()
        return list(objects) if self.do_to_all else [o for o in objects if self.controls.get(o, {}).get(PARAM_SELECT)]

    async def set_automation(self, objects: list[int], modes: list[int] | int) -> None:
        modes = modes if isinstance(modes, list) else [modes] * len(objects)
        for obj, mode in zip(objects, modes):
            await self.surface.send_control(obj, PARAM_AUTOMATION, mode, CONTROL_FLAGS_AUTOMATION)

    def counter_from_eucon(self, which: int, text: str) -> None:
        if which == COUNTER_SHOWN:
            self.worker.command(MAIN_UNIT, lambda st: (st.set_counter(text), st.set_led(*COUNTER_MODE_LED[which], True)))

    def transport_from_eucon(self, button: int, state: int) -> None:
        if button in TRANSPORT_SWITCH:
            a, b = TRANSPORT_SWITCH[button]
            self.worker.command(MAIN_UNIT, lambda st: st.set_led(a, b, bool(state)))

    def object_for(self, unit: str, strip: int) -> int | None:
        return self.surface.track_objects.get(STRIP_TRACKS[unit] + strip + self.bank_offset)

    def strip_of(self, track: int) -> tuple[str, int] | None:
        for unit, first in STRIP_TRACKS.items():
            if 0 <= track - self.bank_offset - first < UNIT_STRIPS[unit]:
                return unit, track - self.bank_offset - first
        return None

    # --- Bank / Nudge: the bridge scrolls its strip -> track map; EuControl already streams every track ---
    def bank(self, step: int) -> None:
        last_track = max(self.surface.track_objects, default=0)
        offset = max(0, min(self.bank_offset + step, last_track - BANK_STRIPS))
        if offset != self.bank_offset and not self.touched:
            self.bank_offset = offset
            log.info("bank: strips now start at track %d", offset + 1)
            self.repaint_strips()

    # --- Status on the name cells until EuControl delivers track data ---
    def forget_objects(self) -> None:
        """EuControl assigns new object ids per connection, so cached per-object state is stale."""
        for cache in (self.names, self.fader_texts, self.controls, self.meter_inputs):
            cache.clear()
        self.encoders.clear()
        self.sections.reset()

    async def show_status(self) -> None:
        while True:
            status = STATUS_WAITING_EUCON if not self.surface.ready.is_set() else STATUS_NO_TRACKS if not self.names else None
            if status != self.status:
                self.status = status
                log.info("status: %s", " ".join(status) if status else "track data")
                if status is None:
                    self.repaint_strips()
                    self.loop.create_task(self.sections.prime())
                else:
                    for i, (unit, strip) in enumerate(ALL_STRIPS):
                        text = status[i] if i < len(status) else ""
                        self.worker.command(unit, lambda st, s=strip, t=text: st.set_text(s, NAME_CELL, t))
            await asyncio.sleep(STATUS_REFRESH_S)

    def repaint_strips(self) -> None:
        for unit, strip in ALL_STRIPS:
            obj = self.object_for(unit, strip)
            controls = self.controls.get(obj, {})
            fader = eucon_to_dcmd(controls[PARAM_FADER]) if PARAM_FADER in controls else None
            solo, select = bool(controls.get(PARAM_SOLO)), bool(controls.get(PARAM_SELECT))
            def paint(st, s=strip, f=fader, so=solo, se=select):
                if f is not None:                  # unknown position: leave the motor where it is
                    st.set_fader(s, f)
                st.set_led(s, SWITCH_SOLO, so)
                st.set_led(s, SWITCH_SELECT, se)
                st.set_text(s, NAME_CELL, "")
                st.set_meter(s, (0, 0, 0, 0))
            self.worker.command(unit, paint)
            if obj is not None:
                self.show_label(obj)
                self.push_meter(obj)
        self.refresh_mute_leds()
        self.refresh_auto_leds()
        self.encoders.repaint(ALL_STRIPS)

    # --- EUCON -> D-Command ---
    def track_for(self, obj: int) -> int | None:
        return next((t for t, o in self.surface.track_objects.items() if o == obj), None)

    def strip_for(self, obj: int) -> tuple[str, int] | None:
        track = self.track_for(obj)
        return self.strip_of(track) if track else None

    def mute_led(self, track: int) -> int:
        if track not in self.muted:
            return LED_OFF
        implied = self.soloed and track not in self.explicit_mutes
        return LED_ON if not implied or self.blink_on else LED_OFF

    async def blink(self) -> None:
        """Software flash (the D-Command has no hardware flash we know of): solo-implied mutes and Write mode."""
        while True:
            await asyncio.sleep(BLINK_HALF_PERIOD_S)
            writing = any(self.mode(o) & ~AUTO_TRIM_BIT == AUTO_WRITE for o in self.surface.track_objects.values())
            if self.soloed or writing:
                self.blink_on = not self.blink_on
            elif self.blink_on:
                continue
            else:
                self.blink_on = True
            self.refresh_mute_leds()
            self.refresh_auto_leds()

    # --- Automation LEDs: strip RD/TC/LT/WR/TM and the global mode panel (focused track) ---
    def auto_leds_lit(self, mode: int) -> set[int]:
        lit = set(AUTO_MODE_LEDS.get(mode & ~AUTO_TRIM_BIT, ()))
        if STRIP_AUTO_LED_WRITE in lit and not self.blink_on:
            lit.discard(STRIP_AUTO_LED_WRITE)            # Write flashes, as in Pro Tools
        if mode & AUTO_TRIM_BIT:
            lit.add(STRIP_AUTO_LED_TRIM)
        return lit

    def refresh_auto_leds(self) -> None:
        for unit, strip in ALL_STRIPS:
            obj = self.object_for(unit, strip)
            lit = self.auto_leds_lit(self.mode(obj)) if obj is not None else set()
            self.worker.command(unit, lambda st, s=strip, l=lit: [st.set_led(s, b, b in l) for b in STRIP_AUTO_LEDS])
        mode = self.mode(self.focus_obj) if self.focus_obj is not None else AUTO_OFF
        base = mode & ~AUTO_TRIM_BIT
        on = {address for address, m in GLOBAL_AUTO_MODES.items()
              if m == base or (base == AUTO_TOUCH_LATCH and m in (AUTO_TOUCH, AUTO_LATCH))}
        if base == AUTO_WRITE and not self.blink_on:
            on = set()
        if mode & AUTO_TRIM_BIT:
            on.add(GLOBAL_AUTO_TRIM)
        leds = [(address, address in on) for address in (*GLOBAL_AUTO_MODES, GLOBAL_AUTO_TRIM)]
        self.worker.command(MAIN_UNIT, lambda st: [st.set_led(a, b, lit) or st.set_led(GLOBAL_LED_MIRROR, b, lit)
                                                   for (a, b), lit in leds])

    def flash(self, unit: str, address: tuple[int, int]) -> None:
        self.worker.command(unit, lambda st: st.set_led(*address, True))
        self.loop.call_later(FLASH_S, lambda: self.worker.command(unit, lambda st: st.set_led(*address, False)))

    def update_mute(self, track: int, muted: bool) -> None:
        pressed = time.monotonic() - self.mute_pressed_at.get(track, 0.0) < EXPLICIT_MUTE_WINDOW_S
        (self.muted.add if muted else self.muted.discard)(track)
        if not self.soloed or pressed:            # no solo active, or the user pressed it: a real mute
            (self.explicit_mutes.add if muted else self.explicit_mutes.discard)(track)

    def refresh_mute_leds(self) -> None:
        for unit, strip in ALL_STRIPS:                     # every strip: un-muted ones must turn off too
            track = STRIP_TRACKS[unit] + strip + self.bank_offset
            value = self.mute_led(track) if track in self.surface.track_objects else LED_OFF
            # Bind now: these run later on the worker thread, after the loop variables have moved on.
            self.worker.command(unit, lambda st, s=strip, v=value: st.set_led(s, SWITCH_MUTE, v))

    def from_eucon(self, obj: int, param: int, value: int) -> None:
        if param == PARAM_FOCUS_TRACK:
            self.focus_changed(obj, bool(value))
        self.controls.setdefault(obj, {})[param] = value
        self.encoders.on_control(obj, param, value)
        if param == PARAM_AUTOMATION:
            self.refresh_auto_leds()
        if param in (PARAM_MUTE, PARAM_SOLO) and (track := self.track_for(obj)) is not None:
            # Every track, on screen or not: implied mutes and Solo Clear depend on the whole session.
            if param == PARAM_MUTE:
                self.update_mute(track, bool(value))
            else:
                (self.soloed.add if value else self.soloed.discard)(track)
                any_solo = bool(self.soloed)          # Solo Clear lights while anything is soloed
                self.worker.command(MAIN_UNIT, lambda st: st.set_led(*SOLO_CLEAR, any_solo))
            self.refresh_mute_leds()
        where = self.strip_for(obj)
        if where is None:
            return
        unit, strip = where
        if param == PARAM_FADER and where not in self.touched:
            self.worker.command(unit, lambda st: st.set_fader(strip, eucon_to_dcmd(value)))
        elif param in STATE_TO_SWITCH and param != PARAM_MUTE:   # mute LEDs come from refresh_mute_leds()
            self.worker.command(unit, lambda st: st.set_led(strip, STATE_TO_SWITCH[param], bool(value)))

    def meter_from_eucon(self, kind: str, obj: int, value: int) -> None:
        """Stereo tracks: L/R on the two columns. Mono: level left, dynamics gain reduction right (manual p.89/130)."""
        self.meter_inputs.setdefault(obj, {})[kind] = value
        self.push_meter(obj)

    def focus_changed(self, obj: int, focused: bool) -> None:
        """EuControl sets param 17 on the newly focused track; it need not clear the old one, so compare with ours."""
        if focused and obj != self.focus_obj:
            self.focus_obj = obj
            if not self.status:
                self.loop.create_task(self.sections.prime())     # EQ/DYN now follow this track
        elif not focused and obj == self.focus_obj:
            self.focus_obj = None
        self.push_section_meters()
        self.refresh_auto_leds()

    def push_section_meters(self) -> None:
        """EQ/DYN section meters follow the focused track: its level, and its dynamics gain reduction if it has one."""
        inputs = self.meter_inputs.get(self.focus_obj, {})
        output = section_output_bits(max(inputs.get("left", 0), inputs.get("right", 0)))
        word = section_gr_bits(inputs.get("gr")) | output
        self.worker.command(SECTION_UNIT, lambda st: st.set_section_meters(output, word))

    def push_meter(self, obj: int) -> None:
        if obj == self.focus_obj:
            self.push_section_meters()
        inputs = self.meter_inputs.get(obj, {})
        where = self.strip_for(obj)
        if where is None:
            return
        clip = bool(inputs.get("clip"))
        right = level_bits(inputs["right"], clip) if "right" in inputs else gr_bits(inputs.get("gr", GR_UNITY))
        unit, strip, words = *where, (level_bits(inputs.get("left", 0), clip), 0, right, 0)
        self.worker.command(unit, lambda st: st.set_meter(strip, words))

    def text_from_eucon(self, obj: int, param: int, text: str) -> None:
        self.encoders.on_text(obj, param, text)
        if param == PARAM_TRACK_NAME:
            self.names[obj] = text
        elif param == PARAM_FADER_TEXT:
            self.fader_texts[obj] = text
        if param in (PARAM_TRACK_NAME, PARAM_TRACK_NUMBER, PARAM_FADER_TEXT):
            self.show_label(obj)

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
        self.worker.command(unit, lambda st: st.set_text(strip, NAME_CELL, text))


async def main_async(args) -> None:
    loop = asyncio.get_running_loop()
    surface = Surface(surface_script.load(args.capture, drop_binding=args.no_binding), replay_tail=True,
                      dump_path=args.dump)
    bridge = Bridge(loop, surface)
    server = await asyncio.start_server(surface.handle, "0.0.0.0", args.port)
    bonjour = await advertise(args.port)
    bridge.worker.start()
    blinker = asyncio.create_task(bridge.blink())
    status = asyncio.create_task(bridge.show_status())
    loop.add_signal_handler(signal.SIGTERM, asyncio.current_task().cancel)
    try:
        await asyncio.Event().wait()
    finally:
        blinker.cancel()
        status.cancel()
        bonjour.terminate()
        server.close()
        bridge.worker.stopping.set()
        await loop.run_in_executor(None, bridge.worker.join, 5)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--capture", required=True, help="iPad connect capture to replay the surface handshake from")
    parser.add_argument("--port", type=int, default=EUCON_PORT)
    parser.add_argument("--no-binding", action="store_true", help="don't replay the recorded strip-binding messages")
    parser.add_argument("--dump", help="append every byte EuControl sends to this file (for analysis)")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
    try:
        asyncio.run(main_async(args))
    except (KeyboardInterrupt, asyncio.CancelledError):
        pass


if __name__ == "__main__":
    main()
