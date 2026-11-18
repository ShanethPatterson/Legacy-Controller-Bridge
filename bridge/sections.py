"""D-Command EQ and DYN sections <-> the emulated Avid Control's plug-in knob page.

Both sections share EuControl's single 8-knob page, so touching a knob first switches the page (EQ or
Dynamics). D-Command knobs are matched to EuControl knob slots by label, so any plug-in works.
"""

from __future__ import annotations

import asyncio
import logging
import struct
import time
from collections.abc import Callable

from bridge.constants import (
    DYN_KNOBS, DYN_SECTION, ENCODER_ACCEL, ENCODER_STEP, ENTER_CHANNEL_GROUP, ENTER_CHANNEL_VALUE, EQ_IN_BUTTONS,
    EQ_KNOBS, EQ_MODE_BUTTONS, EQ_SECTION, KNOB_CTX, KNOB_GROUP, KNOB_KIND_ENTER_CHANNEL, KNOB_KIND_IN, KNOB_KIND_POSITION,
    KNOB_KIND_PUSH, KNOB_KIND_SELECT, KNOB_KIND_TOUCH, KNOB_KIND_VALUE, KNOB_LEAD, KNOB_MAX, KNOB_SLOTS, LABEL_SUB_NAME,
    LABEL_SUB_VALUE, PAGE_DYNAMICS, PAGE_EQ, PAGE_GROUP, READOUT_HOLD_S, RING_CCW_BIT, RING_LEDS, SECTION_BYPASS,
    TITLE_GROUP,
)
from bridge.text import abbreviate, fit_value

log = logging.getLogger(__name__)
KNOB_MSG = struct.Struct("!BBBBB3s8si")
LABEL_WAIT_S = 0.15                    # time for EuControl to relabel after a page change (E9: same ms)
SECTION_DISPLAY_CELL = 0x00            # S2: EQ value text at 1a/00, DYN at 1b/00
LATENCY_REPORT_EVERY = 30
EQ_BAND_LABEL = {"LF": "lo", "LMF": "lo mid", "HMF": "hi mid", "HF": "hi"}
EQ_ROLE = ("q", "freq", "gain")
TOGGLE_Q_BANDS = ("LMF", "HMF")      # EuControl EQ page: these slots toggle Freq <-> Q (E7)
PAGE_SECTION = {PAGE_EQ: EQ_SECTION, PAGE_DYNAMICS: DYN_SECTION}

Send = Callable[[bytes], "asyncio.Future"]
LedSink = Callable[[int, int, int | None], None]          # (section, addr_b, ring bit or None)
TextSink = Callable[[int, int, str], None]                 # (section, cell, text)
SwitchLedSink = Callable[[int, int, bool], None]           # (section, addr_b, lit)
BAND_BY_IN_BUTTON = {addr: band for band, addr in EQ_IN_BUTTONS.items()}
BAND_BY_SHAPE_BUTTON = {addr: band for band, addr in EQ_MODE_BUTTONS.items()}   # LF/HF shape (iPad 16:37:14 / 16:37:27)
FREQ, GAIN = 1, 2                                          # indices into EQ_KNOBS roles (Q, freq, gain)


def knob_msg(kind: int, group: int, idx: int, value: int) -> bytes:
    return KNOB_MSG.pack(KNOB_LEAD, kind, group, idx, 0, KNOB_CTX, bytes(8), value)


def ring_bit(position: int) -> int:
    return RING_CCW_BIT - round(max(0, min(KNOB_MAX, position)) * (RING_LEDS - 1) / KNOB_MAX)


