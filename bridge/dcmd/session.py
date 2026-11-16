"""D-Command session: discover units, claim (0xE2), reliable data with acks, keepalive, release (0xE3).

Sequence rules (docs/protocol-dcommand.md "Claim handshake"): claim uses seq 1, data starts at 2 and
advances by max(record count, 1); meters (type 0x02) have their own seq and are never acked.
"""

from __future__ import annotations

import logging
import time
from dataclasses import dataclass, field

from bridge.constants import (
    ACK_TIMEOUT_S, ANNOUNCE_NAME_OFFSET, BROADCAST_MAC, DISCOVERY_TIMEOUT_S, FIRST_DATA_SEQ,
    KEEPALIVE_INTERVAL_S, MAX_MESSAGE_LEN, MAX_RETRIES, METER_SEND_INTERVAL_S, REPAINT_AFTER_CLAIM_S, TYPE_ACK, TYPE_ANNOUNCE_CLAIMED, TYPE_ANNOUNCE_UNCLAIMED,
    TYPE_CLAIM, TYPE_DATA, TYPE_DISCOVER, TYPE_METER, TYPE_RELEASE,
)
from bridge.dcmd import codec
from bridge.dcmd.state import UnitState
from bridge.l2io import RawSocket

log = logging.getLogger(__name__)
ANNOUNCE_TYPES = (TYPE_ANNOUNCE_UNCLAIMED, TYPE_ANNOUNCE_CLAIMED)


@dataclass
class Unit:
    mac: bytes
    name: str
    seq: int = FIRST_DATA_SEQ
    meter_seq: int = 1
    last_sent: float = 0.0
    acked: set[int] = field(default_factory=set)
    claimed: bool = False
    repaint_at: float = 0.0
    meters_sent_at: float = 0.0
    state: UnitState = field(default_factory=UnitState)


class Console:
    def __init__(self, sock: RawSocket):
        self.sock = sock
        self.units: dict[str, Unit] = {}
        self.events: list[codec.Message] = []      # unit -> host input messages, already acked

    def _send(self, unit_mac: bytes, payload: bytes) -> None:
        self.sock.send(codec.frame(unit_mac, self.sock.mac, payload))

    def pump(self, timeout: float) -> None:
        """Receive for up to `timeout` s: learn units, record acks, ack and queue input."""
        for raw in self.sock.recv(timeout):
            msg = codec.decode(raw)
            if msg is None:
                continue
            if msg.type in ANNOUNCE_TYPES and len(msg.body) > ANNOUNCE_NAME_OFFSET:
                name = msg.body[ANNOUNCE_NAME_OFFSET:].split(b"\0", 1)[0].decode("latin1").strip()
                unit = self.units.setdefault(name, Unit(msg.src, name))
                if unit.claimed and msg.type == TYPE_ANNOUNCE_UNCLAIMED:
                    log.warning("%s dropped the claim (power blip or timeout)", name)
                    unit.claimed = False
            elif msg.dst != self.sock.mac:
                continue
            elif msg.type == TYPE_ACK:
                for unit in self.units.values():
                    if unit.mac == msg.src:
                        unit.acked.add(msg.ack)
            elif msg.type == TYPE_DATA:
                self._send(msg.src, codec.encode(TYPE_ACK, 0, ack=msg.seq))
                self.events.append(msg)

    def discover(self, names: tuple[str, ...]) -> None:
        deadline = time.monotonic() + DISCOVERY_TIMEOUT_S
        while not all(n in self.units for n in names):
            if time.monotonic() > deadline:
                raise TimeoutError(f"units not heard: {set(names) - set(self.units)}")
            self.pump(0.5)

    def _reliable(self, unit: Unit, payload: bytes, seq: int) -> None:
        for attempt in range(MAX_RETRIES):
            self._send(unit.mac, payload)
            deadline = time.monotonic() + ACK_TIMEOUT_S
            while time.monotonic() < deadline:
                self.pump(ACK_TIMEOUT_S / 5)
                if seq in unit.acked:
                    unit.acked.discard(seq)
                    unit.last_sent = time.monotonic()
                    return
            log.warning("%s: no ack for seq %d (attempt %d)", unit.name, seq, attempt + 1)
        raise TimeoutError(f"{unit.name}: seq {seq} never acked")

    def claim(self, unit: Unit) -> None:
        self._send(BROADCAST_MAC, codec.encode(TYPE_DISCOVER, 1))
        self._reliable(unit, codec.encode(TYPE_CLAIM, 1), 1)
        unit.seq = FIRST_DATA_SEQ
        unit.claimed = True
        log.info("claimed %s", unit.name)

    def send(self, unit: Unit, recs: list[bytes]) -> None:
        for group in codec.batch(recs, MAX_MESSAGE_LEN) or [[]]:      # [[]] = keepalive
            seq = unit.seq
            self._reliable(unit, codec.encode(TYPE_DATA, seq, b"".join(group), len(group)), seq)
            unit.seq += max(len(group), 1)

    def sync(self, unit: Unit) -> None:
        """Push the unit's pending state changes and its meter frame; reclaim + repaint if it dropped."""
        if not unit.claimed:
            self.claim(unit)
            unit.state.pending = unit.state.redraw()
            unit.repaint_at = time.monotonic() + REPAINT_AFTER_CLAIM_S
        elif unit.repaint_at and time.monotonic() >= unit.repaint_at:
            unit.repaint_at = 0.0
            unit.state.pending = unit.state.redraw()
        if recs := unit.state.take_pending():
            self.send(unit, recs)
        now = time.monotonic()
        if unit.state.meters_dirty and now - unit.meters_sent_at >= METER_SEND_INTERVAL_S:
            self.send_meters(unit, unit.state.meter_body())
            unit.state.meters_dirty, unit.meters_sent_at = False, now

    def send_meters(self, unit: Unit, body: bytes) -> None:
        self._send(unit.mac, codec.encode(TYPE_METER, unit.meter_seq, body, 1))
        unit.meter_seq += 1

    def keepalive_due(self) -> None:
        for unit in self.units.values():
            if unit.claimed and time.monotonic() - unit.last_sent >= KEEPALIVE_INTERVAL_S:
                try:
                    self.send(unit, [])
                except TimeoutError:
                    log.warning("%s: keepalive not acked; will reclaim", unit.name)
                    unit.claimed = False

    def release(self, unit: Unit) -> None:
        """Best effort: a unit that has gone silent will drop the claim on its own (~30–45 s)."""
        seq = unit.seq
        unit.claimed = False
        try:
            self._reliable(unit, codec.encode(TYPE_RELEASE, seq), seq)
            log.info("released %s", unit.name)
        except TimeoutError:
            log.error("%s: release not acked; unit may be offline", unit.name)
