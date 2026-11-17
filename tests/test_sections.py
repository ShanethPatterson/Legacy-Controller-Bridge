"""EQ/DYN sections: label-matched knob slots, In / shape / Bypass taps and their LEDs (all verified on the console
2026-11-16). The EuControl page is preset so no page switch (and its label wait) happens."""

from __future__ import annotations

import asyncio
import struct
import unittest

from bridge.constants import (
    DYN_SECTION, EQ_IN_BUTTONS, EQ_KNOBS, EQ_MODE_BUTTONS, EQ_SECTION, KNOB_GROUP, KNOB_KIND_IN, PAGE_DYNAMICS, PAGE_EQ,
    SECTION_BYPASS, TITLE_GROUP,
)
from bridge.sections import Sections

EQ_LABELS = ["lo freq", "lo gain", "lo mid freq", "lo mid gain", "hi mid freq", "hi mid gain", "hi freq", "hi gain"]
DYN_LABELS = ["c release time", "c attack time", "c ratio", "c threshold", "x release time", "x attack time", "",
              "x threshold"]     # bx_console labels from bridge run 50


class SectionsCase(unittest.TestCase):
    def setUp(self) -> None:
        self.sent: list[bytes] = []
        self.leds: dict[tuple[int, int], bool] = {}

        async def send(msg: bytes) -> None:
            self.sent.append(msg)

        self.sections = Sections(send, lambda *_: None, lambda *_: None,
                                 lambda section, b, lit: self.leds.__setitem__((section, b), lit))
        self.sections.channel_mode = True

    def on_page(self, page: int, labels: list[str]) -> None:
        self.sections.page = page
        self.sections.labels = dict(enumerate(labels))

    def taps(self) -> list[tuple[int, int, int, int]]:
        """(kind, group, idx, value) of every 8d message sent."""
        return [(m[1], m[2], m[3], struct.unpack_from("!i", m, 16)[0]) for m in self.sent]

    def press(self, section: int, addr_b: int) -> None:
        asyncio.run(self.sections.press(section, addr_b))


class EqMatching(SectionsCase):
    def test_band_knobs_find_their_slots(self):
        self.on_page(PAGE_EQ, EQ_LABELS)
        expect = {"LF": (0, 1), "LMF": (2, 3), "HMF": (4, 5), "HF": (6, 7)}     # (freq slot, gain slot)
        for band, (freq, gain) in expect.items():
            _, freq_b, gain_b = EQ_KNOBS[band]
            self.assertEqual(self.sections.find_slot(EQ_SECTION, freq_b), freq, band)
            self.assertEqual(self.sections.find_slot(EQ_SECTION, gain_b), gain, band)

    def test_lo_does_not_match_lo_mid(self):
        self.on_page(PAGE_EQ, EQ_LABELS)
        self.assertEqual(self.sections.find_slot(EQ_SECTION, EQ_KNOBS["LF"][1]), 0)   # not "lo mid freq" (slot 2)


class Switches(SectionsCase):
    def test_band_in_taps_under_gain_slot(self):              # E11: LF In = 8d 09 00 01
        self.on_page(PAGE_EQ, EQ_LABELS)
        self.press(EQ_SECTION, EQ_IN_BUTTONS["LF"])
        self.assertEqual(self.taps(), [(KNOB_KIND_IN, KNOB_GROUP, 1, 1), (KNOB_KIND_IN, KNOB_GROUP, 1, 0)])

    def test_shape_taps_under_freq_slot(self):                # batch C: LF shape = 8d 09 00 00, HF = 8d 09 00 06
        self.on_page(PAGE_EQ, EQ_LABELS)
        self.press(EQ_SECTION, EQ_MODE_BUTTONS["HF"])
        self.assertEqual(self.taps()[0], (KNOB_KIND_IN, KNOB_GROUP, 6, 1))

    def test_bypass_taps_page_in(self):                       # E11: 8d 09 06 00
        self.on_page(PAGE_DYNAMICS, DYN_LABELS)
        self.press(DYN_SECTION, SECTION_BYPASS)
        self.assertEqual(self.taps()[0], (KNOB_KIND_IN, TITLE_GROUP, 0, 1))


class InLeds(SectionsCase):
    def test_band_in_led_follows_eucon(self):
        self.on_page(PAGE_EQ, EQ_LABELS)
        self.sections.on_knob(KNOB_KIND_IN, KNOB_GROUP, 3, 1)  # LMF gain slot
        self.assertTrue(self.leds[(EQ_SECTION, EQ_IN_BUTTONS["LMF"])])

    def test_bypass_lit_when_section_out(self):
        self.sections.on_knob(KNOB_KIND_IN, TITLE_GROUP, PAGE_EQ, 0)
        self.assertTrue(self.leds[(EQ_SECTION, SECTION_BYPASS)])
        self.sections.on_knob(KNOB_KIND_IN, TITLE_GROUP, PAGE_DYNAMICS, 1)
        self.assertFalse(self.leds[(DYN_SECTION, SECTION_BYPASS)])


if __name__ == "__main__":
    unittest.main()
