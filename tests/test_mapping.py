"""Main-unit switch mapping file: defaults, overrides, validation."""

import json
import tempfile
import unittest
from pathlib import Path

from bridge import mapping


def write(entries: dict) -> Path:
    f = tempfile.NamedTemporaryFile("w", suffix=".json", delete=False)
    json.dump({"main_unit": entries}, f)
    f.close()
    return Path(f.name)


class Mapping(unittest.TestCase):
    def test_defaults_cover_surveyed_switches(self):
        self.assertEqual(mapping.DEFAULT_MAPPING[(0x18, 0x06)], "transport.play")
        self.assertEqual(mapping.DEFAULT_MAPPING[(0x10, 0x2E)], "solo_clear")
        self.assertTrue(all(mapping.is_action(a) for a in mapping.DEFAULT_MAPPING.values()))
        self.assertEqual(mapping.DEFAULT_MAPPING[(0x1F, 0x01)], "softkey.02.01")      # EuControl Save position
        self.assertEqual(mapping.DEFAULT_MAPPING[(0x1F, 0x18)], "softkey.03.00")      # Func 1 = Memory Location 1

    def test_override_and_unassign(self):
        m = mapping.load(write({"1f/00": "transport.play", "18/06": "none"}))
        self.assertEqual(m[(0x1F, 0x00)], "transport.play")
        self.assertNotIn((0x18, 0x06), m)

    def test_unknown_action_and_bad_address_are_named(self):
        with self.assertRaisesRegex(ValueError, "unknown action 'fly'"):
            mapping.load(write({"18/06": "fly"}))
        with self.assertRaisesRegex(ValueError, "bad main_unit switch 'x'"):
            mapping.load(write({"x": "transport.play"}))

    def test_gestures(self):
        path = write({"18/06": {"press": "transport.play", "double": "transport.stop", "hold": "none"},
                      "1f/00": "solo_clear"})
        self.assertEqual(mapping.load(path)[(0x18, 0x06)], "transport.play")
        self.assertEqual(mapping.load_gestures(path), {(0x18, 0x06): {"double": "transport.stop"}})
        with self.assertRaisesRegex(ValueError, "unknown gesture 'triple'"):
            mapping.load(write({"18/06": {"triple": "transport.play"}}))

    def test_softkey_actions(self):
        self.assertEqual(mapping.parse_softkey("softkey.02.0e"), (2, 0x0E))
        self.assertIsNone(mapping.parse_softkey("softkey.zz"))
        self.assertEqual(mapping.load(write({"18/06": "softkey.02.0f"}))[(0x18, 0x06)], "softkey.02.0f")
        with self.assertRaisesRegex(ValueError, "unknown action"):
            mapping.load(write({"18/06": "softkey.2"}))

    def test_prefs(self):
        f = tempfile.NamedTemporaryFile("w", suffix=".json", delete=False)
        json.dump({"prefs": {"bank_align": "right"}}, f)
        f.close()
        self.assertEqual(mapping.load_prefs(f.name)["bank_align"], "right")
        self.assertEqual(mapping.load_prefs(None)["bank_align"], "left")
        g = tempfile.NamedTemporaryFile("w", suffix=".json", delete=False)
        json.dump({"prefs": {"bank_align": "middle"}}, g)
        g.close()
        with self.assertRaisesRegex(ValueError, "bad preference"):
            mapping.load_prefs(g.name)

    def test_dump_round_trips(self):
        f = tempfile.NamedTemporaryFile("w", suffix=".json", delete=False)
        f.write(mapping.dump())
        f.close()
        self.assertEqual(mapping.load_profile(f.name), mapping.Profile())

    def test_strip_template(self):
        f = tempfile.NamedTemporaryFile("w", suffix=".json", delete=False)
        json.dump({"strip": {"43": {"press": "track.select", "double": "track.mute"}, "45": "none"}}, f)
        f.close()
        profile = mapping.load_profile(f.name)
        self.assertNotIn(0x45, profile.strip)
        self.assertEqual(profile.strip[0x43], "track.select")
        self.assertEqual(profile.strip_gestures[0x43], {"double": "track.mute", "instant": True})   # default instant kept
        self.assertEqual(profile.strip_gestures[0x22], {"double": "track.sends_on_faders", "instant": True})


if __name__ == "__main__":
    unittest.main()
