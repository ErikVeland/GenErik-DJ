"""Check the playing report that selects TDJ1's direct Stutter launch."""

from itertools import product
import json

from unicorn.arm_const import UC_ARM_REG_LR

from arm_hotcue_launch import arm, beat, deck, get, pair, regs, voice
from arm_stored_loop_recall import replay
from arm_stutter_sequence import StutterSequence, create_restored_cue, initialize_modes


class DirectLaunch(StutterSequence):
    def __init__(self, divisor, reported_playing, flux):
        super().__init__(divisor, (1, 5), 256, False, True, flux)
        self.reported_playing = reported_playing
        self.requests = []

    def intercept(self, cpu, address):
        if address == 0x51290 and not self.begun:
            arm.mem_write(deck + 0xBC, bytes((self.reported_playing,)))
        if address == 0x18F24A and cpu.reg_read(UC_ARM_REG_LR) == 0x17BC77:
            command = cpu.reg_read(regs[1])
            deadline, start, end = [pair(*get(command + offset, 2)) for offset in (0x14, 0x48, 0x50)]
            assert deadline == 0 and 0 < start < end
            self.requests.append((start, end))
        return super().intercept(cpu, address)

    def check(self, mode, _):
        assert mode == 9
        counts = [len(self.requests)]
        for event, contact, column in ((0xC2, 42, 5), (0xC3, 42, 6), (0xC4, 42, 6), (0xC4, 41, 1)):
            self.touch(event, contact, column)
            counts.append(len(self.requests) - sum(counts))
        assert counts == ([1, 1, 1, 1, 0] if self.reported_playing else [0] * 5), counts
        assert not arm.mem_read(voice + 0x144, 1)[0]
        return dict(direct_requests=counts, loop_bounds=self.requests)


if __name__ == "__main__":
    initialize_modes()
    record, start, length = create_restored_cue(0, 6 * beat, 7 * beat)
    for divisor, reported, sync, flux, quantum in product((2, 3), (False, True), (False, True), (False, True), (0, beat)):
        probe = DirectLaunch(divisor, reported, flux)
        row = replay(9, True, sync, flux, True, quantum, 0, start, length, 0xA6,
                     restored_cue=record, clock_probe=probe, press=0xC2)
        print(json.dumps(dict(divisor=divisor, reported_playing=reported, sync=sync, flux=flux, quantum=quantum, **row)))
