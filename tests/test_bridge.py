"""Bridge logic without hardware: a fake EuControl surface and console state applied in-line.

Each test drives the Bridge the way EuControl and the console would and checks what it sends or lights. The behaviours
pinned here were verified on the console on 2026-11-16.
"""

from __future__ import annotations

import asyncio
import logging
import unittest
from pathlib import Path

from bridge.automation import next_auto
from bridge.bridge import Bridge
from bridge.constants import (
    AUTO_LATCH, AUTO_READ, CUSTOM_FADER_LEDS, KNOB_GROUP, KNOB_KIND_POSITION, KNOB_KIND_VALUE, LABEL_SUB_NAME,
    GR_UNITS_PER_DB, GR_UNITY, PARAM_FOLDER_MEMBER, PARAM_FOLDER_OPEN, SWITCH_SENDS, AUTO_TOUCH, AUTO_TOUCH_LATCH, AUTO_TRIM_BIT, AUTO_WRITE, BANK_RIGHT, COUNTER_MODE_LED,
    DO_TO_ALL, FADER_TOUCH_B, MOD_OPTION, MOD_SHIFT, PARAM_RESET, GLOBAL_AUTO_MODES, GLOBAL_LED_MIRROR, NAME_CELL, NUDGE_LEFT, PARAM_AUTOMATION,
    PARAM_FADER, PARAM_FADER_TOUCH, PARAM_FOCUS_TRACK, PARAM_MUTE, PARAM_PAN, PARAM_PAN_RIGHT, PARAM_PAN_RIGHT_TOUCH, PARAM_PAN_TEXT,
    PARAM_INPUT_MONITOR, PARAM_PAN_TOUCH, PARAM_REC_ENABLE, PARAM_SELECT, PARAM_SOLO, PARAM_TRACK_NAME, PARAM_TRACK_NUMBER, RENUMBER_REPAINT_S, SOLO_CLEAR, STRIP_KNOB_CELL,
    STRIP_KNOB_LOWER, STRIP_KNOB_UPPER, SWITCH_AUTO_MODE, SWITCH_INPUT_MONITOR, SWITCH_REC_ENABLE, SWITCH_MUTE, SWITCH_SELECT, SWITCH_SOLO, TRANSPORT_LOOP, TRANSPORT_PLAY, TRANSPORT_REWIND, TRANSPORT_STOP,
)
from bridge.dcmd.state import UnitState
from bridge.dcmd.surface import EncoderTurn, FaderMove, Switch
from bridge.eucon.server import Surface
from bridge.hardware import Hardware
from bridge.meters import gr_bits, level_bits
from bridge.sections import knob_msg
from bridge.softkeys import SoftKeys as SoftKeyStore
from bridge.taper import dcmd_to_eucon, eucon_to_dcmd

F, M = "D-CMD-F", "D-CMD-M"
TRACKS = 29
OBJ_BASE = 100                       # object id = OBJ_BASE + track number


def obj(track: int) -> int:
    return OBJ_BASE + track


class FakeSurface:
    def __init__(self) -> None:
        self.ready = asyncio.Event()
        self.ready.set()
        self.track_objects = {t: obj(t) for t in range(1, TRACKS + 1)}
        self.sent: list[tuple] = []
        self.softkeys = SoftKeyStore()

    renumber = Surface.renumber
    keep_tracks = Surface.keep_tracks
    unnumber = Surface.unnumber
    subscribed: set[int] = set()
    on_tracks_removed = None

    async def send_control(self, o, param, value, flags=b"") -> None:
        self.sent.append(("control", o, param, value))

    async def send_transport(self, button, value=1) -> None:
        self.sent.append(("transport", button, value))

    async def send_softkey(self, bank, key, pressed) -> None:
        self.sent.append(("softkey", bank, key, pressed))

    async def send_raw(self, msg) -> None:
        self.sent.append(("raw", msg))


class FakeWorker:
    """Applies console commands immediately instead of queueing them for the BPF thread."""
    def __init__(self) -> None:
        self.units = {F: UnitState(), M: UnitState()}

    def command(self, unit, fn) -> None:
        fn(self.units[unit])


