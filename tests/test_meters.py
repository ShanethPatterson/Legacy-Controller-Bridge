"""EUCON meter containers -> D-Command meter bitmasks."""

import struct
import unittest

from bridge.meters import gr_bits, level_bits, parse_container, parse_levels


def segments(bits: int) -> int:
    return bin(bits & 0x7FFF_FFFF).count("1")


class Levels(unittest.TestCase):
    def test_matches_measured_segments(self):          # docs/protocol-dcommand.md "Meters": sig-gen runs
        for db, lit in {-40: 3, -20: 10, -16: 13, -6: 23}.items():
            self.assertEqual(segments(level_bits(db * 100)), lit, db)

    def test_silence_and_clip(self):
        self.assertEqual(level_bits(-14400), 0)
        self.assertTrue(level_bits(50) >> 31)


class GainReduction(unittest.TestCase):
    def test_draws_top_down(self):
        self.assertEqual(gr_bits(255), 0)
        self.assertEqual(gr_bits(242), 0x7000_0000)
        self.assertEqual(gr_bits(152), 0x7FFF_F800)


class Container(unittest.TestCase):
    def test_level_and_gr_records(self):
        level = bytes([0x10, 0x01, 0, 0]) + struct.pack("!I4si4s", 7, bytes.fromhex("0800300f"), -2000, bytes(4))
        gr = bytes([0x10, 0x03, 0, 0]) + struct.pack("!I4siII", 0x1000_0007, bytes.fromhex("0800300f"), 0, 152, 0)
        msg = bytes.fromhex("9a01000000000000") + level + gr
        self.assertEqual(list(parse_container(msg)), [("gr", 7, 152)])

    def test_live_level_stream(self):                 # E6: ch1 sig gen -20 dB -> 0x55
        msg = bytes.fromhex("95000000" "00000014" "00000002" "55010000" "00020000")
        self.assertEqual(list(parse_levels(msg)), [("level", 1, -2000), ("level", 2, -14400)])


if __name__ == "__main__":
    unittest.main()
