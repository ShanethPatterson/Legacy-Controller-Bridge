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
        self.assertTrue(set(mapping.DEFAULT_MAPPING.values()) <= set(mapping.ACTIONS))

    def test_override_and_unassign(self):
        m = mapping.load(write({"1f/00": "transport.play", "18/06": "none"}))
        self.assertEqual(m[(0x1F, 0x00)], "transport.play")
        self.assertNotIn((0x18, 0x06), m)

    def test_unknown_action_and_bad_address_are_named(self):
        with self.assertRaisesRegex(ValueError, "unknown action 'fly'"):
            mapping.load(write({"18/06": "fly"}))
        with self.assertRaisesRegex(ValueError, "bad switch address 'x'"):
            mapping.load(write({"x": "transport.play"}))

    def test_dump_round_trips(self):
        path = write(json.loads(mapping.dump(mapping.DEFAULT_MAPPING))["main_unit"])
        self.assertEqual(mapping.load(path), mapping.DEFAULT_MAPPING)


if __name__ == "__main__":
    unittest.main()
