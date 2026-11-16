"""D-Command session on its own thread (BPF I/O blocks). Events go out through a callback; commands come in
through a thread-safe queue and are applied to each unit's desired state before the next sync."""

from __future__ import annotations

import logging
import queue
import threading
import time
from collections.abc import Callable

from bridge.constants import INTERFACE, RECLAIM_BACKOFF_S
from bridge.dcmd.session import Console
from bridge.dcmd.state import UnitState
from bridge.dcmd.surface import Event, decode_events
from bridge.l2io import RawSocket

log = logging.getLogger(__name__)
POLL_S = 0.01                          # receive window per loop; also bounds command latency

Command = Callable[[UnitState], None]   # applied to one unit's desired state


class ConsoleWorker(threading.Thread):
    def __init__(self, units: tuple[str, ...], on_event: Callable[[Event], None]):
        super().__init__(name="dcmd", daemon=True)
        self.units = units
        self.on_event = on_event
        self.commands: queue.Queue[tuple[str, Command]] = queue.Queue()
        self.stopping = threading.Event()

    def command(self, unit: str, fn: Command) -> None:
        self.commands.put((unit, fn))

    def run(self) -> None:
        sock = RawSocket(INTERFACE)
        console = Console(sock)
        pending: dict[str, list[Command]] = {n: [] for n in self.units}   # commands for units not seen yet
        next_claim: dict[str, float] = {n: 0.0 for n in self.units}
        try:
            while not self.stopping.is_set():
                console.pump(POLL_S)
                by_mac = {u.mac: n for n, u in console.units.items()}
                for msg in console.events:
                    for event in decode_events(by_mac.get(msg.src, "?"), msg):
                        self.on_event(event)
                console.events.clear()
                while not self.commands.empty():
                    name, fn = self.commands.get_nowait()
                    pending[name].append(fn)
                for name in self.units:
                    unit = console.units.get(name)     # appears once it has announced itself
                    if unit is None:
                        continue
                    for fn in pending[name]:
                        fn(unit.state)
                    pending[name].clear()
                    if not unit.claimed and time.monotonic() < next_claim[name]:
                        continue
                    try:
                        console.sync(unit)              # claims (or reclaims + repaints) as needed
                    except TimeoutError as e:
                        log.warning("%s: %s; retrying in %.0f s", name, e, RECLAIM_BACKOFF_S)
                        unit.claimed = False
                        next_claim[name] = time.monotonic() + RECLAIM_BACKOFF_S
                console.keepalive_due()
            for name in self.units:
                if name in console.units and console.units[name].claimed:
                    console.release(console.units[name])
        except Exception:
            log.exception("D-Command worker failed")
        finally:
            sock.close()
