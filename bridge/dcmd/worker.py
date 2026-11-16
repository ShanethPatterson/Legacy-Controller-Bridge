"""D-Command session on its own thread (BPF I/O blocks). Events go out through a callback; commands come in
through a thread-safe queue and are applied to each unit's desired state before the next sync."""

from __future__ import annotations

import logging
import queue
import threading
from collections.abc import Callable

from bridge.constants import INTERFACE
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
        try:
            console.discover(self.units)
            by_mac = {console.units[n].mac: n for n in self.units}
            for name in self.units:
                console.claim(console.units[name])
            while not self.stopping.is_set():
                console.pump(POLL_S)
                for msg in console.events:
                    for event in decode_events(by_mac.get(msg.src, "?"), msg):
                        self.on_event(event)
                console.events.clear()
                while not self.commands.empty():
                    name, fn = self.commands.get_nowait()
                    fn(console.units[name].state)
                for name in self.units:
                    console.sync(console.units[name])
                console.keepalive_due()
            for name in self.units:
                console.release(console.units[name])
        except Exception:
            log.exception("D-Command worker failed")
        finally:
            sock.close()