class BridgeCase(unittest.TestCase):
    def setUp(self) -> None:
        self.loop = asyncio.new_event_loop()
        self.surface = FakeSurface()
        self.bridge = Bridge(self.loop, self.surface)
        self.worker = FakeWorker()
        self.bridge.worker = self.worker
        self.primes = 0
        async def prime() -> None:
            self.primes += 1
        self.bridge.sections.prime = prime

    def tearDown(self) -> None:
        for task in asyncio.all_tasks(self.loop):
            task.cancel()
        self.loop.run_until_complete(asyncio.sleep(0))
        self.loop.close()

    def run_async(self, coro):
        return self.loop.run_until_complete(coro)

    def console(self, event) -> None:
        self.run_async(self.bridge.from_console(event))

    def press(self, unit: str, a: int, b: int) -> None:
        self.console(Switch(unit, a, b, True))
        self.console(Switch(unit, a, b, False))

    def controls_sent(self, param: int) -> list[tuple[int, int]]:
        return [(o, v) for kind, o, p, v in (s for s in self.surface.sent if s[0] == "control") if p == param]

    def led(self, unit: str, a: int, b: int) -> int | None:
        return self.worker.units[unit].leds.get((a, b))


class Faders(BridgeCase):
    def test_eucon_fader_moves_motor_unless_touched(self):
        self.bridge.from_eucon(obj(1), PARAM_FADER, 750)
        self.assertEqual(self.worker.units[F].faders[0], 772)              # EUCON unity -> D-Command unity
        self.console(Switch(F, 0, FADER_TOUCH_B, True))                             # fader touch
        self.bridge.from_eucon(obj(1), PARAM_FADER, 0)
        self.assertEqual(self.worker.units[F].faders[0], 772)

    def test_console_fader_sends_touch_and_value(self):
        self.console(Switch(F, 2, FADER_TOUCH_B, True))
        self.console(FaderMove(F, 2, 772))
        self.assertIn((obj(3), 1), self.controls_sent(PARAM_FADER_TOUCH))
        self.assertIn((obj(3), 750), self.controls_sent(PARAM_FADER))


class MuteSolo(BridgeCase):
    def test_solo_implied_mute_blinks_explicit_stays(self):
        self.bridge.mutes.mute_pressed_at[obj(1)] = self.loop.time() + 1e9     # track 1 mute was pressed: explicit
        self.bridge.from_eucon(obj(1), PARAM_MUTE, 1)
        self.bridge.from_eucon(obj(2), PARAM_SOLO, 1)
        self.bridge.from_eucon(obj(3), PARAM_MUTE, 1)                     # implied by the solo
        self.bridge.blink_on = False
        self.bridge.strips.leds_all()
        self.assertEqual(self.led(F, 2, SWITCH_MUTE), 0)                  # implied: off in this blink phase
        self.assertEqual(self.led(F, 1, SWITCH_SOLO), 1)

    def test_solo_clear_led_follows_any_solo_even_off_bank(self):
        self.bridge.from_eucon(obj(28), PARAM_SOLO, 1)                    # not on a strip
        self.assertEqual(self.led(M, *SOLO_CLEAR), 1)
        self.bridge.from_eucon(obj(28), PARAM_SOLO, 0)
        self.assertEqual(self.led(M, *SOLO_CLEAR), 0)

    def test_solo_clear_unsolos_every_soloed_track(self):
        for track in (3, 28):
            self.bridge.from_eucon(obj(track), PARAM_SOLO, 1)
        self.press(M, *SOLO_CLEAR)
        self.assertEqual(sorted(self.controls_sent(PARAM_SOLO)), [(obj(3), 1), (obj(28), 1)])


class Repaint(BridgeCase):
    def test_periodic_repaint_keeps_the_console_fader_move(self):
        self.console(Switch(F, 2, FADER_TOUCH_B, True))
        self.console(FaderMove(F, 2, 500))
        self.console(Switch(F, 2, FADER_TOUCH_B, False))
        self.bridge.strips.paint_all()                                   # no EuControl echo arrived
        self.assertEqual(self.worker.units[F].faders[2], eucon_to_dcmd(dcmd_to_eucon(500)))

    def test_bank_repaints_rec_and_input_leds(self):
        self.bridge.from_eucon(obj(1), PARAM_REC_ENABLE, 1)
        self.bridge.from_eucon(obj(1), PARAM_INPUT_MONITOR, 1)
        self.press(M, *BANK_RIGHT)                                       # track 1 scrolls off strip F 0
        self.assertEqual((self.led(F, 0, SWITCH_REC_ENABLE), self.led(F, 0, SWITCH_INPUT_MONITOR)), (0, 0))


