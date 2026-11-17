"""D-Command codec/state regression tests. Inline vectors come from captures cited in
docs/protocol-dcommand.md; the replay test runs only when captures/ is present."""

from __future__ import annotations

import glob
import unittest
from pathlib import Path

from bridge.constants import TYPE_CLAIM, TYPE_DATA, TYPE_METER
from bridge.dcmd import codec
from bridge.dcmd.state import UnitState
from bridge.dcmd.surface import EncoderTurn, FaderMove, Switch, decode_events, is_touch

HOST = bytes.fromhex("02000000000a")
UNIT = bytes.fromhex("00a07e000002")
CAPTURES = sorted(glob.glob(str(Path(__file__).parent.parent / "captures" / "dcmd__*.pcap")))


def unit_frame(body_hex: str, seq: int = 1) -> bytes:
    body = bytes.fromhex(body_hex)
    return codec.frame(HOST, UNIT, codec.encode(TYPE_DATA, seq, body, len(codec.records(body))))


class Encode(unittest.TestCase):
    def test_claim_matches_capture(self):            # S3: 0xE2 claim, seq 1
        self.assertEqual(codec.encode(TYPE_CLAIM, 1).hex(), "0010000000000001000000000000e200")

    def test_keepalive_matches_capture(self):        # S4: empty data message
        self.assertEqual(codec.encode(TYPE_DATA, 0x17AA).hex(), "00100000000017aa0000000000000000")

    def test_blank_meter_frame_checksum(self):       # S9: 276-byte frame, checksum 0x0087
        msg = codec.encode(TYPE_METER, 1, codec.meter_body({}), 1)
        self.assertEqual((len(msg), msg[2:4].hex()), (276, "0087"))

    def test_records(self):
        self.assertEqual(codec.motor(0, 772).hex(), "0306000000c1")          # S6 unity
        self.assertEqual(codec.led(0, 0x45, True).hex(), "0005004501")       # S8 mute LED
        self.assertEqual(codec.text(0x1F, 0x20, "241025").hex(), "050b1f2001323431303235")   # S1
        self.assertEqual(codec.ring(0x1A, 0x29, 23).hex(), "04081a2900800000")              # S2

    def test_counter_matches_pro_tools(self):      # meters capture: PT's own counter writes while playing
        self.assertEqual(codec.counter("0:00.121").hex(), "020d1400143" "06d307e7e7e0000")
        self.assertEqual(codec.counter("0:01.017").hex(), "020d14001470307e307e7e0000")
        self.assertEqual(codec.counter("11| 1| 000")[4], 0x18)      # dots after the bar and the beat (webcam)

    def test_batch_respects_limit(self):
        recs = [codec.text(i % 8, 7, "abcdef") for i in range(60)]
        groups = codec.batch(recs, 300)
        self.assertEqual(sum(map(len, groups)), 60)
        self.assertTrue(all(16 + sum(map(len, g)) <= 300 for g in groups))


class Decode(unittest.TestCase):
    def test_rejects_bad_checksum(self):
        raw = bytearray(unit_frame("0005004501"))
        raw[-1] ^= 1
        self.assertIsNone(codec.decode(bytes(raw)))

    def test_input_events(self):
        events = decode_events("F", codec.decode(unit_frame("0106000003ff")))
        self.assertEqual(events, [FaderMove("F", 0, 1023)])                  # S7 top stop
        self.assertEqual(decode_events("M", codec.decode(unit_frame("02051a2941"))),
                         [EncoderTurn("M", 0x1A, 0x29, 1)])                  # S2 +1
        self.assertEqual(decode_events("F", codec.decode(unit_frame("0005004501"))),
                         [Switch("F", 0, 0x45, True)])                       # S8 mute press

    def test_touch_classification(self):
        self.assertTrue(is_touch(Switch("F", 3, 0x00, True)))      # fader touch
        self.assertTrue(is_touch(Switch("F", 3, 0x0D, True)))      # strip knob touch
        self.assertTrue(is_touch(Switch("M", 0x1A, 0x29, True)))   # EQ knob touch
        self.assertFalse(is_touch(Switch("F", 0, 0x45, True)))     # mute button


class State(unittest.TestCase):
    def test_only_changes_are_queued(self):
        st = UnitState()
        st.set_fader(0, 772)
        st.set_fader(0, 772)
        st.set_led(0, 0x45, True)
        self.assertEqual(len(st.take_pending()), 2)
        st.set_led(0, 0x45, True)
        self.assertEqual(st.take_pending(), [])

    def test_redraw_repaints_everything(self):
        st = UnitState()
        st.set_text(0, 7, "Audio1")
        st.set_ring(0, 0x0D, 24)
        st.take_pending()
        self.assertEqual(len(st.redraw()), 2)


@unittest.skipUnless(CAPTURES, "captures/ not present")
class CaptureReplay(unittest.TestCase):
    def test_host_messages_reencode_exactly(self):
        import dpkt
        count = 0
        for path in CAPTURES:
            with open(path, "rb") as f:
                for _, buf in dpkt.pcap.UniversalReader(f):
                    if buf[12:14] == b"\x81\x00":
                        buf = buf[:12] + buf[16:]
                    msg = codec.decode(buf)
                    if msg and msg.src == HOST:
                        again = codec.encode(msg.type, msg.seq, msg.body, msg.count, msg.ack)
                        self.assertEqual(again, buf[14:14 + len(again)])
                        count += 1
        self.assertGreater(count, 0)


class WorkerStates(unittest.TestCase):
    def test_absent_unit_keeps_latest_state_without_queueing(self):
        from bridge.dcmd.worker import ConsoleWorker
        worker = ConsoleWorker(("D-CMD-F",), lambda event: None)
        for position in range(1000):
            worker.command("D-CMD-F", lambda st, p=position: st.set_fader(0, p))
        while not worker.commands.empty():                  # what serve() does each loop
            name, fn = worker.commands.get_nowait()
            fn(worker.states[name])
        worker.states["D-CMD-F"].pending.clear()            # unit absent
        self.assertEqual(worker.states["D-CMD-F"].faders[0], 999)
        self.assertEqual(worker.states["D-CMD-F"].pending, [])


if __name__ == "__main__":
    unittest.main()
