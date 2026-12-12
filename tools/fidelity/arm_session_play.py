"""Play a restored TDJ1 deck through the archived scheduler and mixer."""

from itertools import product
import json

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR

from arm_hotcue_launch import arm, beat, deck, get, pair, put, root, voice
from arm_saved_loop_keylock import ORIGIN, SavedLoopKeyLock
from arm_scratch_release_cache import CLOCK, words
from arm_session_snapshot import ClipFixture, LOADED_DECK_ID, replay
from compare_key_lock import ArchiveStretch, RATE


PARKED_BEAT = 3 * beat - 8


class SessionPlay(SavedLoopKeyLock):
    def __init__(self, archive):
        super().__init__(archive)
        self.bridges.update({
            0x33164A: lambda *_: int(arm.reg_read(UC_ARM_REG_LR) == 0x181389),
            0x17E498: lambda current, *_: get(current + 8)[0],
            0x4CDD0: lambda _, output, *_args: put(output, *get(root + 0x804, 2)),
            0x40A58: lambda *_: 0,
            0x43C5C: lambda *_: 0,
            0x20C088: archive.runtime_noop,
            0x17C5EC: archive.runtime_noop,
        })
        for address in (0x4CDD0, 0x40A58, 0x43C5C, 0x20C088, 0x17C5EC):
            arm.hook_add(UC_HOOK_CODE, self.bridge, begin=address, end=address)

    def play(self, restored, settings, block, arm_loop):
        self.prepare(1, restored["keylock"], restored["sync"], restored["flux"], block, ORIGIN)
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
        marker = restored["parked_beat_marker_after_apply"]
        put(deck + 0x3C, *words(marker), *words(round(5_000_000 * marker / beat)))
        for offset in (0x4C, 0x100, 0x10C):
            arm.mem_write(voice + offset, b"\0")

        assert not any(self.render(ORIGIN - block, block, False))
        if arm_loop:
            # Change only the active-loop flag for the control.
            arm.mem_write(deck + 0x15, b"\1")
        self.archive.call(0x4CED8, root, LOADED_DECK_ID)

        (launch, entry, lower, upper), = self.installs
        assert launch == ORIGIN
        assert entry == round(marker * RATE / (beat * 2))
        expected = tuple(round(value * RATE / (beat * 2)) for value in restored["loop_bounds_fixed"])
        assert (lower, upper) == (expected if arm_loop else (0, 0))
        assert arm.mem_read(deck + 0x15, 1) == bytes([arm_loop])

        cursors = []
        for frame in range(launch, launch + 1024, block):
            assert max(self.render(frame, block, False)) > 0
            cursors.append(pair(*get(self.voices[0] + 0xC, 2)))
        if arm_loop:
            assert expected[0] <= cursors[-1] < expected[1]
            assert sum(right < left for left, right in zip(cursors, cursors[1:])) == 1
        else:
            assert cursors[-1] > expected[1]
            assert all(right - left == block for left, right in zip(cursors, cursors[1:]))
        return dict(callback=block, loop_active=arm_loop, launch=launch, entry=entry,
                    installed_bounds=[lower, upper], mixer_cursors=cursors)


def main():
    sessions = []
    flags = (False, True)
    for slot, synced, keylock, flux, contplay in product(range(2), flags, flags, flags, (None, 0, 1)):
        fixture = ClipFixture(7182, contplay, 0x1234567812345678, True)
        restored = replay(slot, synced, keylock, True, flux, (2.0, 3.0), fixture,
                          follow_load=True, parked_beat=PARKED_BEAT)
        sessions.append((restored, bytes(arm.mem_read(deck + 0xC, 0x24))))

    archive = ArchiveStretch(b"")
    try:
        player = SessionPlay(archive)
        for restored, settings in sessions:
            restored["play"] = [player.play(restored, settings, block, arm_loop)
                                for block, arm_loop in product((64, 128), flags)]
    finally:
        archive.accelerate.close()
    print(json.dumps([restored for restored, _ in sessions], indent=2))


if __name__ == "__main__":
    main()
