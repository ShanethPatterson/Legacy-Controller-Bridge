"""Run the bridge: D-Command <-> emulated Avid Control <-> EuControl <-> Pro Tools.

usage: python -m bridge [--dump captures/run/dumpN.bin] [--mapping my-mapping.json]
Close the Avid Control app first (EuControl accepts one Avid Control). Pro Tools must be in EUCON mode.
"""

from __future__ import annotations

import argparse
import asyncio
import logging
import signal

from bridge import frontapp, mapping
from bridge.bridge import Bridge
from bridge.hardware import Hardware
from bridge.constants import EUCON_PORT
from bridge.eucon import handshake
from bridge.eucon import script as surface_script
from bridge.eucon.server import Surface, advertise


async def main_async(args) -> None:
    loop = asyncio.get_running_loop()
    drop = frozenset(g for g in args.drop.split(",") if g) if args.drop else frozenset()
    if args.capture:                                   # fallback: replay a recorded iPad handshake
        script = surface_script.load(args.capture, drop_binding=args.no_binding, drop_groups=drop)
    else:                                              # default (verified on the console 2026-11-17)
        script = handshake.synthesized()
    surface = Surface(script, replay_tail=True,
                      dump_path=args.dump)
    prefs = mapping.load_prefs(args.mapping)
    bridge = Bridge(loop, surface, mapping.load(args.mapping), prefs, Hardware(tuple(prefs["units"])),
                    mapping.load_gestures(args.mapping))
    server = await asyncio.start_server(surface.handle, "0.0.0.0", args.port)
    bonjour = await advertise(args.port)
    bridge.worker.start()
    blinker = asyncio.create_task(bridge.tick())
    status = asyncio.create_task(bridge.show_status())
    front_app = asyncio.create_task(frontapp.watch(bridge.show_front_app))
    loop.add_signal_handler(signal.SIGTERM, asyncio.current_task().cancel)
    try:
        await asyncio.Event().wait()
    finally:
        blinker.cancel()
        status.cancel()
        front_app.cancel()
        bonjour.terminate()
        server.close()
        bridge.worker.stopping.set()
        await loop.run_in_executor(None, bridge.worker.join, 5)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--capture", help="replay the surface handshake from an iPad connect capture instead of "
                        "building it (fallback; the built handshake is the default)")
    parser.add_argument("--synthesized", action="store_true", help=argparse.SUPPRESS)   # the default now; kept for old scripts
    parser.add_argument("--port", type=int, default=EUCON_PORT)
    parser.add_argument("--no-binding", action="store_true", help="don't replay the recorded strip-binding messages")
    parser.add_argument("--drop", help="comma-separated replay groups to leave out, for handshake bisection: "
                        + ", ".join(surface_script.REPLAY_GROUPS))
    parser.add_argument("--mapping", help="JSON file overriding main-unit switch actions (python -m bridge.mapping "
                        "prints the defaults)")
    parser.add_argument("--dump", help="append every byte EuControl sends to this file (for analysis)")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
    try:
        asyncio.run(main_async(args))
    except (KeyboardInterrupt, asyncio.CancelledError):
        pass


if __name__ == "__main__":
    main()
