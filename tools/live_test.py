"""Live test without the console: the real Bridge + EUCON server against the running EuControl/Pro Tools, with console
input simulated and the console's state held in memory. Checks that Pro Tools reacts (via EuControl's echo) and puts
back everything it changes. Use a throwaway session; Pro Tools must be frontmost. Stop the real bridge first.

usage: .venv/bin/python -m tools.live_test [--drop GROUPS] [--scenarios a,b] [--dump FILE]
"""

from __future__ import annotations

import argparse
import asyncio
import json
import logging
import time
from collections.abc import Awaitable, Callable

from bridge.bridge import Bridge
from bridge.constants import (
    BRIDGE_LMAC, CONTROL_FLAGS_TAP, DO_TO_ALL, IPAD_LMAC, EUCON_PORT, FADER_TOUCH_B, MOD_OPTION, MOD_SHIFT, PARAM_AUTOMATION, PARAM_FADER,
    PARAM_MUTE, PARAM_SELECT, PARAM_SOLO, SOLO_CLEAR, SWITCH_AUTO_MODE, SWITCH_MUTE, SWITCH_SELECT, SWITCH_SOLO,
    TRANSPORT_LOOP,
)
from bridge.dcmd.state import UnitState
from bridge.dcmd.surface import FaderMove, Switch
from bridge.eucon import handshake
from bridge.eucon import script as surface_script
from bridge.eucon.server import Surface, advertise
from bridge.hardware import Hardware

MAIN_UNIT = Hardware().main
log = logging.getLogger("live_test")
CAPTURE = "captures/ipadctl__app_connect__pt_front_29trk_fader_view__fader1_move.pcap"
F = "D-CMD-F"
TRACK_DATA_TIMEOUT_S = 30.0
ECHO_TIMEOUT_S = 3.0
SETTLE_S = 0.4
PLAY_S = 1.0
UNMUTABLE_PREFIXES = ("Master",)        # Pro Tools has no mute on Master faders
FADER_TEST_POSITION = 400                     # D-Command units, well below unity


class MemoryWorker:
    """Console state in memory (no BPF): the bridge's commands land here."""
    def __init__(self) -> None:
        self.units = {F: UnitState(), MAIN_UNIT: UnitState()}

    def command(self, unit, fn) -> None:
        fn(self.units[unit])


