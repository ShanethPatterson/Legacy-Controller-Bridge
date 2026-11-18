"""Replay a --dump through the Python bridge and write the final console state as JSON, for the Swift parity test
(swift/Tests/DCommandKitTests/BridgeTests.swift, ParityWithPython).

    .venv/bin/python -m tools.state_dump captures/run/dump66.bin captures/run/dump66.state.json
"""
import asyncio, json, sys

import logging; logging.disable(logging.INFO)
from tools.sync_check import MemoryWorker, NullWriter, settle
from bridge.bridge import Bridge
from bridge.eucon import handshake
from bridge.eucon.framing import message_length
from bridge.eucon.server import Surface

async def main(path, out):
    loop = asyncio.get_running_loop()
    surface = Surface(handshake.synthesized()); surface.data_writer = NullWriter(); surface.ready.set()
    bridge = Bridge(loop, surface); bridge.worker = MemoryWorker()
    bridge.sections.prime = lambda: asyncio.sleep(0); bridge.status = None
    data = open(path, "rb").read(); i = 0
    while i < len(data) and (n := message_length(data, i)):
        await surface._on_message(data[i:i + n], None, NullWriter()); i += n
    settle(bridge); bridge.strips.paint_all()
    state = {u: {"faders": {str(k): v for k, v in st.faders.items()},
                 "leds": {f"{a:02x}/{b:02x}": v for (a, b), v in st.leds.items()},
                 "texts": {f"{a:02x}/{b:02x}": v for (a, b), v in st.texts.items()},
                 "meters": {str(k): list(v) for k, v in st.meters.items()}} for u, st in bridge.worker.units.items()}
    json.dump(state, open(out, "w"), indent=0, sort_keys=True)
    print({u: {k: len(v) for k, v in s.items()} for u, s in state.items()})

asyncio.run(main(sys.argv[1], sys.argv[2]))
