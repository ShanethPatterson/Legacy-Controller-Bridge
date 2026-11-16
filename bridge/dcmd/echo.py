"""Phase 3 interactive check: claim units and reflect input back onto the console.

  buttons     -> toggle their own LED (latching, like PT mute)
  faders      -> position shown in the strip name cell and as the strip's left meter
  knobs       -> LED ring follows the turn
Every input event is logged. usage: python -m bridge.dcmd.echo [--seconds 60] [--units D-CMD-F D-CMD-M]
"""

from __future__ import annotations

import argparse
import logging
import time
from collections import defaultdict

from bridge.constants import ENCODER_COUNTS_PER_LED, FADER_MAX, INTERFACE, METER_COLUMN_LEDS, RING_CCW_BIT, RING_LEDS
from bridge.dcmd import codec
from bridge.dcmd.session import Console
from bridge.dcmd.surface import EncoderTurn, FaderMove, Switch, decode_events, is_fader_touch
from bridge.l2io import RawSocket

FRAME_S = 0.03                         # batch outgoing records at ~33 Hz
NAME_CELL = 0x07
RING_MAX = (RING_LEDS - 1) * ENCODER_COUNTS_PER_LED
RING_START = RING_MAX // 2              # center LED (bit 24)


class Echo:
    def __init__(self, console: Console):
        self.console = console
        self.leds: dict[tuple, bool] = defaultdict(bool)
        self.rings: dict[tuple, int] = defaultdict(lambda: RING_START)
        self.knobs: set[tuple] = set()
        self.meters: dict[str, dict[int, int]] = defaultdict(dict)
        self.pending: dict[str, list[bytes]] = defaultdict(list)

    def handle(self, event) -> None:
        logging.info("%s", event)
        key = (event.unit, event.a, event.b) if not isinstance(event, FaderMove) else None
        if isinstance(event, FaderMove):
            self.meters[event.unit][event.strip] = event.position * METER_COLUMN_LEDS // (FADER_MAX + 1)
            self.pending[event.unit].append(codec.text(event.strip, NAME_CELL, f"{event.position:>6}"))
        elif isinstance(event, EncoderTurn):
            self.knobs.add(key)
            self.rings[key] = max(0, min(RING_MAX, self.rings[key] + event.delta))
            led = RING_CCW_BIT - self.rings[key] // ENCODER_COUNTS_PER_LED   # clockwise = lower bit
            self.pending[event.unit].append(codec.ring(event.a, event.b, led))
        elif isinstance(event, Switch) and event.pressed and not is_fader_touch(event) and key not in self.knobs:
            self.leds[key] = not self.leds[key]
            self.pending[event.unit].append(codec.led(event.a, event.b, self.leds[key]))

    def flush(self) -> None:
        for name, recs in self.pending.items():
            if recs:
                self.console.send(self.console.units[name], recs)
        self.pending.clear()
        for name, strips in self.meters.items():
            slots = {s: (codec.thermometer(n), 0, bytes(8)) for s, n in strips.items()}
            self.console.send_meters(self.console.units[name], codec.meter_body(slots))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--seconds", type=float, default=60.0)
    parser.add_argument("--units", nargs="+", default=["D-CMD-F", "D-CMD-M"])
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(message)s")

    sock = RawSocket(INTERFACE)
    console = Console(sock)
    try:
        console.discover(tuple(args.units))
        by_mac = {console.units[n].mac: n for n in args.units}
        for name in args.units:
            console.claim(console.units[name])
        echo = Echo(console)
        end = time.monotonic() + args.seconds
        while time.monotonic() < end:
            console.pump(FRAME_S)
            for msg in console.events:
                for event in decode_events(by_mac.get(msg.src, "?"), msg):
                    echo.handle(event)
            console.events.clear()
            echo.flush()
            console.keepalive_due()
        for name in args.units:
            console.release(console.units[name])
    finally:
        sock.close()


if __name__ == "__main__":
    main()
