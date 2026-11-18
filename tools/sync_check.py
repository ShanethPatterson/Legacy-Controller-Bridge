"""Replay a recorded EuControl stream (--dump file) through the real Bridge and check that the console state built
incrementally equals a full repaint from the bridge's model. Any difference is a path that left the console stale.

    .venv/bin/python -m tools.sync_check captures/run/dump66.bin [--every 2000] [--limit-mb 30]

No hardware or network: the console is the in-memory UnitState, EuControl's side is the recorded bytes.
"""

from __future__ import annotations

import argparse
import asyncio
import sys

from bridge.bridge import Bridge
from bridge.dcmd.state import UnitState
from bridge.eucon import handshake
from bridge.eucon.framing import message_length
from bridge.eucon.server import Surface
from bridge.constants import STRIP_TRACKS

CHECK_EVERY = 2000                   # messages between checks
MAX_REPORTED = 10
TABLES = ("faders", "leds", "rings", "texts", "meters")


class MemoryWorker:
    def __init__(self) -> None:
        self.units = {unit: UnitState() for unit in STRIP_TRACKS}

    def command(self, unit, fn) -> None:
        fn(self.units[unit])


class NullWriter:
    def write(self, data: bytes) -> None:
        pass

    async def drain(self) -> None:
        pass


def snapshot(worker: MemoryWorker) -> dict:
    return {(unit, t): dict(getattr(st, t)) for unit, st in worker.units.items() for t in TABLES}


def differences(before: dict, after: dict) -> list[str]:
    out = []
    for key in before:
        for field in set(before[key]) | set(after[key]):
            if before[key].get(field) != after[key].get(field):
                out.append(f"{key[0]} {key[1]} {field}: {before[key].get(field)!r} -> {after[key].get(field)!r}")
    return out


def settle(bridge: Bridge) -> None:
    """Fire debounced repaints now: replay compresses time, the real bridge would have run them by the next check."""
    if bridge.renumbered is not None:
        bridge.renumbered.cancel()
        bridge.repaint_after_renumber()


async def replay(data: bytes, every: int) -> int:
    loop = asyncio.get_running_loop()
    surface = Surface(handshake.synthesized())
    surface.data_writer = NullWriter()
    surface.ready.set()
    bridge = Bridge(loop, surface)
    bridge.worker = MemoryWorker()
    bridge.sections.prime = lambda: asyncio.sleep(0)
    bridge.status = None
    count = failures = i = 0
    while i < len(data) and (n := message_length(data, i)):
        await surface._on_message(data[i:i + n], None, NullWriter())
        i, count = i + n, count + 1
        if count % every == 0:
            settle(bridge)
            before = snapshot(bridge.worker)
            bridge.strips.paint_all()
            if diff := differences(before, snapshot(bridge.worker)):
                failures += 1
                if failures <= MAX_REPORTED:
                    print(f"byte {i}, message {count}: {len(diff)} stale fields, e.g. " + "; ".join(diff[:4]))
    print(f"{count} messages, {count // every} checks, {failures} with stale console state; "
          f"{len(surface.track_objects)} tracks at the end")
    return failures


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("dump")
    parser.add_argument("--every", type=int, default=CHECK_EVERY)
    parser.add_argument("--limit-mb", type=float, help="replay only the first N MB")
    args = parser.parse_args()
    data = open(args.dump, "rb").read()
    if args.limit_mb:
        data = data[:int(args.limit_mb * 1_000_000)]
    sys.exit(1 if asyncio.run(replay(data, args.every)) else 0)


if __name__ == "__main__":
    main()
