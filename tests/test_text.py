"""6-character cell fitting for names and values."""

import unittest

from bridge.text import abbreviate, fit_value


class Names(unittest.TestCase):
    def test_matches_pro_tools_samples(self):          # S2: PT showed "Audi10" for "Audio10"
        self.assertEqual(abbreviate("Audio10"), "Audi10")
        self.assertEqual(abbreviate("Audio1"), "Audio1")


class Values(unittest.TestCase):
    def test_keeps_sign_and_decimal_point(self):
        cases = {"+4.5 dB": "+4.5dB", "-12.3 dB": "-12.3", "1.0k Hz": "1.0kHz", "200.0 Hz": "200Hz",
                 "0.40 s": "0.40s", "5.0:1": "5.0:1", "-60.0 dB": "-60dB"}
        for text, expected in cases.items():
            self.assertEqual(fit_value(text), expected, text)

    def test_always_fits(self):
        self.assertLessEqual(len(fit_value("-123.45 dB")), 6)


if __name__ == "__main__":
    unittest.main()