class Live:
    def __init__(self, bridge: Bridge, worker: MemoryWorker):
        self.bridge, self.worker = bridge, worker
        self.results: list[dict] = []

    # ---------- helpers ----------
    def obj(self, strip: int) -> int:
        return self.bridge.object_for(F, strip)

    def state(self, strip: int, param: int) -> int | None:
        return self.bridge.controls.get(self.obj(strip), {}).get(param)

    async def until(self, predicate: Callable[[], bool], timeout: float = ECHO_TIMEOUT_S) -> bool:
        end = time.monotonic() + timeout
        while time.monotonic() < end:
            if predicate():
                return True
            await asyncio.sleep(0.05)
        return predicate()

    async def console(self, event) -> None:
        await self.bridge.from_console(event)

    async def press(self, unit: str, a: int, b: int) -> None:
        await self.console(Switch(unit, a, b, True))
        await self.console(Switch(unit, a, b, False))

    async def hold(self, unit: str, address: tuple[int, int], pressed: bool) -> None:
        await self.console(Switch(unit, *address, pressed))

    def led(self, unit: str, a: int, b: int) -> int | None:
        return self.worker.units[unit].leds.get((a, b))

    def record(self, name: str, ok: bool, detail: str = "") -> None:
        self.results.append({"scenario": name, "ok": ok, "detail": detail})
        log.info("%-28s %s %s", name, "PASS" if ok else "FAIL", detail)

    # ---------- scenarios (each restores what it changes) ----------
    async def mute(self) -> None:
        before = bool(self.state(0, PARAM_MUTE))
        await self.press(F, 0, SWITCH_MUTE)
        ok = await self.until(lambda: bool(self.state(0, PARAM_MUTE)) != before)
        await self.press(F, 0, SWITCH_MUTE)
        back = await self.until(lambda: bool(self.state(0, PARAM_MUTE)) == before)
        self.record("mute toggle", ok and back, f"start {int(before)}")

    async def solo_clear(self) -> None:
        await self.press(F, 1, SWITCH_SOLO)
        soloed = await self.until(lambda: bool(self.bridge.mutes.soloed))
        lit = self.led(MAIN_UNIT, *SOLO_CLEAR) == 1
        await self.press(MAIN_UNIT, *SOLO_CLEAR)
        cleared = await self.until(lambda: not self.bridge.mutes.soloed)
        self.record("solo + Solo Clear", soloed and lit and cleared, f"led {lit}")

    async def do_to_all_mute(self) -> None:
        tracks = list(self.bridge.surface.track_objects.values())
        before = {o: bool(self.bridge.controls.get(o, {}).get(PARAM_MUTE)) for o in tracks}
        await self.hold(MAIN_UNIT, DO_TO_ALL, True)
        await self.press(F, 0, SWITCH_MUTE)
        await self.hold(MAIN_UNIT, DO_TO_ALL, False)
        target = not before[self.obj(0)]
        await self.until(lambda: all(bool(self.bridge.controls.get(o, {}).get(PARAM_MUTE)) == target for o in tracks))
        stuck = [self.bridge.names.get(o, o) for o in tracks
                 if bool(self.bridge.controls.get(o, {}).get(PARAM_MUTE)) != target]
        all_set = all(str(name).startswith(UNMUTABLE_PREFIXES) for name in stuck)     # PT cannot mute a Master
        for o in tracks:                                   # restore each track's own state
            if bool(self.bridge.controls.get(o, {}).get(PARAM_MUTE)) != before[o]:
                await self.bridge.surface.send_control(o, PARAM_MUTE, 1, CONTROL_FLAGS_TAP[PARAM_MUTE])
        back = await self.until(lambda: all(bool(self.bridge.controls.get(o, {}).get(PARAM_MUTE)) == before[o]
                                            for o in tracks))
        self.record("Do to All + mute", all_set and back, f"{len(tracks)} tracks -> {int(target)}; not following: {stuck}")

    async def option_shift_solo_selected(self) -> None:
        sel_before = {s: bool(self.state(s, PARAM_SELECT)) for s in (2, 3)}
        await self.press(F, 2, SWITCH_SELECT)                                # select track on strip 3 (exclusive)
        await self.until(lambda: self.state(2, PARAM_SELECT) == 1)
        await self.hold(MAIN_UNIT, MOD_OPTION, True)
        await self.hold(MAIN_UNIT, MOD_SHIFT, True)
        await self.press(F, 2, SWITCH_SOLO)
        await self.hold(MAIN_UNIT, MOD_SHIFT, False)
        await self.hold(MAIN_UNIT, MOD_OPTION, False)
        selected = [o for o in self.bridge.surface.track_objects.values()
                    if self.bridge.controls.get(o, {}).get(PARAM_SELECT)]
        ok = await self.until(lambda: all(self.bridge.controls.get(o, {}).get(PARAM_SOLO) for o in selected))
        await self.press(MAIN_UNIT, *SOLO_CLEAR)
        await self.until(lambda: not self.bridge.mutes.soloed)
        self.record("Option+Shift solo selected", ok, f"{len(selected)} selected; was {sel_before}")

    async def transport(self) -> None:
        await self.press(MAIN_UNIT, 0x18, 0x06)
        playing = await self.until(lambda: self.led(MAIN_UNIT, 0x18, 0x06) == 1)
        await asyncio.sleep(PLAY_S)
        await self.press(MAIN_UNIT, 0x18, 0x05)
        stopped = await self.until(lambda: self.led(MAIN_UNIT, 0x18, 0x05) == 1 and self.led(MAIN_UNIT, 0x18, 0x06) == 0)
        self.record("play / stop", playing and stopped)

    async def loop(self) -> None:
        events: list[tuple[int, int]] = []
        original = self.bridge.surface.on_transport
        self.bridge.surface.on_transport = lambda b, s: (events.append((b, s)), original(b, s))
        await self.press(MAIN_UNIT, 0x18, 0x1D)
        changed = await self.until(lambda: any(b == TRANSPORT_LOOP for b, _ in events))
        first = [s for b, s in events if b == TRANSPORT_LOOP]
        await self.press(MAIN_UNIT, 0x18, 0x1D)                           # toggle back
        await self.until(lambda: len([1 for b, _ in events if b == TRANSPORT_LOOP]) > len(first))
        self.bridge.surface.on_transport = original
        self.record("loop toggle (06)", changed, f"loop states {[s for b, s in events if b == TRANSPORT_LOOP]}; "
                                                  f"all transport events {sorted(set(events))[:8]}")

    async def automation(self) -> None:
        before = self.state(0, PARAM_AUTOMATION)
        seen = []
        for _ in range(5):                                                # full cycle comes back to the start
            await self.press(F, 0, SWITCH_AUTO_MODE)
            await asyncio.sleep(SETTLE_S)
            seen.append(self.state(0, PARAM_AUTOMATION))
        back_fwd = self.state(0, PARAM_AUTOMATION) == before
        await self.hold(MAIN_UNIT, MOD_SHIFT, True)
        await self.press(F, 0, SWITCH_AUTO_MODE)
        await self.hold(MAIN_UNIT, MOD_SHIFT, False)
        await asyncio.sleep(SETTLE_S)
        backward = self.state(0, PARAM_AUTOMATION)
        await self.press(F, 0, SWITCH_AUTO_MODE)                          # forward one = back to start
        restored = await self.until(lambda: self.state(0, PARAM_AUTOMATION) == before)
        self.record("auto cycle / Shift back", back_fwd and restored and backward != before,
                    f"start {before} cycle {seen} shift-back {backward}")

    async def option_fader_reset(self) -> None:
        before = self.state(0, PARAM_FADER)
        await self.console(Switch(F, 0, FADER_TOUCH_B, True))
        await self.console(FaderMove(F, 0, FADER_TEST_POSITION))
        await self.console(Switch(F, 0, FADER_TOUCH_B, False))
        moved = await self.until(lambda: self.state(0, PARAM_FADER) not in (None, 750))
        await self.hold(MAIN_UNIT, MOD_OPTION, True)
        await self.console(Switch(F, 0, FADER_TOUCH_B, True))
        await self.console(Switch(F, 0, FADER_TOUCH_B, False))
        await self.hold(MAIN_UNIT, MOD_OPTION, False)
        unity = await self.until(lambda: self.state(0, PARAM_FADER) == 750)
        if before is not None and before != 750:                          # put the original level back
            await self.bridge.surface.send_control(self.obj(0), 12, 1)
            await self.bridge.surface.send_control(self.obj(0), PARAM_FADER, before)
            await self.bridge.surface.send_control(self.obj(0), 12, 0)
        self.record("Option + touch = 0 dB", moved and unity, f"was {before}")


    async def softkeys(self) -> None:
        """Loop Play soft key twice (bank 02 key 0e, net no change) and Memory Location 1 (moves the playhead only)."""
        events: list[tuple[int, int]] = []
        counters: list[str] = []
        original_t, original_c = self.bridge.surface.on_transport, self.bridge.surface.on_counter
        self.bridge.surface.on_transport = lambda b, st: (events.append((b, st)), original_t(b, st))
        self.bridge.surface.on_counter = lambda w, t: (counters.append(t), original_c(w, t))
        loop_play = next(a for a, act in self.bridge.mapping.items() if act == "softkey.02.0e")
        await self.press(MAIN_UNIT, *loop_play)
        toggled = await self.until(lambda: any(b == TRANSPORT_LOOP for b, _ in events))
        await self.press(MAIN_UNIT, *loop_play)
        await self.until(lambda: len([1 for b, _ in events if b == TRANSPORT_LOOP]) >= 2)
        memloc1 = next(a for a, act in self.bridge.mapping.items() if act == "softkey.03.00")
        counters.clear()
        await self.press(MAIN_UNIT, *memloc1)
        moved = await self.until(lambda: bool(counters))
        self.bridge.surface.on_transport, self.bridge.surface.on_counter = original_t, original_c
        self.record("soft keys (Loop Play, MemLoc 1)", toggled and moved,
                    f"loop states {[st for b, st in events if b == TRANSPORT_LOOP]}; counter {counters[-1:] }")

    async def rewind_ff(self) -> None:
        for name, address, button in (("rewind", (0x18, 0x03), 0x04), ("ff", (0x18, 0x04), 0x03)):
            await self.hold(MAIN_UNIT, address, True)
            lit = await self.until(lambda: self.led(MAIN_UNIT, *address) == 1)
            await asyncio.sleep(SETTLE_S)
            await self.hold(MAIN_UNIT, address, False)
            off = await self.until(lambda: self.led(MAIN_UNIT, *address) == 0)
            self.record(f"{name} hold", lit and off)


