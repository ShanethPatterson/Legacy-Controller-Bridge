"""Emulated Avid Control surface: Bonjour advertisement + EuControl's two TCP connections.

usage: python -m bridge.eucon.server --capture captures/ipadctl__app_launch_connect__pt_quit__run2.pcap [--fader-test]

EuControl (the client) opens a data connection and then a heartbeat connection to our port. On the
data connection we greet, answer its hello with the replayed reply, then send the replayed init burst.
Close the iPad app first: EuControl accepts only one Avid Control, and the new surface must be Added once.
"""

from __future__ import annotations

import argparse
import asyncio
import logging
import signal
import socket
import struct
from collections import Counter
from dataclasses import replace
from datetime import datetime
from collections.abc import Callable

from bridge.constants import (
    APP_NAME_KIND, BRIDGE_LMAC, SOFTKEY_LEAD, SOFTKEY_SUB, COUNTER_KIND, COUNTER_LEAD, CONTROL_FLAGS_ACTIVATE, CONTROL_FLAGS_SUBSCRIBE, CONTROL_FLAGS_SURFACE, PARAM_TRACK_ACTIVATE, PARAM_TRACK_SUBSCRIBE, EUCON_HEARTBEAT, EUCON_HEARTBEAT_S, EUCON_PORT, EUCON_SERVICE,
    EUCON_VERSION_TXT, INIT_DELAY_S, LEVEL_STREAM_LEAD, METER_CONTAINER_LEAD, METER_CONTAINER_SUB, PARAM_FADER, PARAM_FADER_TOUCH, PARAM_TRACK_NUMBER, TEXT_LEAD,
    GRID_LABEL_LEAD, GRID_PAGE_KEY, SOFTKEY_BANK_COMMANDS, SOFTKEY_BANKS, SOFTKEY_LABEL_FIELD, SOFTKEY_LIGHT_SUB,
    TRACK_LIST_HEADER, TRACK_LIST_KIND, TRACK_LIST_LEAD, TRACK_MAP_TIMEOUT_S, TRANSPORT_COMMAND, TRANSPORT_KIND, TRANSPORT_LEAD, TRANSPORT_STATE,
)
from bridge.eucon import script as surface_script
from bridge.eucon.framing import is_known_lead, message_length
from bridge.meters import parse_clips, parse_container
from bridge.softkeys import SoftKeys

log = logging.getLogger(__name__)
CLIENT_HELLO_LEAD = 0x0A
FOCUS_CHANGE_LEAD = 0x99                 # EuControl re-sync when another app comes to the front
CONTROL_LEAD = 0x82
CONTROL = struct.Struct("!B3sIIi")       # lead, flags, object, param, value
TRANSPORT = struct.Struct("!BBBBI")       # lead, kind, button, command/state, value
READ_SIZE = 65536
STATS_INTERVAL_S = 5.0
TAIL_DELAY_S = 0.5                       # replay the iPad's post-init messages this long after init/re-sync

ControlHandler = Callable[[int, int, int], None]      # (object, param, value)
TextHandler = Callable[[int, int, str], None]         # (object, param, text)
LabelHandler = Callable[[int, int, int, str], None]   # 0x8e: (sub, group, index, text)
KnobHandler = Callable[[int, int, int, int], None]    # 0x8d: (kind, group, index, value)
MeterHandler = Callable[[str, int, int], None]        # ("level"|"gr", object, value)
TransportHandler = Callable[[int, int], None]         # (button, state)
CounterHandler = Callable[[int, str], None]           # (which counter, text)
AppHandler = Callable[[str], None]                    # focused application name
LABEL_LEAD = 0x8E
KNOB_LEAD = 0x8D


