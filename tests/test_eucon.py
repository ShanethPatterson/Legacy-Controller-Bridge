"""EUCON framing regression tests (docs/protocol-eucon.md "Framing"). Inline vectors are from E1–E9;
the replay test runs only when captures/ is present."""

from __future__ import annotations

import glob
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).parent.parent
sys.path.insert(0, str(ROOT / "analysis"))      # analysis/ modules import each other as scripts

from eucon import find_sync, iter_messages, message_length   # noqa: E402
from tcpstream import tcp_streams                            # noqa: E402
from bridge.eucon import script                              # noqa: E402

CAPTURES = sorted(glob.glob(str(ROOT / "captures" / "ipadctl__*.pcap")))

FADER = bytes.fromhex("82000003" "00000001" "00000009" "000002fb")              # E3: obj 1 fader = 763
CONNECTED = bytes.fromhex("80040000" "00000015" "00000009") + b"Connected"      # E1: string message
PAN_TEXT = bytes.fromhex("86000000" "00000001" "0000000b" "0000001c" "00000008") + b"  1.3 dB"  # E4
BOOL = bytes.fromhex("96000000" "00000005" "00000011" "00000001" "01")           # E3: header + 1 byte
HEARTBEAT = bytes.fromhex("03000000")
COUNTER = bytes.fromhex("0c03a035")                                             # Phase 4 dump: 4-byte 0x0c
FOCUS = bytes.fromhex("9900ff05000501000000" "0397")                             # fixed 12 B, not a container
X93 = bytes.fromhex("93000000" "0005c900" "00000002")                            # E2: 12 B
RECORD = bytes.fromhex("0003110100000001")


class Framing(unittest.TestCase):
    def test_sizes(self):
        for msg in (FADER, CONNECTED, PAN_TEXT, BOOL, HEARTBEAT):
            self.assertEqual(message_length(msg, 0), len(msg), msg[:4].hex())

    def test_back_to_back_stream(self):
        stream = FADER + CONNECTED + HEARTBEAT + PAN_TEXT + BOOL
        self.assertEqual([m for _, m in iter_messages(stream)], [FADER, CONNECTED, HEARTBEAT, PAN_TEXT, BOOL])

    def test_corrected_fixed_sizes(self):
        # Wrong sizes here once caused invisible 4-byte misalignments absorbed by 8-byte 0x00 records.
        stream = X93 + RECORD + COUNTER + FOCUS + RECORD + FADER
        self.assertEqual([m for _, m in iter_messages(stream)], [X93, RECORD, COUNTER, FOCUS, RECORD, FADER])

    def test_unknown_lead_stops_walk(self):
        self.assertEqual(len(list(iter_messages(FADER + b"\x7f\x00\x00\x00"))), 1)

    def test_sync_skips_partial_message(self):
        tail = PAN_TEXT[-5:]                     # mid-capture start inside a text message
        stream = tail + (FADER + CONNECTED) * 200
        self.assertEqual(find_sync(stream), len(tail))

    def test_sync_is_ambiguous_in_zero_bytes(self):
        # Known limitation: an 8-byte 0x00 record accepts any bytes, so a zero-heavy partial
        # message can yield a false boundary. Live code never needs sync (it sees the SYN).
        stream = FADER[5:] + (FADER + CONNECTED) * 200
        self.assertNotEqual(find_sync(stream), len(FADER) - 5)


@unittest.skipUnless(CAPTURES, "captures/ not present")
class CaptureReplay(unittest.TestCase):
    def test_every_stream_frames_to_the_end(self):
        checked = 0
        for path in CAPTURES:
            for st in tcp_streams(path):
                if len(st.data) < 500:
                    continue
                start = 0 if st.from_syn else find_sync(st.data)
                self.assertIsNotNone(start, f"{path} {st.label}")
                end = start
                for offset, msg in iter_messages(st.data, start):
                    end = offset + len(msg)
                self.assertEqual(end, len(st.data), f"{Path(path).name} {st.label} stuck at {end}")
                checked += 1
        self.assertGreater(checked, 0)


REPLAY_CAPTURE = ROOT / "captures" / "ipadctl__app_connect__pt_front_29trk_fader_view__fader1_move.pcap"


@unittest.skipUnless(REPLAY_CAPTURE.exists(), "replay capture not present")
class ReplayScript(unittest.TestCase):
    def test_no_stale_object_messages_replayed(self):            # subscriptions name the recording's object ids
        sc = script.load(REPLAY_CAPTURE)
        self.assertFalse([m for m in sc.init + sc.tail if m[0] == 0x82])

    def test_drop_groups_remove_only_their_lead(self):
        full = script.load(REPLAY_CAPTURE)
        dropped = script.load(REPLAY_CAPTURE, drop_groups=frozenset({"slots"}))
        self.assertFalse([m for m in dropped.init + dropped.tail if m[0] == 0x88])
        self.assertEqual([m for m in full.init + full.tail if m[0] != 0x88], dropped.init + dropped.tail)



class SynthesizedHandshake(unittest.TestCase):
    def test_reply_is_80_bytes_and_personalizes(self):
        from bridge.constants import BRIDGE_LMAC
        from bridge.eucon import handshake
        sc = handshake.synthesized()
        self.assertEqual((len(sc.reply), sc.tail), (80, []))
        self.assertTrue(all(m[0] == 0x00 and len(m) == 8 for m in sc.init))
        mine = script.personalize(sc, BRIDGE_LMAC, bytes([192, 168, 1, 2]))
        self.assertEqual(mine.reply[16:22], BRIDGE_LMAC)
        self.assertEqual(mine.reply[24:28], bytes([192, 168, 1, 2]))

    @unittest.skipUnless(REPLAY_CAPTURE.exists(), "replay capture not present")
    def test_template_is_the_captured_reply(self):
        from bridge.eucon import handshake
        self.assertEqual(handshake.REPLY_TEMPLATE, script.load(REPLAY_CAPTURE).reply)


class DumpFailure(unittest.TestCase):
    def test_disk_full_stops_the_dump_not_the_connection(self):
        from bridge.eucon import handshake
        from bridge.eucon.server import Surface

        class FullDisk:
            def write(self, chunk): raise OSError(28, "No space left on device")

        surface = Surface(handshake.synthesized())
        surface.dump = FullDisk()
        with self.assertLogs("bridge.eucon.server", "ERROR"):
            surface.write_dump(b"\x00")
        self.assertIsNone(surface.dump)


if __name__ == "__main__":
    unittest.main()