SCENARIOS = ("mute", "solo_clear", "do_to_all_mute", "option_shift_solo_selected", "transport", "loop", "automation",
             "option_fader_reset", "softkeys", "rewind_ff")


async def run(args) -> dict:
    loop = asyncio.get_running_loop()
    drop = frozenset(g for g in (args.drop or "").split(",") if g)
    surface_id = IPAD_LMAC if args.as_ipad else BRIDGE_LMAC
    script = handshake.synthesized() if args.synthesized else surface_script.load(CAPTURE, drop_groups=drop)
    surface = Surface(script, replay_tail=True, dump_path=args.dump,
                      lmac=surface_id)
    bridge = Bridge(loop, surface)
    worker = MemoryWorker()
    bridge.worker = worker
    server = await asyncio.start_server(surface.handle, "0.0.0.0", EUCON_PORT)
    bonjour = await advertise(EUCON_PORT, surface_id)
    tasks = [asyncio.create_task(bridge.show_status()), asyncio.create_task(bridge.tick())]
    live = Live(bridge, worker)
    report: dict = {"drop": sorted(drop)}
    try:
        connected = await live.until(lambda: surface.ready.is_set(), TRACK_DATA_TIMEOUT_S)
        tracks = await live.until(lambda: bool(bridge.names), TRACK_DATA_TIMEOUT_S)
        # level meters (9a 01 'left' samples), not just the 0x95 clip flags
        meters = await live.until(lambda: any('left' in v for v in bridge.meter_inputs.values()), 5.0)
        await asyncio.sleep(1.0)                                          # let the section prime run
        report.update(connected=connected, track_data=tracks, tracks=len(bridge.names), meters=meters,
                      eq_labels=[bridge.sections.labels.get(i) for i in range(8)],
                      plugin_names=dict(bridge.sections.plugin_names))
        log.info("connected %s, track data %s (%d names), meters %s", connected, tracks, len(bridge.names), meters)
        if tracks:
            wanted = [s for s in (args.scenarios or ",".join(SCENARIOS)).split(",") if s]
            for name in wanted:
                await getattr(live, name)()
        report["results"] = live.results
    finally:
        for task in tasks:
            task.cancel()
        bonjour.terminate()
        server.close()
    return report


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--drop", help="replay groups to leave out (handshake bisection)")
    parser.add_argument("--scenarios", help=f"comma list, default all: {','.join(SCENARIOS)}; '-' = connect only")
    parser.add_argument("--dump", help="append every byte EuControl sends to this file")
    parser.add_argument("--synthesized", action="store_true", help="synthesized handshake instead of the replay")
    parser.add_argument("--as-ipad", action="store_true",
                        help="present the iPad's surface ID (when EuControl is still set to the iPad and its app is closed)")
    parser.add_argument("--out", help="write the JSON report here")
    args = parser.parse_args()
    if args.scenarios == "-":
        args.scenarios = ","
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
    report = asyncio.run(run(args))
    text = json.dumps(report, indent=2)
    print(text)
    if args.out:
        with open(args.out, "w") as f:
            f.write(text)


if __name__ == "__main__":
    main()
