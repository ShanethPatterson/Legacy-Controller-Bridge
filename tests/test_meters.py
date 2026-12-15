"""EUCON meter containers -> D-Command meter bitmasks."""

import unittest

from bridge.meters import gr_bits, level_bits, parse_clips, parse_container, section_gr_bits, section_output_bits


def segments(bits: int) -> int:
    return bin(bits & 0x7FFF_FFFF).count("1")


class Levels(unittest.TestCase):
    def test_measured_point(self):                     # sig gen -20 dB -> byte 171 -> 10 segments (PT showed 10)
        self.assertEqual(segments(level_bits(171)), 10)

    def test_zero_dbfs_fills_below_clip(self):         # byte 255 = 0 dB: every segment, Clip stays off
        self.assertEqual(level_bits(255), 0x7FFF_FFFF)

    def test_silence_and_clip(self):
        self.assertEqual(level_bits(0), 0)
        self.assertEqual(level_bits(255, clip=True), 0xFFFF_FFFF)


class GainReduction(unittest.TestCase):
    def test_draws_top_down(self):
        self.assertEqual(gr_bits(255), 0)
        self.assertEqual(gr_bits(242), 0x7000_0000)
        self.assertEqual(gr_bits(152), 0x7FFF_FC00)   # 20 dB: down to where -20 dBFS ends
        self.assertEqual(gr_bits(203), 0x7FF8_0000)   # 10 dB reads -10 on the printed scale


class SectionMeters(unittest.TestCase):                 # PT-driven capture 16:11-16:14
    def test_output_matches_pro_tools(self):
        self.assertEqual(section_output_bits(171), 0x03)    # sig gen -20 dB
        self.assertEqual(section_output_bits(255), 0x7F)    # 0 dB: all but the 0 LED
        self.assertEqual(section_output_bits(0), 0)

    def test_gain_reduction_top_down(self):
        self.assertEqual(section_gr_bits(None), 0)          # no dynamics plug-in
        self.assertEqual(section_gr_bits(255), 0x8000_0000)  # active, no reduction: the 0 LED
        self.assertEqual(section_gr_bits(255 - round(18 * 5.15)), 0xFE00_0000)   # 18 dB: all but -20


class Container(unittest.TestCase):
    def test_mono_stereo_and_gr_records(self):        # record shapes from the bridge dump (13:40)
        mono = bytes.fromhex("10010000" "00000007" "0800300f" "fffff830" "00ababab")
        stereo = bytes.fromhex("10020000" "00000008" "1000300f" "fffff830" "005f7861" "00668173")
        gr = bytes.fromhex("10030000" "10000007" "18000001" "80000000" "00000098" "000000e8" "000000e8")
        msg = bytes.fromhex("9a01000000000000") + mono + stereo + gr
        self.assertEqual(list(parse_container(msg)),
                         [("left", 7, 0xab), ("left", 8, 0x5f), ("right", 8, 0x66), ("gr", 7, 152)])

    def test_clip_flag_from_level_stream(self):       # E6: ch1 -20 dB -> 0x55; bit 7 = clip
        msg = bytes.fromhex("95000000" "00000014" "00000002" "55010000" "d5020000")
        self.assertEqual(list(parse_clips(msg)), [("clip", 1, 0), ("clip", 2, 1)])


class CompactRange(unittest.TestCase):
    def test_level_stays_green_gr_stays_yellow(self):
        from bridge.constants import GR_TOP_BIT, GR_UNITS_PER_DB, GR_UNITY, METER_CLIP_BIT, METER_GREEN_SEGMENTS
        from bridge.meters import gr_bits, level_bits
        full_scale = level_bits(0xFF, compact=True)
        self.assertEqual(full_scale.bit_length(), METER_GREEN_SEGMENTS)              # 0 dBFS tops the green zone
        self.assertTrue(level_bits(0xFF, clip=True, compact=True) >> METER_CLIP_BIT)  # clip still lights
        deepest = gr_bits(GR_UNITY - 40 * GR_UNITS_PER_DB, compact=True)
        self.assertEqual(bin(deepest).count("1"), 8)
        self.assertTrue(deepest >> (GR_TOP_BIT - 7) & 1 and not deepest >> (GR_TOP_BIT - 8) & 1)


if __name__ == "__main__":
    unittest.main()