class Surface:
    def __init__(self, script: surface_script.SurfaceScript, on_control: ControlHandler | None = None,
                 replay_tail: bool = False, dump_path: str | None = None, focus: list[bytes] | None = None,
                 lmac: bytes = BRIDGE_LMAC):
        self.base_script = script
        self.lmac = lmac                              # surface ID presented to EuControl (reply, descriptor, Bonjour)
        self.dump = open(dump_path, "ab") if dump_path else None   # raw EuControl bytes, for analysis
        self.heartbeat_writer: asyncio.StreamWriter | None = None
        self.replay_tail = replay_tail
        self.focus = focus or []                      # strip-binding burst (iPad on PT focus), replayed last
        self.on_control = on_control or (lambda *_: None)
        self.on_text: TextHandler = lambda *_: None
        self.on_label: LabelHandler = lambda *_: None
        self.on_knob: KnobHandler = lambda *_: None
        self.on_meter: MeterHandler = lambda *_: None
        self.on_transport: TransportHandler = lambda *_: None
        self.on_counter: CounterHandler = lambda *_: None
        self.on_app: AppHandler = lambda *_: None
        self.on_session_start: Callable[[], None] = lambda: None   # new data connection: object ids reset
        self.on_tracks_removed: Callable[[list[int]], None] = lambda objs: None   # deleted or made inactive
        self.softkeys = SoftKeys()
        self.on_softkeys: Callable[[], None] = lambda: None   # a soft key's label or light changed
        self.data_writer: asyncio.StreamWriter | None = None
        self.ready = asyncio.Event()                  # init burst sent
        self.received: Counter = Counter()
        self.state: dict[tuple[int, int], int] = {}   # (object, param) -> last value from EuControl
        self.track_objects: dict[int, int] = {}       # track number -> object id (assigned per connection)
        self.subscribed: set[int] = set()             # track objects subscribed on this connection
        self._resync: asyncio.Task | None = None
        self._connections = 0

    async def handle(self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
        self._connections += 1
        peer = writer.get_extra_info("peername")
        is_data = self.data_writer is None or self.data_writer.is_closing()
        log.info("connection %d from %s (%s)", self._connections, peer, "data" if is_data else "heartbeat")
        if not is_data:
            self.heartbeat_writer = writer
        try:
            if is_data:
                await self._data(reader, writer)
            else:
                await self._heartbeat(reader, writer)
        except (OSError, asyncio.IncompleteReadError) as e:
            log.warning("connection from %s ended: %s", peer, e)
        finally:
            writer.close()
            if is_data:
                # Stop sending into a closed socket, and drop the heartbeat too so EuControl reconnects from scratch,
                # as it does when the bridge restarts. Left alone, EuControl kept the heartbeat and never came back.
                self.ready.clear()
                if self.heartbeat_writer is not None:
                    self.heartbeat_writer.close()

    async def _data(self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
        # Small control messages must go out immediately: Nagle + EuControl's delayed ACKs made knobs feel laggy.
        writer.get_extra_info("socket").setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        local_ip = socket.inet_aton(writer.get_extra_info("sockname")[0])
        script = surface_script.personalize(self.base_script, self.lmac, local_ip)
        self.data_writer = writer
        self.ready.clear()                            # same Event object: waiters keep working
        self.track_objects.clear()
        self.subscribed.clear()
        self.softkeys = SoftKeys()
        self.on_session_start()
        writer.write(script.greeting)
        await writer.drain()
        buffer = b""
        while chunk := await reader.read(READ_SIZE):
            if self.dump:
                self.write_dump(chunk)
            buffer += chunk
            i = 0
            while i < len(buffer) and (n := message_length(buffer, i)):
                await self._on_message(buffer[i:i + n], script, writer)
                i += n
            if i < len(buffer) and not is_known_lead(buffer[i]):
                log.error("unknown lead 0x%02x; dropping %d buffered bytes", buffer[i], len(buffer) - i)
                i = len(buffer)
            buffer = buffer[i:]
        log.warning("EuControl closed the data connection")

    def softkey_message(self, msg: bytes) -> None:
        keys, key = self.softkeys, (msg[1], msg[2])
        if msg[0] == SOFTKEY_LEAD:
            value = struct.unpack_from("!I", msg, 4)[0]
            if msg[1:3] == bytes((SOFTKEY_BANK_COMMANDS, GRID_PAGE_KEY)):
                keys.grid_page = value
            elif msg[3] == SOFTKEY_LIGHT_SUB and keys.unlit.get(key) != bool(value):
                keys.unlit[key] = bool(value)
                self.on_softkeys()
            return
        if msg[3] != SOFTKEY_LABEL_FIELD:
            return
        if msg[0] == GRID_LABEL_LEAD:
            if struct.unpack_from("!I", msg, 4)[0] != keys.grid_page:
                return
            text_at = 28
        else:
            text_at = 12
        text = msg[text_at:text_at + struct.unpack_from("!I", msg, text_at - 4)[0]].decode("latin1")
        if keys.labels.get(key) != text:
            keys.labels[key] = text
            self.on_softkeys()

    def write_dump(self, chunk: bytes) -> None:
        """A failing dump (disk full, 2026-11-17 12:52) must not take the EuControl connection down with it."""
        try:
            self.dump.write(chunk)
            self.dump.flush()
        except OSError as e:
            log.error("dump stopped (%s); the connection to EuControl continues", e)
            self.dump = None

    def keep_tracks(self, live: set[int]) -> None:
        """Drop the tracks that left EuControl's track list (deleted or made inactive in Pro Tools)."""
        removed = [o for o in self.track_objects.values() if o not in live]
        if removed:
            for track in [t for t, o in self.track_objects.items() if o not in live]:
                del self.track_objects[track]
            self.subscribed.difference_update(removed)
            log.info("tracks removed: objects %s", ", ".join(f"{o:#x}" for o in removed))
            self.on_tracks_removed(removed)

    def unnumber(self, obj: int) -> None:
        """An empty track number: the track is inside a folder that was just closed (I2), so it has no strip. Its
        state (mute, solo) is kept: it still counts for implied mutes and Solo Clear."""
        for track in [t for t, o in self.track_objects.items() if o == obj]:
            del self.track_objects[track]

    def renumber(self, obj: int, track: int) -> None:
        """Inserting or moving a track in Pro Tools re-sends the new numbers of every shifted track (dump 66), so an
        object's old number is dropped unless another object has already taken it."""
        old = next((t for t, o in self.track_objects.items() if o == obj), None)
        if old is not None and old != track:
            del self.track_objects[old]
        self.track_objects[track] = obj

    async def _on_message(self, msg: bytes, script, writer: asyncio.StreamWriter) -> None:
        self.received[msg[0]] += 1
        if msg[0] == CLIENT_HELLO_LEAD and not self.ready.is_set():
            writer.write(script.reply)
            await writer.drain()
            await asyncio.sleep(INIT_DELAY_S)
            writer.write(b"".join(script.init))
            await writer.drain()
            self.ready.set()
            log.info("handshake done: reply + %d init messages sent", len(script.init))
            if self.replay_tail:
                await self._send_tail(script, writer, "connect")
            if self.focus:
                await asyncio.sleep(TAIL_DELAY_S)
                patched = surface_script.personalize(replace(script, tail=self.focus), script.lmac, script.ip).tail
                writer.write(b"".join(patched))
                await writer.drain()
                log.info("replayed %d focus messages (strip binding)", len(patched))
        elif msg[0] == FOCUS_CHANGE_LEAD and self.ready.is_set() and self.replay_tail:
            # The iPad answers each focus change by re-sending its setup/subscriptions (E5 11:26:15).
            if self._resync is None or self._resync.done():
                self._resync = asyncio.create_task(self._send_tail(script, writer, "focus change"))
        elif msg[0] == TRACK_LIST_LEAD and msg[1:4] == TRACK_LIST_KIND:
            count = struct.unpack_from("!I", msg, 8)[0]
            self.keep_tracks(set(struct.unpack_from(f"!{count}I", msg, TRACK_LIST_HEADER)))
        elif msg[0] == TEXT_LEAD:
            obj, param, _, strlen = struct.unpack_from("!IIII", msg, 4)
            text = msg[20:20 + strlen].decode("latin1").strip()
            if param == PARAM_TRACK_NUMBER and text.isdigit():
                self.renumber(obj, int(text))
                if obj not in self.subscribed:
                    self.subscribed.add(obj)
                    await self.send_control(obj, PARAM_TRACK_SUBSCRIBE, 0, CONTROL_FLAGS_SUBSCRIBE)
                    await self.send_control(obj, PARAM_TRACK_ACTIVATE, 1, CONTROL_FLAGS_ACTIVATE)
            elif param == PARAM_TRACK_NUMBER and not text:
                self.unnumber(obj)
            self.on_text(obj, param, text)
        elif msg[0] == LABEL_LEAD:
            strlen = struct.unpack_from("!I", msg, 20)[0]
            self.on_label(msg[1], msg[2], msg[3], msg[24:24 + strlen].decode("latin1"))
        elif msg[0] == LEVEL_STREAM_LEAD:
            for record in parse_clips(msg):
                self.on_meter(*record)
        elif msg[0] == METER_CONTAINER_LEAD and msg[1] == METER_CONTAINER_SUB:
            for record in parse_container(msg):
                self.on_meter(*record)
        elif msg[0] == COUNTER_LEAD and msg[1] == APP_NAME_KIND and msg[2] == 0:
            strlen = struct.unpack_from("!I", msg, 8)[0]
            self.on_app(msg[12:12 + strlen].decode("latin1"))
        elif msg[0] == COUNTER_LEAD and msg[1] == COUNTER_KIND:
            strlen = struct.unpack_from("!I", msg, 8)[0]
            self.on_counter(msg[2], msg[12:12 + strlen].decode("latin1"))
        elif msg[0] in (COUNTER_LEAD, GRID_LABEL_LEAD, SOFTKEY_LEAD) and msg[1] in SOFTKEY_BANKS:
            self.softkey_message(msg)
        elif msg[0] == TRANSPORT_LEAD and msg[1] == TRANSPORT_KIND and msg[3] == TRANSPORT_STATE:
            _, _, button, _, state = TRANSPORT.unpack(msg)
            self.on_transport(button, state)
        elif msg[0] == KNOB_LEAD:
            self.on_knob(msg[1], msg[2], msg[3], struct.unpack_from("!i", msg, 16)[0])
        elif msg[0] == CONTROL_LEAD:
            _, _, obj, param, value = CONTROL.unpack(msg)
            if self.state.get((obj, param)) != value:
                self.state[(obj, param)] = value
                self.on_control(obj, param, value)

    async def _send_tail(self, script, writer: asyncio.StreamWriter, reason: str) -> None:
        await asyncio.sleep(TAIL_DELAY_S)
        writer.write(b"".join(script.tail))
        await writer.drain()
        log.info("replayed %d tail messages (%s)", len(script.tail), reason)

    async def _heartbeat(self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
        drain = asyncio.create_task(self._discard(reader))
        try:
            while not drain.done():
                writer.write(EUCON_HEARTBEAT)
                await writer.drain()
                await asyncio.sleep(EUCON_HEARTBEAT_S)
        finally:
            drain.cancel()

    @staticmethod
    async def _discard(reader: asyncio.StreamReader) -> None:
        while await reader.read(READ_SIZE):
            pass

    async def send_raw(self, msg: bytes) -> None:
        if self.data_writer is None or not self.ready.is_set():
            raise ConnectionError("EuControl not connected")
        self.data_writer.write(msg)
        await self.data_writer.drain()

    async def send_softkey(self, bank: int, key: int, pressed: bool) -> None:
        await self.send_raw(TRANSPORT.pack(SOFTKEY_LEAD, bank, key, SOFTKEY_SUB, int(pressed)))

    async def send_transport(self, button: int, value: int = 1) -> None:
        await self.send_raw(TRANSPORT.pack(TRANSPORT_LEAD, TRANSPORT_KIND, button, TRANSPORT_COMMAND, value))

    async def send_control(self, obj: int, param: int, value: int, flags: bytes = CONTROL_FLAGS_SURFACE) -> None:
        if self.data_writer is None or not self.ready.is_set():
            raise ConnectionError("EuControl not connected")
        self.data_writer.write(CONTROL.pack(CONTROL_LEAD, flags, obj, param, value))
        await self.data_writer.drain()


async def advertise(port: int, surface_id: bytes = BRIDGE_LMAC) -> asyncio.subprocess.Process:
    """Register the Bonjour service with macOS's built-in dns-sd (no extra dependency)."""
    name = surface_script.surface_name(surface_id)
    lmac = "-".join(f"{b:02X}" for b in surface_id)
    txt = ["d=1", "hbs=1", f"lmac={lmac}", f"Port={port}", f"version={EUCON_VERSION_TXT}"]
    instance = f"Avid Control ({name}) {name[-4:]}"
    # A killed bridge can leave its dns-sd child running; a duplicate registration stops EuControl reconnecting.
    stale = await asyncio.create_subprocess_exec("pkill", "-f", f"dns-sd -R {instance}")
    await stale.wait()
    log.info("advertising %r on %s port %d", instance, EUCON_SERVICE, port)
    return await asyncio.create_subprocess_exec(
        "dns-sd", "-R", instance, EUCON_SERVICE, "local", str(port), *txt,
        stdout=asyncio.subprocess.DEVNULL, stderr=asyncio.subprocess.DEVNULL)


async def object_for_track(surface: Surface, track: int) -> int:
    deadline = asyncio.get_running_loop().time() + TRACK_MAP_TIMEOUT_S
    while track not in surface.track_objects:
        if asyncio.get_running_loop().time() > deadline:
            raise TimeoutError(f"EuControl never labelled track {track}")
        await asyncio.sleep(0.1)
    return surface.track_objects[track]


async def fader_test(surface: Surface, track: int = 1) -> None:
    """Touch, sweep track's fader down and back to unity (750), release."""
    await surface.ready.wait()
    await asyncio.sleep(3)
    obj = await object_for_track(surface, track)
    log.info("fader test on track %d (object %d)", track, obj)
    await surface.send_control(obj, PARAM_FADER_TOUCH, 1)
    for value in [*range(750, 399, -25), *range(400, 751, 25)]:
        await surface.send_control(obj, PARAM_FADER, value)
        await asyncio.sleep(0.05)
    await surface.send_control(obj, PARAM_FADER_TOUCH, 0)
    log.info("fader test done")


async def main_async(args) -> None:
    script = surface_script.load(args.capture)
    focus = []
    if args.focus_window:
        *paths, ip, start, end = args.focus_window.split(",")
        focus = surface_script.load_window(paths, ip, datetime.fromisoformat(start).timestamp(),
                                           datetime.fromisoformat(end).timestamp())
        log.info("loaded %d focus messages", len(focus))
    surface = Surface(script, lambda o, p, v: log.info("EuControl: obj %d param %d = %d", o, p, v)
                      if surface.track_objects.get(args.watch_track) == o and p in (PARAM_FADER, PARAM_FADER_TOUCH)
                      else None, replay_tail=args.replay_tail, dump_path=args.dump, focus=focus)
    server = await asyncio.start_server(surface.handle, "0.0.0.0", args.port)
    bonjour = await advertise(args.port)
    tasks = [asyncio.create_task(fader_test(surface))] if args.fader_test else []
    main_task = asyncio.current_task()
    asyncio.get_running_loop().add_signal_handler(signal.SIGTERM, main_task.cancel)   # clean up dns-sd too
    try:
        while True:
            await asyncio.sleep(STATS_INTERVAL_S)
            log.info("received by lead: %s", {f"0x{k:02x}": v for k, v in sorted(surface.received.items())})
    finally:
        bonjour.terminate()          # withdraw the advertisement first
        server.close()               # don't wait for EuControl's open connections
        for t in tasks:
            t.cancel()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--capture", required=True, help="iPad connect capture (with SYN) to replay the handshake from")
    parser.add_argument("--port", type=int, default=EUCON_PORT)
    parser.add_argument("--fader-test", action="store_true")
    parser.add_argument("--replay-tail", action="store_true", help="also replay the iPad's post-init messages")
    parser.add_argument("--focus-window", help="PCAP[,PCAP...],SURFACE_IP,START,END (ISO times): replay that window")
    parser.add_argument("--dump", help="append every byte EuControl sends on the data connection to this file")
    parser.add_argument("--watch-track", type=int, default=1, help="log EuControl fader/touch changes for this track")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    try:
        asyncio.run(main_async(args))
    except (KeyboardInterrupt, asyncio.CancelledError):
        pass


if __name__ == "__main__":
    main()
