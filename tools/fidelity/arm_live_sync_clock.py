"""Trace the clock phase installed by a TDJ1 Sync press without a playing synced peer."""

from itertools import product
import json
from struct import pack, unpack
from subprocess import check_output
import sys

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, get, pair, put, regs, root, sentinel
from arm_live_sync_button import MIX_CLOCK
from arm_rendered_live_sync import SOURCE_BPMS, SOURCE_POSITIONS
from arm_rendered_sync_button import RenderedSyncButton
from arm_scratch_release_cache import words
from compare_key_lock import ArchiveStretch, float_word


class SyncClock(RenderedSyncButton):
    def __init__(self, archive):
        super().__init__(archive)
        archive.imports[0x5D050C] = lambda lo, hi, *_: words(int(unpack("<d", pack("<II", lo, hi))[0]))
        arm.hook_add(UC_HOOK_CODE, self.capture_play, begin=0x1816F2, end=0x1816F2)

    def prepare(self, tempo, locked):
        engine, event, outgoing, incoming = super().prepare(tempo, locked)
        for owner, bpm in zip(self.voices, SOURCE_BPMS):
            put(owner + 0xBC, 17, 0, float_word(bpm), float_word(bpm))
            put(owner + 0x128, float_word(bpm))
        return engine, event, outgoing, incoming

    def controller(self, cpu, address, size, context):
        if address == 0x181CA8:
            player, timestamp, clock, _ = (cpu.reg_read(reg) for reg in regs)
            assert clock == MIX_CLOCK
            index = self.players.index(player)
            tick = pair(*get(timestamp, 2))
            self.pre_rebase = tick
            self.voice_offset = pair(*get(self.voices[index] + 0x84, 2))
            self.routes.append(("reference_position", index, tick))
            return
        super().controller(cpu, address, size, context)

    def issue_request(self, selected, enabled):
        peer = selected ^ 1
        parked_time = round(600_000_000 * self.parked / (SOURCE_BPMS[peer] * beat))
        put(self.players[peer] + 0x3C, *words(self.parked), *words(parked_time))
        super().issue_request(selected, enabled)

    def capture_play(self, cpu, _address, _size, _context):
        sp = cpu.reg_read(UC_ARM_REG_SP)
        self.play_entry = [pair(*get(sp + offset, 2)) for offset in (0x3C, 0x44)]
        cpu.reg_write(UC_ARM_REG_PC, sentinel)

    def run(self, selected, tempo, locked, running, parked):
        self.parked = parked
        result = self.press(selected, (False, True), False, True, False, tempo, locked, running)
        clock_tick = pair(*get(MIX_CLOCK + 8, 2))
        source_tick = self.pre_rebase - self.voice_offset
        assert clock_tick % (4 * beat) == source_tick % (4 * beat), (result, source_tick, clock_tick)
        follower = self.players[selected ^ 1]
        assert pair(*get(follower + 0x3C, 2)) == parked
        self.play_entry = None
        self.archive.call(0x181338, follower, MIX_CLOCK, *words(clock_tick))
        assert self.play_entry is not None
        assert pair(*get(follower + 0x3C, 2)) == parked
        delta = clock_tick - parked
        if 0 <= delta < beat:
            expected_entry = [clock_tick, clock_tick]
        else:
            entry = (parked + beat // 2) // beat * beat
            expected_entry = [entry, entry + (4 * beat if delta >= beat else 0)]
        assert self.play_entry == expected_entry, (result, self.play_entry, expected_entry)
        result.update(source_frame=SOURCE_POSITIONS[selected], source_tick=source_tick,
                      clock_tick=clock_tick, parked_tick=parked, play_entry=self.play_entry)
        return result


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = SyncClock(archive)
        for values in product((0, 1), (96, 150), (False, True), (False, True), (4300, 9000, 13700)):
            result = replay.run(*values)
            if len(sys.argv) == 3:
                deck, tempo, locked, _, parked = values
                host = check_output([sys.argv[2], str(tempo), str(int(locked)), "128", "1", "2",
                                     str(deck), "--parked", str(parked)], text=True).split()
                keys = ("master_bpm", "master_beat", "source_frame", "source_rate",
                        "play_state", "play_source_tick", "play_clock_tick")
                result["generik"] = dict(zip(keys, map(float, host), strict=True))
            print(json.dumps(result), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