class Renumbering(BridgeCase):
    """A track inserted in Pro Tools: EuControl re-sends the shifted tracks' numbers, then the new track's (dump 66)."""
    NEW = 999

    def insert_track(self, at: int) -> None:
        for track in range(TRACKS, at - 1, -1):
            self.announce(obj(track), track + 1)
        self.announce(self.NEW, at)
        self.run_async(asyncio.sleep(RENUMBER_REPAINT_S * 2))

    def announce(self, o: int, track: int) -> None:
        self.surface.renumber(o, track)
        self.bridge.text_from_eucon(o, PARAM_TRACK_NUMBER, str(track))

    def test_closed_folder_members_leave_their_strips(self):
        """Closing a folder holding the last two tracks: both get an empty number, nothing below renumbers (I2)."""
        self.bridge.from_eucon(obj(TRACKS), PARAM_SOLO, 1)
        self.press(M, *BANK_RIGHT)
        for track in (TRACKS - 1, TRACKS):
            self.surface.unnumber(obj(track))
            self.bridge.text_from_eucon(obj(track), PARAM_TRACK_NUMBER, "")
        self.run_async(asyncio.sleep(RENUMBER_REPAINT_S * 2))
        self.assertNotIn(obj(TRACKS), self.surface.track_objects.values())
        self.assertEqual(self.bridge.bank_offset, TRACKS - 2 - 24)                 # re-clamped
        self.press(M, *SOLO_CLEAR)                                                  # a hidden solo still clears
        self.assertEqual(self.controls_sent(PARAM_SOLO), [(obj(TRACKS), 1)])

    def test_map_has_one_number_per_object(self):
        self.insert_track(6)
        self.assertEqual(self.surface.track_objects[6], self.NEW)
        self.assertEqual(self.surface.track_objects[7], obj(6))
        self.assertEqual(len(self.surface.track_objects), TRACKS + 1)

    def test_solo_clear_unsolos_the_moved_tracks(self):
        self.bridge.from_eucon(obj(10), PARAM_SOLO, 1)
        self.insert_track(6)
        self.press(M, *SOLO_CLEAR)
        self.assertEqual(self.controls_sent(PARAM_SOLO), [(obj(10), 1)])

    def test_mute_led_and_name_follow_the_track(self):
        self.bridge.from_eucon(obj(10), PARAM_MUTE, 1)                    # track 10 = strip F 9
        self.bridge.text_from_eucon(obj(10), PARAM_TRACK_NAME, "Snare")
        self.insert_track(6)
        self.assertEqual((self.led(F, 9, SWITCH_MUTE), self.led(F, 10, SWITCH_MUTE)), (0, 1))
        self.assertEqual(self.worker.units[F].texts[(10, NAME_CELL)], "Snare")


class GestureSwitches(BridgeCase):
    PLAY = (0x18, 0x06)

    def setUp(self) -> None:
        super().setUp()
        self.bridge.gesture_map = {self.PLAY: {"double": "transport.stop", "hold": "transport.loop"}}
        self.bridge.gestures.double_s, self.bridge.gestures.hold_s = 0.02, 0.05

    def wait(self, seconds: float) -> None:
        self.run_async(asyncio.sleep(seconds))

    def transports(self) -> list[int]:
        return [s[1] for s in self.surface.sent if s[0] == "transport"]

    def test_single_press_fires_after_the_double_window(self):
        self.press(M, *self.PLAY)
        self.assertEqual(self.transports(), [])
        self.wait(0.04)
        self.assertEqual(self.transports(), [TRANSPORT_PLAY])

    def test_double_press(self):
        self.press(M, *self.PLAY)
        self.press(M, *self.PLAY)
        self.wait(0.04)
        self.assertEqual(self.transports(), [TRANSPORT_STOP])

    def test_instant_single_and_double(self):
        self.bridge.gesture_map[self.PLAY]["instant"] = True
        self.press(M, *self.PLAY)
        self.assertEqual(self.transports(), [TRANSPORT_PLAY])              # no wait for the double window
        self.press(M, *self.PLAY)
        self.wait(0.04)
        self.assertEqual(self.transports(), [TRANSPORT_PLAY, TRANSPORT_STOP])

    def test_hold_fires_once_and_release_adds_nothing(self):
        self.console(Switch(M, *self.PLAY, True))
        self.wait(0.07)
        self.console(Switch(M, *self.PLAY, False))
        self.wait(0.04)
        self.assertEqual(self.transports(), [TRANSPORT_LOOP])


