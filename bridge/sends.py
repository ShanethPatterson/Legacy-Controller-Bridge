"""Sends on faders: one track's sends a–h (EuControl's Sends page for the focused track, E10/S2) on the eight faders at
one end of the surface, names on their displays and the Custom Fader LEDs lit while it lasts."""

from __future__ import annotations

from typing import TYPE_CHECKING

from bridge.constants import (
    CONTROL_FLAGS_TAP, CUSTOM_FADER_LEDS, KNOB_GROUP, KNOB_KIND_TOUCH, KNOB_KIND_VALUE, KNOB_SLOTS, NAME_CELL,
    PAGE_SENDS, PARAM_SELECT, SELECT_TAP_VALUE,
)
from bridge.sections import knob_msg
from bridge.taper import dcmd_to_send, send_to_dcmd
from bridge.text import abbreviate

if TYPE_CHECKING:
    from bridge.bridge import Bridge
    from bridge.hardware import Strip


class Sends:
    def __init__(self, bridge: Bridge):
        self.bridge = bridge
        self.obj: int | None = None              # the track whose sends are on the faders

    def strips(self) -> list[Strip]:
        strips = self.bridge.hw.strips if self.obj is not None else []
        return strips[-KNOB_SLOTS:] if self.bridge.prefs.get("sends_align", "right") == "right" else strips[:KNOB_SLOTS]

    def slot(self, unit: str, strip: int) -> int | None:
        strips = self.strips()
        return strips.index((unit, strip)) if (unit, strip) in strips else None

    async def toggle(self, obj: int) -> None:
        bridge = self.bridge
        if self.obj == obj:
            self.obj = None
            bridge.sections.page = None
            bridge.loop.create_task(bridge.sections.prime())        # EQ/DYN take the knob page back
        else:
            if bridge.focus_obj != obj:                              # the Sends page shows the focused track
                await bridge.surface.send_control(obj, PARAM_SELECT, SELECT_TAP_VALUE[PARAM_SELECT],
                                                  CONTROL_FLAGS_TAP[PARAM_SELECT])
            self.obj = obj
            await bridge.sections.show(PAGE_SENDS)
        on = self.obj is not None
        bridge.command(bridge.hw.main, lambda st: [st.set_led(a, b, on) for a, b in CUSTOM_FADER_LEDS])
        bridge.strips.paint_all()

    def paint(self, unit: str, strip: int, slot: int) -> None:
        sections, bridge = self.bridge.sections, self.bridge
        name = abbreviate(sections.names.get(slot, ""))
        position = sections.positions.get(slot)
        def draw(st) -> None:
            st.set_text(strip, NAME_CELL, name)
            if position is not None and (unit, strip) not in bridge.touched:
                st.set_fader(strip, send_to_dcmd(position))
            st.set_meter(strip, (0, 0, 0, 0))
        bridge.command(unit, draw)

    def on_update(self, slot: int) -> None:
        strips = self.strips()
        if slot < len(strips):
            self.paint(*strips[slot], slot)

    async def touch(self, slot: int, pressed: bool) -> None:
        await self.bridge.surface_send(knob_msg(KNOB_KIND_TOUCH, KNOB_GROUP, slot, int(pressed)))

    async def move(self, slot: int, position: int) -> None:
        if self.bridge.sections.page != PAGE_SENDS:                  # an EQ/DYN touch took the knob page meanwhile
            await self.bridge.sections.show(PAGE_SENDS)
        value = dcmd_to_send(position)
        self.bridge.sections.positions[slot] = value
        await self.bridge.surface_send(knob_msg(KNOB_KIND_VALUE, KNOB_GROUP, slot, value))
