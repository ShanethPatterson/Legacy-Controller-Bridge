"""Phase 3 hardware check: claim one unit, hold a meter pattern, release.

usage: python -m bridge.dcmd.demo --unit D-CMD-F --hold 20 --meter 0=10 --meter 1=23 [--spare 0=0000ffff00000000]
  --meter STRIP=SEGMENTS   bar with the lowest SEGMENTS LEDs lit
  --spare STRIP=HEX        8 bytes for the slot's unused field (second-meter / GR experiment)
"""

from __future__ import annotations

import argparse
import logging
import time

from bridge.constants import INTERFACE
from bridge.dcmd import codec
from bridge.dcmd.session import Console
from bridge.l2io import RawSocket

METER_REFRESH_S = 0.1
SPARE_LEN = 8


def parse_pairs(items: list[str], value) -> dict[int, object]:
    return {int(k): value(v) for k, v in (item.split("=", 1) for item in items)}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--unit", default="D-CMD-F")
    parser.add_argument("--hold", type=float, default=20.0, help="seconds to hold the pattern")
    parser.add_argument("--meter", action="append", default=[])
    parser.add_argument("--spare", action="append", default=[])
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")

    bars = parse_pairs(args.meter, int)
    spares = parse_pairs(args.spare, bytes.fromhex)
    slots = {strip: (codec.thermometer(bars.get(strip, 0)), 0, spares.get(strip, bytes(SPARE_LEN)))
             for strip in set(bars) | set(spares)}

    sock = RawSocket(INTERFACE)
    console = Console(sock)
    try:
        console.discover((args.unit,))
        unit = console.units[args.unit]
        console.claim(unit)
        body = codec.meter_body(slots)
        end = time.monotonic() + args.hold
        while time.monotonic() < end:
            console.send_meters(unit, body)
            console.keepalive_due()
            console.pump(METER_REFRESH_S)
        for event in console.events:
            logging.info("input: %s", [r.hex(" ") for r in codec.records(event.body)])
        console.release(unit)
    finally:
        sock.close()


if __name__ == "__main__":
    main()