class Sections:
    def __init__(self, send: Send, ring: LedSink, text: TextSink, led: SwitchLedSink):
        self.send, self.ring, self.text, self.led = send, ring, text, led
        self.labels: dict[int, str] = {}       # slot -> knob name (lowercased)
        self.values: dict[int, str] = {}       # slot -> value text
        self.positions: dict[int, int] = {}    # slot -> 0..999
        self.names: dict[int, str] = {}        # slot -> knob name as EuControl shows it
        self.on_update: Callable[[int], None] = lambda slot: None   # a slot's name, value or position changed
        self.page: int | None = None
        self.channel_mode = False
        self.touched: dict[tuple[int, int], int] = {}     # (section, addr_b) -> slot while touched
        self.sent_at: dict[int, float] = {}               # slot -> time of our last value send (latency probe)
        self.latencies: list[float] = []
        self.plugin_names: dict[int, str] = {}           # section -> focused plug-in name

    # ---------- EuControl -> state ----------
    def on_label(self, sub: int, group: int, idx: int, text: str) -> None:
        if sub == LABEL_SUB_NAME and group == TITLE_GROUP and idx in PAGE_SECTION:
            self.plugin_names[PAGE_SECTION[idx]] = text.strip()
            self.show_plugin_name(PAGE_SECTION[idx])
            return
        if group != KNOB_GROUP or idx >= KNOB_SLOTS:
            return
        if sub == LABEL_SUB_NAME:
            self.names[idx] = text.strip()
            self.labels[idx] = text.strip().lower()
        elif sub == LABEL_SUB_VALUE:
            self.values[idx] = text.strip()
            if (sent := self.sent_at.pop(idx, None)) is not None:
                self.latencies.append(time.monotonic() - sent)
                if len(self.latencies) >= LATENCY_REPORT_EVERY:
                    lat = sorted(self.latencies)
                    log.info("EuControl round trip (send -> value text): median %.0f ms, p90 %.0f ms, max %.0f ms",
                             1000 * lat[len(lat) // 2], 1000 * lat[int(len(lat) * 0.9)], 1000 * lat[-1])
                    self.latencies.clear()
            for (section, _b), slot in self.touched.items():
                if slot == idx:
                    self.text(section, SECTION_DISPLAY_CELL, fit_value(self.values[idx]))
        self.on_update(idx)

    def on_knob(self, kind: int, group: int, idx: int, value: int) -> None:
        if kind == KNOB_KIND_IN:
            self.on_in_state(group, idx, bool(value))
        if kind == KNOB_KIND_POSITION and group == KNOB_GROUP:
            if idx in self.touched.values():
                return          # EuControl's reports lag our own target while the knob is being turned
            self.positions[idx] = value
            for section, addr_b in self.controls_for_slot(idx):
                self.ring(section, addr_b, ring_bit(value))
            self.on_update(idx)

    def on_in_state(self, group: int, idx: int, is_in: bool) -> None:
        """EuControl's In state: per knob slot (8d 09 00 slot) and per page (8d 09 06 page), E11 15:10:53 / 15:11:13."""
        if group == TITLE_GROUP and idx in PAGE_SECTION:
            self.led(PAGE_SECTION[idx], SECTION_BYPASS, not is_in)
        elif group == KNOB_GROUP and self.page == PAGE_EQ:
            for band, roles in EQ_KNOBS.items():      # a band's In sits under its gain knob's slot (E11)
                if self.find_slot(EQ_SECTION, roles[GAIN]) == idx:
                    self.led(EQ_SECTION, EQ_IN_BUTTONS[band], is_in)

    # ---------- mapping ----------
    def eq_target(self, addr_b: int) -> tuple[str, str] | None:
        for band, roles in EQ_KNOBS.items():
            if addr_b in roles:
                return band, EQ_ROLE[roles.index(addr_b)]
        return None

    def find_slot(self, section: int, addr_b: int) -> int | None:
        if section == EQ_SECTION and (target := self.eq_target(addr_b)):
            band, role = target
            prefix = EQ_BAND_LABEL[band]
            # Lo/Hi Mid show Freq or Q in one slot (toggled by Select), so their Q knobs share the Freq slot.
            accepted = {"q", "freq"} if role in ("q", "freq") and band in TOGGLE_Q_BANDS else {role}
            for slot, name in self.labels.items():
                if not name.startswith(prefix + " "):
                    continue
                rest = name[len(prefix) + 1:]
                if prefix in ("lo", "hi") and rest.startswith("mid"):     # "lo freq" must not match "lo mid freq"
                    continue
                if rest.split()[0] in accepted:
                    return slot
            return None
        if section == DYN_SECTION:
            role = next((r for r, b in DYN_KNOBS.items() if b == addr_b), None)
            matches = [s for s, n in self.labels.items() if role and role in n]
            return min(matches, key=lambda s: (not self.labels[s].startswith("c "), s)) if matches else None
        return None

    def controls_for_slot(self, slot: int) -> list[tuple[int, int]]:
        out = [(sec, b) for (sec, b), s in self.touched.items() if s == slot]
        if out:
            return out
        if self.page == PAGE_EQ:
            # A Lo/Hi Mid slot shows either Freq or Q; only the matching knob's ring may follow it.
            showing_q = self.labels.get(slot, "").endswith(" q")
            return [(EQ_SECTION, b) for roles in EQ_KNOBS.values() for b in roles
                    if self.find_slot(EQ_SECTION, b) == slot and (self.eq_target(b)[1] == "q") == showing_q]
        if self.page == PAGE_DYNAMICS:
            return [(DYN_SECTION, b) for b in DYN_KNOBS.values() if self.find_slot(DYN_SECTION, b) == slot]
        return []

    def reset(self) -> None:
        """New EuControl connection: it starts outside channel view with no page shown."""
        self.page, self.channel_mode = None, False
        self.labels.clear()
        self.plugin_names.clear()

    async def prime(self) -> None:
        """EuControl shows one knob page at a time; visit Dynamics then EQ so both sections show rings and
        plug-in names before they are touched. Only the page shown last keeps updating live."""
        if self.touched:
            return
        for section in (DYN_SECTION, EQ_SECTION):
            self.page = None
            await self.ensure_page(section)

    # ---------- D-Command -> EuControl ----------
    async def ensure_page(self, section: int) -> None:
        await self.show(PAGE_EQ if section == EQ_SECTION else PAGE_DYNAMICS)

    async def show(self, page: int) -> None:
        if self.page == page:
            return
        if not self.channel_mode:
            await self.send(knob_msg(KNOB_KIND_ENTER_CHANNEL, ENTER_CHANNEL_GROUP, 0, ENTER_CHANNEL_VALUE))
            self.channel_mode = True
        for pressed in (1, 0):
            await self.send(knob_msg(KNOB_KIND_PUSH, PAGE_GROUP, page, pressed))
        self.page = page
        self.labels.clear()
        self.names.clear()
        await asyncio.sleep(LABEL_WAIT_S)
        log.info("page %d -> labels %s", page, [self.labels.get(i) for i in range(KNOB_SLOTS)])

    async def touch(self, section: int, addr_b: int, pressed: bool) -> None:
        if pressed:
            await self.ensure_page(section)
            slot = self.find_slot(section, addr_b)
            if slot is None:
                log.info("no EuControl knob for %02x/%02x (labels %s)", section, addr_b, self.labels)
                return
            if section == EQ_SECTION and await self.fix_q_mode(addr_b, slot):
                slot = self.find_slot(section, addr_b) or slot
            self.touched[(section, addr_b)] = slot
            log.info("knob %02x/%02x -> slot %d %r", section, addr_b, slot, self.labels.get(slot))
            await self.send(knob_msg(KNOB_KIND_TOUCH, KNOB_GROUP, slot, 1))
            if slot in self.values:
                self.text(section, SECTION_DISPLAY_CELL, fit_value(self.values[slot]))
        elif (slot := self.touched.pop((section, addr_b), None)) is not None:
            await self.send(knob_msg(KNOB_KIND_TOUCH, KNOB_GROUP, slot, 0))
            asyncio.get_running_loop().call_later(READOUT_HOLD_S, self.show_plugin_name, section)

    def show_plugin_name(self, section: int) -> None:
        """Idle section display = plug-in name (manual pp.64, 71); values only while a knob is touched."""
        if section in self.plugin_names and not any(sec == section for sec, _b in self.touched):
            self.text(section, SECTION_DISPLAY_CELL, abbreviate(self.plugin_names[section]))

    async def press(self, section: int, addr_b: int) -> None:
        """EQ band In and the sections' Bypass: tap EuControl's In under that knob, or the page's In."""
        if section == EQ_SECTION and addr_b in BAND_BY_IN_BUTTON:
            await self.ensure_page(section)
            slot = self.find_slot(section, EQ_KNOBS[BAND_BY_IN_BUTTON[addr_b]][GAIN])
            if slot is not None:
                await self.tap(KNOB_KIND_IN, KNOB_GROUP, slot)
        elif section == EQ_SECTION and addr_b in BAND_BY_SHAPE_BUTTON:   # shape = the In tap under the band's Freq slot
            await self.ensure_page(section)
            slot = self.find_slot(section, EQ_KNOBS[BAND_BY_SHAPE_BUTTON[addr_b]][FREQ])
            if slot is not None:
                await self.tap(KNOB_KIND_IN, KNOB_GROUP, slot)
        elif addr_b == SECTION_BYPASS:
            await self.ensure_page(section)
            await self.tap(KNOB_KIND_IN, TITLE_GROUP, 0)

    async def tap(self, kind: int, group: int, idx: int) -> None:
        for pressed in (1, 0):
            await self.send(knob_msg(kind, group, idx, pressed))

    async def fix_q_mode(self, addr_b: int, slot: int) -> bool:
        """Lo/Hi Mid share one slot for Freq and Q; flip it with the per-knob Select to match the touched knob."""
        band, role = self.eq_target(addr_b)
        want_q, is_q = role == "q", self.labels.get(slot, "").endswith(" q")
        if band in TOGGLE_Q_BANDS and role in ("q", "freq") and want_q != is_q:
            for pressed in (1, 0):
                await self.send(knob_msg(KNOB_KIND_SELECT, KNOB_GROUP, slot, pressed))
            await asyncio.sleep(LABEL_WAIT_S)
            return True
        return False

    async def turn(self, section: int, addr_b: int, delta: int) -> None:
        slot = self.touched.get((section, addr_b))
        if slot is None:
            return
        step = delta * ENCODER_STEP * (abs(delta) if ENCODER_ACCEL else 1)
        target = max(0, min(KNOB_MAX, self.positions.get(slot, KNOB_MAX // 2) + step))
        self.positions[slot] = target
        self.sent_at.setdefault(slot, time.monotonic())
        await self.send(knob_msg(KNOB_KIND_VALUE, KNOB_GROUP, slot, target))
        self.ring(section, addr_b, ring_bit(target))