class StripTemplate(BridgeCase):
    def test_remapped_strip_switch_and_its_light(self):
        self.bridge.strip_map = {SWITCH_SELECT: "track.mute"}
        self.press(F, 0, SWITCH_SELECT)
        self.assertEqual(self.controls_sent(PARAM_MUTE), [(obj(1), 1)])
        self.bridge.from_eucon(obj(1), PARAM_MUTE, 1)
        self.assertEqual(self.led(F, 0, SWITCH_SELECT), 1)

    def test_double_press_on_every_strip(self):
        self.bridge.strip_gesture_map = {SWITCH_SELECT: {"double": "track.solo"}}
        self.bridge.strip_gestures.double_s = 0.02
        self.press(F, 4, SWITCH_SELECT)
        self.press(F, 4, SWITCH_SELECT)
        self.run_async(asyncio.sleep(0.04))
        self.assertEqual((self.controls_sent(PARAM_SOLO), self.controls_sent(PARAM_SELECT)), ([(obj(5), 1)], []))


class SendsOnFaders(BridgeCase):
    def setUp(self) -> None:
        super().setUp()
        self.bridge.strip_gestures.double_s = 0.02

    def double_press_sends(self, unit: str, strip: int) -> None:
        self.press(unit, strip, SWITCH_SENDS)
        self.press(unit, strip, SWITCH_SENDS)
        self.run_async(asyncio.sleep(0.25))                                   # gesture window + page label wait

    def test_track_sends_on_the_last_eight_faders_and_back(self):
        self.double_press_sends(F, 3)                                         # track 4
        self.assertEqual(self.bridge.sends.obj, obj(4))
        self.assertIn((obj(4), 0), self.controls_sent(PARAM_SELECT))          # focus it: the Sends page follows focus
        self.assertTrue(all(self.led(M, *a) for a in CUSTOM_FADER_LEDS))
        self.bridge.sections.on_label(LABEL_SUB_NAME, KNOB_GROUP, 0, "a PRINT")
        self.bridge.sections.on_knob(KNOB_KIND_POSITION, KNOB_GROUP, 0, 751)
        self.assertEqual((self.worker.units[M].texts[(0, NAME_CELL)], self.worker.units[M].faders[0]), ("aPRINT", 772))          # 6-char display
        self.console(Switch(M, 0, FADER_TOUCH_B, True))
        self.console(FaderMove(M, 0, 0))
        sent = [s[1] for s in self.surface.sent if s[0] == "raw"]
        self.assertIn(knob_msg(KNOB_KIND_VALUE, KNOB_GROUP, 0, 0), sent)
        self.assertEqual(self.controls_sent(PARAM_FADER), [])                 # the track's fader is untouched
        self.console(Switch(M, 0, FADER_TOUCH_B, False))
        self.double_press_sends(M, 0)                                         # from any strip: back to tracks
        self.assertIsNone(self.bridge.sends.obj)
        self.assertFalse(any(self.led(M, *a) for a in CUSTOM_FADER_LEDS))
        self.assertEqual(self.bridge.object_for(M, 0), obj(17))


class FolderSpill(BridgeCase):
    def setUp(self) -> None:
        super().setUp()
        self.bridge.from_eucon(obj(10), PARAM_FOLDER_OPEN, 1)
        for member in (11, 12):
            self.bridge.from_eucon(obj(member), PARAM_FOLDER_MEMBER, 2)

    def test_spill_folder_and_members_at_the_right_end_and_back(self):
        self.run_async(self.bridge.strip_action("track.folder_spill", F, 9))     # track 10's strip
        self.assertEqual([self.bridge.object_for(M, s) for s in (4, 5, 6, 7)], [None, obj(10), obj(11), obj(12)])
        self.assertIsNone(self.bridge.object_for(F, 0))
        self.run_async(self.bridge.strip_action("track.folder_spill", M, 0))     # any strip, even a blank one
        self.assertEqual(self.bridge.object_for(F, 9), obj(10))

    def test_closed_folder_is_opened_first(self):
        self.bridge.from_eucon(obj(10), PARAM_FOLDER_OPEN, 0)
        self.run_async(self.bridge.strip_action("track.folder_spill", F, 9))
        self.assertEqual(self.controls_sent(PARAM_FOLDER_OPEN), [(obj(10), 1)])


