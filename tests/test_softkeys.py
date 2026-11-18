"""EuControl soft-key messages as captured (docs/protocol-eucon.md S1, S2) parsed into the label/light store."""

from __future__ import annotations

import asyncio
import unittest

from bridge.eucon import handshake
from bridge.eucon.server import Surface

SAVE_LABEL = bytes.fromhex("80030b00000000100000000453617665")             # S1 11:04:49.66: "Save" at 03/0b
SAVE_LIT, SAVE_OFF = bytes.fromhex("00030b0700000000"), bytes.fromhex("00030b0700000001")
GRID_PAGE_0 = bytes.fromhex("00021a0000000000")
GRID_CLIP_GAIN = bytes.fromhex("8f020500" "00000000" + "00" * 12 + "00000026" "0000000a") + b"CLIP\r\nGAIN"
GRID_OTHER_PAGE = bytes.fromhex("8f020500" "00000005" + "00" * 12 + "00000026" "00000004") + b"MENU"


class SoftKeyMessages(unittest.TestCase):
    def feed(self, *msgs: bytes) -> Surface:
        surface = Surface(handshake.synthesized())
        for msg in msgs:
            asyncio.run(surface._on_message(msg, None, None))
        return surface

    def test_label_and_inverted_light(self):
        keys = self.feed(SAVE_LABEL, SAVE_LIT).softkeys
        self.assertEqual((keys.find("save"), keys.lit("Save")), ((3, 0x0B), True))
        self.assertFalse(self.feed(SAVE_LABEL, SAVE_OFF).softkeys.lit("Save"))

    def test_grid_labels_only_from_the_page_shown(self):
        keys = self.feed(GRID_PAGE_0, GRID_CLIP_GAIN, GRID_OTHER_PAGE).softkeys
        self.assertEqual((keys.find("clip gain"), keys.find("MENU")), ((2, 5), None))


if __name__ == "__main__":
    unittest.main()
