"""Labeled EUCON captures of Pro Tools-side actions: connect as the bridge's surface (console state in memory), drive
Pro Tools' menus and shortcuts through Accessibility (System Events), and write a marker before and after each action
with the dump's byte offset, so every action can be found in the recording.

    .venv/bin/python -m tools.pt_probe --dump captures/run/probeN.bin [--steps new_track,delete_track]
    .venv/bin/python -m tools.pt_probe --observe captures/X.markers.jsonl   # another surface (iPad) is connected:
                                                    # only drive PT and mark; record that surface with tcpdump

Needs: the real bridge stopped, EuControl pointed at "Avid Control-4401", a THROWAWAY session open (it creates,
deletes and saves), Accessibility permission for the app running this, and nobody typing meanwhile (keystrokes go to
the frontmost app; each step re-activates Pro Tools first).
"""

from __future__ import annotations

import argparse
import asyncio
import json
import logging
import time

from bridge.bridge import Bridge
from bridge.constants import BRIDGE_LMAC, EUCON_PORT
from bridge.eucon import handshake
from bridge.eucon.server import Surface, advertise
from tools.sync_check import MemoryWorker

log = logging.getLogger("pt_probe")
CONNECT_TIMEOUT_S = 30.0
QUIET_S = 3.0                         # before and after each action, so its messages stand apart
DIALOG_S = 1.5                        # for a Pro Tools dialog to open
PT = 'tell application "System Events" to tell process "Pro Tools" to '


def menu(bar: str, item: str) -> str:
    return PT + f'click menu item "{item}" of menu 1 of menu bar item "{bar}" of menu bar 1'


def keys(stroke: str) -> str:
    return PT + stroke


# step -> AppleScript snippets run in order (DIALOG_S apart). New tracks are selected by Pro Tools, so the steps after
# new_track act on the track it just made.
STEPS: dict[str, list[str]] = {
    "baseline": [],
    "new_track": [menu("Track", "New..."), keys("keystroke return")],
    "make_inactive": [menu("Track", "Make Inactive")],
    "make_active": [menu("Track", "Make Active")],
    "delete_track": [menu("Track", "Delete")],
    "save": [menu("File", "Save Session")],
    "loop_playback_on": [menu("Options", "Loop Playback")],
    "loop_playback_off": [menu("Options", "Loop Playback")],
    "record": [keys("keystroke space using command down")],
    "stop": [keys("keystroke space")],
    "return_to_zero": [keys("key code 36")],
    "go_to_end": [keys("key code 36 using option down")],
}
DEFAULT_STEPS = ("baseline", "new_track", "make_inactive", "make_active", "delete_track", "save",
                 "loop_playback_on", "loop_playback_off", "record", "stop", "go_to_end", "return_to_zero")


async def osascript(script: str) -> str:
    proc = await asyncio.create_subprocess_exec("osascript", "-e", script, stdout=asyncio.subprocess.PIPE,
                                                stderr=asyncio.subprocess.PIPE)
    out, err = await proc.communicate()
    if proc.returncode:
        raise RuntimeError(f"osascript failed: {err.decode().strip()}")
    return out.decode().strip()


async def until(check, timeout: float) -> bool:
    end = time.monotonic() + timeout
    while not check():
        if time.monotonic() > end:
            return False
        await asyncio.sleep(0.1)
    return True


async def steps(names: list[str], mark) -> None:
    for step in names:
        await osascript('tell application "Pro Tools" to activate')
        mark(step, "start")
        try:
            for script in STEPS[step]:
                await osascript(script)
                await asyncio.sleep(DIALOG_S)
        except RuntimeError as e:
            mark(step, "failed", error=str(e))
            return
        await asyncio.sleep(QUIET_S)
        mark(step, "end")


def marker_writer(path: str, extra=dict):
    markers = open(path, "a")

    def mark(step: str, phase: str, **fields) -> None:
        row = {"time": time.strftime("%H:%M:%S"), "epoch": round(time.time(), 3), "step": step, "phase": phase,
               **extra(), **fields}
        markers.write(json.dumps(row) + "\n")
        markers.flush()
        log.info("%s", row)
    return mark


async def observe(args) -> None:
    await asyncio.sleep(QUIET_S)
    await steps(args.steps.split(",") if args.steps else list(DEFAULT_STEPS), marker_writer(args.observe))


async def run(args) -> None:
    surface = Surface(handshake.synthesized(), replay_tail=True, dump_path=args.dump, lmac=BRIDGE_LMAC)
    bridge = Bridge(asyncio.get_running_loop(), surface)
    bridge.worker = MemoryWorker()
    server = await asyncio.start_server(surface.handle, "0.0.0.0", EUCON_PORT)
    bonjour = await advertise(EUCON_PORT, BRIDGE_LMAC)
    tasks = [asyncio.create_task(bridge.show_status()), asyncio.create_task(bridge.tick())]

    def position() -> dict:
        surface.dump.flush()
        return {"offset": surface.dump.tell(), "tracks": len(surface.track_objects)}
    mark = marker_writer(args.dump + ".markers.jsonl", position)

    try:
        if not (await until(surface.ready.is_set, CONNECT_TIMEOUT_S)
                and await until(lambda: bool(bridge.names), CONNECT_TIMEOUT_S)):
            raise RuntimeError("EuControl did not connect or send track data")
        await asyncio.sleep(QUIET_S)
        await steps(args.steps.split(",") if args.steps else list(DEFAULT_STEPS), mark)
    finally:
        for task in tasks:
            task.cancel()
        bonjour.terminate()
        server.close()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--dump", help="connect as the surface and dump what EuControl sends")
    mode.add_argument("--observe", help="marker file only; another surface is connected and captured by tcpdump")
    parser.add_argument("--steps", help=f"comma list (default: all): {','.join(STEPS)}")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
    asyncio.run(observe(args) if args.observe else run(args))


if __name__ == "__main__":
    main()