class MeterPrefs(BridgeCase):
    def test_stereo_lr_with_gr_overlaid_on_both_columns(self):
        self.bridge.prefs = {**self.bridge.prefs, "meter_stereo": "lr_gr"}
        for kind, value in (("left", 0x60), ("right", 0x50), ("gr", GR_UNITY - 6 * GR_UNITS_PER_DB)):
            self.bridge.meter_from_eucon(kind, obj(1), value)
        left, _, right, _ = self.worker.units[F].meters[0]
        gr = gr_bits(GR_UNITY - 6 * GR_UNITS_PER_DB)
        self.assertEqual((left & gr, right & gr), (gr, gr))
        self.assertEqual((left & ~gr, right & ~gr), (level_bits(0x60), level_bits(0x50)))


class SoftKeysByLabel(BridgeCase):
    SAVE_SWITCH = (0x1E, 0x05)

    def setUp(self) -> None:
        super().setUp()
        self.bridge.mapping = {self.SAVE_SWITCH: "softkey:Save"}
        self.surface.softkeys.labels[(0x03, 0x0B)] = "Save"

    def test_press_follows_the_label_wherever_it_is(self):
        self.press(M, *self.SAVE_SWITCH)
        self.surface.softkeys.labels = {(0x02, 0x05): "SAVE"}                 # moved; case and spacing ignored
        self.press(M, *self.SAVE_SWITCH)
        self.assertEqual([s for s in self.surface.sent if s[0] == "softkey"],
                         [("softkey", 3, 0x0B, True), ("softkey", 3, 0x0B, False),
                          ("softkey", 2, 0x05, True), ("softkey", 2, 0x05, False)])

    def test_led_mirrors_the_keys_light(self):
        self.surface.softkeys.unlit[(0x03, 0x0B)] = False                     # 07 = 0: lit (session unsaved)
        self.bridge.softkey_leds()
        self.assertEqual(self.led(M, *self.SAVE_SWITCH), 1)
        self.surface.softkeys.unlit[(0x03, 0x0B)] = True
        self.bridge.softkey_leds()
        self.assertEqual(self.led(M, *self.SAVE_SWITCH), 0)


class Units(BridgeCase):
    def use(self, *units: str) -> None:
        self.bridge = Bridge(self.loop, self.surface, hardware=Hardware(units))
        self.bridge.worker = self.worker

    def test_main_unit_alone_shows_tracks_1_to_8(self):
        self.use(M)
        self.assertEqual((self.bridge.object_for(M, 0), self.bridge.strip_of(9)), (obj(1), None))
        self.press(M, *BANK_RIGHT)
        self.assertEqual(self.bridge.object_for(M, 0), obj(9))

    def test_fader_module_alone_ignores_main_unit_controls(self):
        self.use(F)
        self.bridge.from_eucon(obj(3), PARAM_SOLO, 1)
        self.assertIsNone(self.led(M, *SOLO_CLEAR))
        self.assertEqual(self.bridge.strip_of(16), (F, 15))

    def test_unknown_unit_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "unknown console units"):
            Hardware(("D-CTRL-X",))


class TrackRemoval(BridgeCase):
    """Pro Tools deletes (or makes inactive) the last track: no renumbering, only a shorter track list (probe1)."""
    def remove_last(self) -> None:
        self.surface.on_tracks_removed = self.bridge.tracks_removed
        self.surface.keep_tracks({obj(t) for t in range(1, TRACKS)})

    def test_deleted_soloed_track_clears_solo_clear(self):
        self.bridge.from_eucon(obj(TRACKS), PARAM_SOLO, 1)
        self.remove_last()
        self.assertEqual(self.led(M, *SOLO_CLEAR), 0)
        self.assertNotIn(TRACKS, self.surface.track_objects)

    def test_strip_of_deleted_track_goes_blank(self):
        self.press(M, *BANK_RIGHT)                                       # last track on the last strip
        self.bridge.text_from_eucon(obj(TRACKS), PARAM_TRACK_NAME, "Gone")
        self.remove_last()
        self.assertEqual(self.bridge.bank_offset, TRACKS - 1 - 24)       # re-clamped to the smaller session
        self.assertNotIn("Gone", self.worker.units[M].texts.values())


