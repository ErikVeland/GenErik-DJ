from base64 import b64decode, b64encode
from struct import pack
import unittest

from prepare_serato_loop_probe import SeratoLoopProbeError, edit_saved_loop


VERSION = b"\x01\x01"
LEGACY_HEADER = b"\x02\x05" + pack(">I", 14)
EMPTY_SLOT = b"\x7f" * 10 + b"\x00" + b"\x7f" * 5 + bytes(4) + b"\x03\x00"


def record(kind, payload):
    return kind + b"\0" + pack(">I", len(payload)) + payload


def loop(slot, start=400, end=3000, locked=False, name="First"):
    return (pack(">BBII", 0, slot, start, end) + b"\xff\xff\xff\xff" + bytes.fromhex("00445566")
            + bytes((0, locked)) + name.encode() + b"\0")


def marks(*records, short_tail=False):
    raw = VERSION + b"".join(records)
    if short_tail:
        assert len(raw) % 3 == 0
        text = b64encode(raw) + b"A"
    else:
        text = b64encode(raw + b"\0").rstrip(b"=")
    wrapped = b"\n".join(text[i:i + 72] for i in range(0, len(text), 72))
    return (VERSION + wrapped).ljust(470, b"\0")


def legacy_position(value):
    return pack(">BBBB", value >> 21, value >> 14 & 127, value >> 7 & 127, value & 127)


def legacy_loop(start=400, end=3000, locked=False):
    return (b"\0" + legacy_position(start) + b"\0" + legacy_position(end)
            + b"\0" + b"\x7f" * 5 + bytes.fromhex("011e5561") + bytes((3, locked)))


OTHER_RECORD = record(b"VENDOR", b"\x00\xff\x7f\x04")
FIRST_MARKER = record(b"LOOP", loop(0))
SECOND_MARKER = record(b"LOOP", loop(1, start=650, end=4000, locked=True, name="Second"))
BEAT_LOCK = record(b"BPMLOCK", b"\x01")
MODERN = marks(OTHER_RECORD, FIRST_MARKER, SECOND_MARKER, BEAT_LOCK)
LEGACY = (LEGACY_HEADER + EMPTY_SLOT * 5 + legacy_loop()
          + legacy_loop(650, 4000, True) + EMPTY_SLOT * 7 + bytes.fromhex("007f7f7f"))


def decoded_tag(tag):
    encoded = tag[2:].rstrip(b"\0").replace(b"\n", b"")
    return b64decode(encoded + b"=" * (-len(encoded) % 4), validate=True)


class SeratoLoopProbeTests(unittest.TestCase):
    def test_edits_the_named_loop_in_both_markers_and_preserves_other_records(self):
        modern, legacy = edit_saved_loop(
            MODERN, LEGACY, slot=0, start_ms=19701, end_ms=24020, locked=True, name="Écho repeat")
        expected = record(b"LOOP", loop(0, start=19701, end=24020, locked=True, name="Écho repeat"))
        self.assertEqual(decoded_tag(modern), VERSION + OTHER_RECORD + expected + SECOND_MARKER + BEAT_LOCK + b"\0")
        offset = len(LEGACY_HEADER) + 5 * len(EMPTY_SLOT)
        self.assertEqual(legacy, LEGACY[:offset] + legacy_loop(19701, 24020, True) + LEGACY[offset + 22:])

    def test_keeps_the_name_and_lock_state_if_the_edit_only_changes_bounds(self):
        modern, legacy = edit_saved_loop(MODERN, LEGACY, slot=1, start_ms=211, end_ms=1367)
        expected = record(b"LOOP", loop(1, start=211, end=1367, locked=True, name="Second"))
        self.assertEqual(decoded_tag(modern), VERSION + OTHER_RECORD + FIRST_MARKER + expected + BEAT_LOCK + b"\0")
        offset = len(LEGACY_HEADER) + 6 * len(EMPTY_SLOT)
        self.assertEqual(legacy[offset:offset + 22], legacy_loop(211, 1367, True))

    def test_changes_only_modern_marker_bytes_for_a_name_edit(self):
        modern, legacy = edit_saved_loop(MODERN, LEGACY, slot=0, start_ms=400, end_ms=3000, name="")
        self.assertIn(record(b"LOOP", loop(0, name="")), decoded_tag(modern))
        self.assertEqual(legacy, LEGACY)

    def test_reads_the_observed_short_outer_tail_and_keeps_a_noop_byte_exact(self):
        marker = record(b"LOOP", loop(0))
        filler = record(b"X", bytes(-(len(VERSION) + len(marker) + 6) % 3))
        shortened = marks(marker, filler, short_tail=True)
        self.assertEqual(edit_saved_loop(shortened, LEGACY, slot=0, start_ms=400, end_ms=3000), (shortened, LEGACY))
        edited, _ = edit_saved_loop(shortened, LEGACY, slot=0, start_ms=410, end_ms=3000)
        self.assertEqual(decoded_tag(edited), VERSION + record(b"LOOP", loop(0, start=410)) + filler + b"\0")

    def test_rejects_mismatched_duplicate_and_unoccupied_slots(self):
        inconsistent = marks(record(b"LOOP", loop(0, locked=True)))
        duplicate = marks(FIRST_MARKER, FIRST_MARKER)
        no_legacy_slot = marks(record(b"LOOP", loop(2)))
        for capture, slot in ((inconsistent, 0), (duplicate, 0), (no_legacy_slot, 2), (MODERN, 3)):
            with self.subTest(slot=slot), self.assertRaises(SeratoLoopProbeError):
                edit_saved_loop(capture, LEGACY, slot=slot, start_ms=20, end_ms=80)

    def test_rejects_malformed_layouts_and_values_outside_the_legacy_range(self):
        for modern, legacy in ((MODERN[:8], LEGACY), (MODERN, LEGACY[:-1]),
                               (marks(b"LOOP\0" + pack(">I", 100) + b"A"), LEGACY)):
            with self.subTest(modern_bytes=len(modern)), self.assertRaises(SeratoLoopProbeError):
                edit_saved_loop(modern, legacy, slot=0, start_ms=20, end_ms=80)
        for start, end, name in ((90, 80, None), (-1, 80, None), (20, 0x1000000, None), (20, 80, "A\0B")):
            with self.subTest(start=start, end=end, name=name), self.assertRaises(SeratoLoopProbeError):
                edit_saved_loop(MODERN, LEGACY, slot=0, start_ms=start, end_ms=end, name=name)


if __name__ == "__main__":
    unittest.main()
