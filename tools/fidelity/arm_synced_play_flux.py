"""Replay the TDJ1 Play button with an active reference loop."""

from itertools import product
import json

from unicorn import UC_HOOK_CODE

from arm_hotcue_launch import arm, beat, get, pair, put, regs, root
from arm_live_sync_button import MIX_CLOCK
from arm_live_sync_loop_out import TakeoverLoopOut
from arm_rendered_live_sync import SOURCE_BPMS
from arm_scratch_release_cache import words
from arm_stripe import schedule_deck
from compare_key_lock import ArchiveStretch


class FluxReferencePlay(TakeoverLoopOut):
    def __init__(self, archive):
        super().__init__(archive)
        arm.hook_add(UC_HOOK_CODE, self.capture_reference, begin=0x181338, end=0x181338)

    def capture_reference(self, cpu, _address, _size, _context):
        _, clock, low, high = (cpu.reg_read(reg) for reg in regs)
        assert clock == MIX_CLOCK
        self.play_reference = pair(low, high)

    def press_play(self, follower_index):
        self.archive.call(0x4CED8, root, follower_index)

    def prepare_reference(self, selected, locked, flux):
        self.continuing = 8 * beat + beat // 2
        self.measure_loop(selected, 96, locked, flux)

    def measure(self, selected, locked, flux, offset, audible_tick, continuation, parked):
        self.prepare_reference(selected, locked, flux)
        engine, press, _, _ = self.layout
        frame = press + offset
        put(root + 0x34, *words(frame))
        put(MIX_CLOCK + 0x24, *words(frame))

        # Supply a renderer report independent of the shared mixer phase.
        source_frame = round(audible_tick * 60 * 44100 / (beat * SOURCE_BPMS[selected]))
        put(engine + 0x1C20 + 8 * selected, *words(source_frame))
        put(engine + 0x3C20 + 8 * selected, *words(frame))
        if flux:
            put(self.players[selected] + 0xF4, *words(frame), *words(continuation))

        follower_index = selected ^ 1
        follower = self.players[follower_index]
        self.playing[follower_index] = False
        put(get(follower)[0] + 0x14, 0x181339)
        tick_result = self.archive.allocate(8)
        self.archive.call(0x1737C8, tick_result, MIX_CLOCK, *words(frame))
        shared = pair(*get(tick_result, 2))
        if parked is None:
            parked = shared - beat // 4
        put(follower + 0x3C, *words(parked))
        self.play_entry = self.play_reference = None
        self.press_play(follower_index)
        assert self.play_reference == shared, (self.play_reference, shared)
        assert tuple(self.play_entry) == schedule_deck(parked, shared, True), self.play_entry
        assert pair(*get(follower + 0x3C, 2)) == parked
        return dict(deck=selected, flux=flux, key_lock=locked, output_frame=frame, shared_tick=shared,
                    audible_tick=audible_tick, continuing_tick=continuation, parked_tick=parked,
                    play_entry=self.play_entry)


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = FluxReferencePlay(archive)
        for inputs in product((0, 1), (False, True), (False, True), (2048, 8192),
                              (8300, 12000), (38000, 45500), (9000, 13700, None)):
            print(json.dumps(replay.measure(*inputs)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