class Banking(BridgeCase):
    def test_bank_right_clamps_to_last_full_bank(self):
        self.press(M, *BANK_RIGHT)
        self.assertEqual(self.bridge.bank_offset, TRACKS - 24)
        self.assertEqual(self.bridge.object_for(F, 0), obj(TRACKS - 24 + 1))

    def test_nudge_left_stops_at_zero_and_names_repaint(self):
        self.bridge.names[obj(6)] = "Kick"
        self.press(M, *BANK_RIGHT)
        self.assertEqual(self.worker.units[F].texts[(0, NAME_CELL)], "Kick")
        self.press(M, *NUDGE_LEFT)
        self.assertEqual(self.bridge.bank_offset, TRACKS - 24 - 1)


class RightJustified(BridgeCase):
    def test_small_session_ends_on_the_last_strip(self):
        self.surface.track_objects = {t: obj(t) for t in range(1, 11)}       # 10 tracks on 24 strips
        self.bridge.prefs = {"bank_align": "right"}
        self.bridge.justify()
        self.assertEqual(self.bridge.bank_offset, -14)
        self.assertIsNone(self.bridge.object_for(F, 0))                      # strips 1-14 empty
        self.assertEqual(self.bridge.object_for(M, 7), obj(10))              # strip 24 = last track
        self.press(M, *BANK_RIGHT)
        self.assertEqual(self.bridge.bank_offset, -14)                       # nowhere further to go

    def test_left_is_unchanged(self):
        self.surface.track_objects = {t: obj(t) for t in range(1, 11)}
        self.bridge.justify()
        self.assertEqual((self.bridge.bank_offset, self.bridge.object_for(F, 0)), (0, obj(1)))


class Automation(BridgeCase):
    def test_strip_leds_per_mode(self):
        cases = {AUTO_READ: {0x4B}, AUTO_TOUCH_LATCH: {0x48, 0x49}, AUTO_READ | AUTO_TRIM_BIT: {0x4A, 0x4B},
                 AUTO_WRITE: {0x47}}
        for mode, lit in cases.items():
            self.bridge.from_eucon(obj(1), PARAM_AUTOMATION, mode)
            on = {b for (a, b), v in self.worker.units[F].leds.items() if a == 0 and 0x47 <= b <= 0x4B and v}
            self.assertEqual(on, lit, hex(mode))

    def test_write_flashes(self):
        self.bridge.from_eucon(obj(1), PARAM_AUTOMATION, AUTO_WRITE)
        self.bridge.blink_on = False
        self.bridge.strips.leds_all()
        self.assertEqual(self.led(F, 0, 0x47), 0)

    def test_global_panel_shows_focused_track_mirrored(self):
        self.bridge.focus_changed(obj(1), True)
        self.bridge.from_eucon(obj(1), PARAM_AUTOMATION, AUTO_TOUCH_LATCH)
        touch = next(a for a, m in GLOBAL_AUTO_MODES.items() if m == AUTO_TOUCH)
        latch = next(a for a, m in GLOBAL_AUTO_MODES.items() if m == AUTO_LATCH)
        for a, b in (touch, latch):
            self.assertEqual((self.led(M, a, b), self.led(M, GLOBAL_LED_MIRROR, b)), (1, 1))

    def test_strip_auto_switch_cycles(self):
        self.assertEqual([next_auto(m) for m in (AUTO_READ, AUTO_WRITE | AUTO_TRIM_BIT)], [AUTO_TOUCH, AUTO_TRIM_BIT])
        self.bridge.from_eucon(obj(1), PARAM_AUTOMATION, AUTO_READ)
        self.press(F, 0, SWITCH_AUTO_MODE)
        self.assertEqual(self.controls_sent(PARAM_AUTOMATION), [(obj(1), AUTO_TOUCH)])

    def test_global_mode_hits_selected_or_all_while_do_to_all_held(self):
        latch = next(a for a, m in GLOBAL_AUTO_MODES.items() if m == AUTO_LATCH)
        self.bridge.from_eucon(obj(4), PARAM_SELECT, 1)
        self.press(M, *latch)
        self.assertEqual(self.controls_sent(PARAM_AUTOMATION), [(obj(4), AUTO_LATCH)])
        self.surface.sent.clear()
        self.console(Switch(M, *DO_TO_ALL, True))
        self.press(M, *latch)
        self.assertEqual(len(self.controls_sent(PARAM_AUTOMATION)), TRACKS)


