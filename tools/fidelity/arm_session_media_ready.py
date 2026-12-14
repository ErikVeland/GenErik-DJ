"""Measure TDJ1's parked position at voice attachment and ordinary first Play."""

from itertools import product
import json
from pathlib import Path
import sys

from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_R0, UC_ARM_REG_R5, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, deck, get, pair, put, root, stack, voice
from arm_saved_loop_keylock import ORIGIN
from arm_scratch_release_cache import CLOCK, TAG, words
from arm_session_play import SessionPlay
from arm_session_snapshot import ClipFixture, LOADED_DECK_ID, replay
from compare_key_lock import ArchiveStretch, RATE, float_word


class ReadySessionPlay(SessionPlay):
    def bridge(self, cpu, address, size, data):
        if address in (0x176C00, 0x176368):
            return
        if address == 0x33164A and cpu.reg_read(UC_ARM_REG_R0) == voice + 0xBC:
            return
        super().bridge(cpu, address, size, data)

    def measure(self, settings, loaded, anchor, locked, synced):
        block = 128
        self.prepare(1, locked, synced, False, block, ORIGIN)
        arm.mem_write(deck + 0xC, settings)
        put(deck + 8, LOADED_DECK_ID)
        table = root + 0x3000
        put(root + 0x7F4, table, table + 4)
        put(table, table + 4)
        put(table + 4, deck)
        put(root + 0x804, 20 * beat, 0)
        clock = root + 0xA98
        put(clock, *get(CLOCK, 5))
        put(clock + 0x24, *words(ORIGIN))
        put(voice + 0xC4, float_word(120))
        put(voice + 0x160, *words(anchor))
        put(deck + 0x3C, *words(loaded["parked_beat"]), *words(loaded["parked_time"]))
        fresh = loaded["route"] == "construct"
        arm.mem_write(deck + 0x138, bytes([fresh]))
        for offset in (0x4C, 0x100, 0x10C):
            arm.mem_write(voice + offset, b"\0")
        for index in (0, 1):
            for chunk in range(4):
                self.cache_block(index, chunk, 1, TAG)

        # Begin at the pending-position check after the decoded voice has been registered.
        arm.reg_write(UC_ARM_REG_R5, deck)
        arm.reg_write(UC_ARM_REG_SP, stack)
        arm.emu_start(0x17E839, 0x17E868, count=10000)
        assert arm.reg_read(UC_ARM_REG_PC) == 0x17E868
        assert arm.mem_read(deck + 0x138, 1) == b"\0"
        marker = pair(*get(deck + 0x3C, 2))
        assert pair(*get(deck + 0x44, 2)) == loaded["parked_time"]
        expected_marker = int(0.5 - anchor * beat / 5_000_000) if fresh else loaded["parked_beat"]
        assert marker == expected_marker
        assert not any(self.render(ORIGIN - block, block, False))

        self.archive.call(0x4CED8, root, LOADED_DECK_ID)
        (launch, entry, lower, upper), = self.installs
        assert launch == ORIGIN and (lower, upper) == (0, 0)
        assert entry == round((marker * 0.5 / beat + anchor / 10_000_000) * RATE)
        signal = tuple(sample for frame in range(launch, launch + 4 * block, block)
                       for sample in self.render(frame, block, False))
        first_audible = next((i for i, sample in enumerate(signal) if sample), None)
        assert first_audible is not None
        cursor = pair(*get(self.voices[0] + 0xC, 2))
        return dict(slot=loaded["slot"], route=loaded["route"], mixer_position=loaded["mixer_position"],
                    anchor=anchor, key_lock=locked, sync=synced, parked_time=loaded["parked_time"],
                    marker=marker, entry=entry, cursor=cursor, first_audible=first_audible)


def main():
    if len(sys.argv) != 3:
        raise SystemExit("Usage: arm_session_media_ready.py TDJ1_EXECUTABLE MEDIA_LOADER_JSON")
    loaded_cases = json.loads(Path(sys.argv[2]).read_text())
    cases = []
    for loaded in loaded_cases:
        if loaded["cue_time"] != 1_250_000 or loaded["parked_time"] not in (0, 10_000_000):
            continue
        for locked, synced in product((False, True), repeat=2):
            clip = ClipFixture(loaded["mixer_position"], None, 0x1234567812345678, True)
            replay(loaded["slot"], synced, locked, True, False, (2.0, 3.0), clip,
                   follow_load=True, parked_beat=loaded["parked_beat"])
            cases.append((bytes(arm.mem_read(deck + 0xC, 0x24)), loaded, locked, synced))
    archive = ArchiveStretch(b"")
    try:
        player = ReadySessionPlay(archive)
        results = [player.measure(settings, loaded, anchor, locked, synced)
                   for settings, loaded, locked, synced in cases for anchor in (0, 312_500)]
    finally:
        archive.accelerate.close()
    assert sum(row["route"] == "construct" for row in results) == 48
    assert sum(row["route"] == "reuse" for row in results) == 48
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
