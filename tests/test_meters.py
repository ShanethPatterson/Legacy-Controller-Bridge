"""EUCON meter containers -> D-Command meter bitmasks."""

import struct
import unittest

from bridge.meters import gr_bits, level_bits, parse_container, parse_levels


def segments(bits: int) -> int:
    return bin(bits & 0x7FFF_FFFF).count("1")


class Levels(unittest.TestCase):
    def test_measured_point(self):                     # sig gen -20 dB -> byte 85 -> 10 segments (PT showed 10)
        self.assertEqual(segments(level_bits(85)), 10)

    def test_zero_dbfs_fills_below_clip(self):         # byte 127 = 0 dB: every segment, Clip stays off
        self.assertEqual(level_bits(127), 0x7FFF_FFFF)

    def test_silence_and_clip_flag(self):
        self.assertEqual(level_bits(0), 0)
        self.assertEqual(level_bits(0x80 | 127), 0xFFFF_FFFF)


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
        self.assertEqual(list(parse_levels(msg)), [("level", 1, 0x55), ("level", 2, 0)])


if __name__ == "__main__":
    unittest.main()