class ModifiersAndGanging(BridgeCase):
    def hold(self, address) -> None:
        self.console(Switch(M, *address, True))

    def test_do_to_all_mute_sets_every_track_to_the_new_state(self):
        self.bridge.from_eucon(obj(5), PARAM_MUTE, 1)                     # already muted: must not be toggled off
        self.hold(DO_TO_ALL)
        self.press(F, 0, SWITCH_MUTE)
        tapped = {o for o, _ in self.controls_sent(PARAM_MUTE)}
        self.assertEqual(tapped, {obj(t) for t in range(1, TRACKS + 1)} - {obj(5)})

    def test_option_shift_solo_hits_selected_only(self):
        for t in (2, 3):
            self.bridge.from_eucon(obj(t), PARAM_SELECT, 1)
        self.hold(MOD_OPTION)
        self.hold(MOD_SHIFT)
        self.press(F, 1, SWITCH_SOLO)                                     # strip 2 is selected too
        self.assertEqual(sorted(o for o, _ in self.controls_sent(PARAM_SOLO)), [obj(2), obj(3)])

    def test_option_touch_resets_fader(self):
        self.hold(MOD_OPTION)
        self.console(Switch(F, 0, FADER_TOUCH_B, True))
        self.assertEqual(self.controls_sent(PARAM_RESET), [(obj(1), 0)])

    def test_shift_auto_steps_backward(self):
        self.bridge.from_eucon(obj(1), PARAM_AUTOMATION, AUTO_READ)
        self.hold(MOD_SHIFT)
        self.press(F, 0, SWITCH_AUTO_MODE)
        self.assertEqual(self.controls_sent(PARAM_AUTOMATION), [(obj(1), 0)])   # Read -> Off


class SectionsAndFocus(BridgeCase):
    def test_focus_change_refills_sections_once_per_change(self):
        for o, v in ((obj(1), 1), (obj(2), 1), (obj(1), 1), (obj(1), 1)):
            self.bridge.focus_changed(o, bool(v))
        self.run_async(asyncio.sleep(0))
        self.assertEqual(self.primes, 3)                                  # 1, 2, back to 1; the repeat is ignored

    def test_section_meters_follow_focused_track(self):
        self.bridge.focus_changed(obj(3), True)
        self.bridge.meter_from_eucon("left", obj(3), 171)                 # -20 dB
        self.bridge.meter_from_eucon("gr", obj(3), 255 - round(18 * 5.15))
        m = self.worker.units[M]
        self.assertEqual(m.section_meters, {0x0A: 0x03, 0x0B: 0xFE000003})


class Encoders(BridgeCase):
    def test_mono_pan_on_lower_knob(self):
        self.bridge.from_eucon(obj(1), PARAM_PAN, 500)
        self.bridge.text_from_eucon(obj(1), PARAM_PAN_TEXT, "0")
        f = self.worker.units[F]
        self.assertEqual((f.rings[(0, STRIP_KNOB_LOWER)], f.texts[(0, STRIP_KNOB_CELL[STRIP_KNOB_LOWER])]), (24, "<C>"))
        self.assertIsNone(f.rings.get((0, STRIP_KNOB_UPPER)))
        self.console(Switch(F, 0, STRIP_KNOB_LOWER, True))
        self.console(EncoderTurn(F, 0, STRIP_KNOB_LOWER, 2))
        self.assertEqual(self.controls_sent(PARAM_PAN_TOUCH), [(obj(1), 1)])
        self.assertEqual(self.controls_sent(PARAM_PAN), [(obj(1), 524)])

    def test_stereo_left_upper_right_lower(self):
        self.bridge.from_eucon(obj(2), PARAM_PAN, 0)
        self.bridge.from_eucon(obj(2), PARAM_PAN_RIGHT, 999)
        f = self.worker.units[F]
        self.assertEqual((f.rings[(1, STRIP_KNOB_UPPER)], f.rings[(1, STRIP_KNOB_LOWER)]), (31, 17))
        self.console(Switch(F, 1, STRIP_KNOB_LOWER, True))
        self.console(EncoderTurn(F, 1, STRIP_KNOB_LOWER, -3))              # right pan: touch 49 + value 47 (I2)
        self.assertEqual((self.controls_sent(PARAM_PAN_RIGHT_TOUCH), self.controls_sent(PARAM_PAN_RIGHT)),
                         ([(obj(2), 1)], [(obj(2), 999 - 6 * 3 * 3)]))   # ENCODER_STEP, accelerated
        self.assertEqual(self.controls_sent(PARAM_PAN), [])


class RemappedSwitch(BridgeCase):
    def test_soft_key_mapped_to_play(self):
        self.bridge.mapping = {**self.bridge.mapping, (0x1F, 0x00): "transport.play"}
        self.press(M, 0x1F, 0x00)
        self.assertEqual([s[1:] for s in self.surface.sent if s[0] == "transport"], [(TRANSPORT_PLAY, 1)])


class SoftKeys(BridgeCase):
    def test_console_soft_key_presses_and_releases_eucontrol_key(self):
        self.press(M, 0x1F, 0x01)
        self.assertEqual([x[1:] for x in self.surface.sent if x[0] == "softkey"], [(2, 1, True), (2, 1, False)])


class FocusedApp(BridgeCase):
    def test_app_name_on_soft_key_display_top_row(self):
        self.bridge.show_front_app("Pro Tools 26Mac")
        texts = self.worker.units[M].texts
        self.assertEqual([texts[(0x1F, 0x1E + c)] for c in range(4)], ["Pro", "Tools", "26Mac", ""])
        self.bridge.show_front_app("Connected")
        self.assertEqual(texts[(0x1F, 0x1E)], "")


class TransportAndCounter(BridgeCase):
    def test_play_and_rewind_hold(self):
        self.press(M, 0x18, 0x06)
        self.console(Switch(M, 0x18, 0x03, True))
        self.console(Switch(M, 0x18, 0x03, False))
        transports = [s[1:] for s in self.surface.sent if s[0] == "transport"]
        self.assertEqual(transports, [(TRANSPORT_PLAY, 1), (TRANSPORT_REWIND, 1), (TRANSPORT_REWIND, 0)])

    def test_transport_state_lights_switch(self):
        self.bridge.transport_from_eucon(TRANSPORT_PLAY, 1)
        self.assertEqual(self.led(M, 0x18, 0x06), 1)

    def test_counter_and_mode_led(self):
        self.bridge.counter_from_eucon(0x00, "113| 1| 345")
        self.assertEqual(self.worker.units[M].counter, "113| 1| 345")
        self.assertEqual(self.led(M, *COUNTER_MODE_LED[0x00]), 1)


class Names(BridgeCase):
    def test_name_then_db_while_touched(self):
        self.bridge.text_from_eucon(obj(1), PARAM_TRACK_NAME, "Kick In")
        self.assertEqual(self.worker.units[F].texts[(0, NAME_CELL)], "KickIn")
        self.bridge.text_from_eucon(obj(1), 11, "-12.8 dB")
        self.console(Switch(F, 0, FADER_TOUCH_B, True))
        self.assertEqual(self.worker.units[F].texts[(0, NAME_CELL)], "-12.8")

    def test_reconnect_forgets_objects(self):
        self.bridge.names[obj(1)] = "Kick"
        self.bridge.forget_objects()
        self.assertEqual(self.bridge.names, {})


SYNC_DUMP = Path(__file__).resolve().parent.parent / "captures/run/dump66.bin"
SYNC_DUMP_BYTES = 27_000_000          # through the track move at byte 26.9 M (2026-11-17 session)


class ReplaySync(unittest.TestCase):
    @unittest.skipUnless(SYNC_DUMP.exists(), "private session dump not present")
    def test_recorded_session_never_leaves_the_console_stale(self):
        from tools.sync_check import replay
        logging.disable(logging.INFO)
        try:
            self.assertEqual(asyncio.run(replay(SYNC_DUMP.read_bytes()[:SYNC_DUMP_BYTES], 2000)), 0)
        finally:
            logging.disable(logging.NOTSET)


if __name__ == "__main__":
    unittest.main()
