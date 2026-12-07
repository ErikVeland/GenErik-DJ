"""Replay the waveform bounds TDJ1 publishes when a frozen load gains its first span."""

from itertools import product

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_freeze_load_geometry import LoadedRegions, nearest_tick
from arm_freeze_on_load import LoadedFreeze
from arm_hotcue_launch import arm, beat, get, pair, regs, root
from arm_native_stored_loop import create_restored_cue
from arm_stored_loop_recall import controller, replay, time_per_beat
from arm_superslicer_row_ownership import initialize_modes


class PublishedRegions(LoadedRegions):
    def __init__(self, position, anchor, interval):
        super().__init__(position, anchor, 0, 8)
        self.next_interval = interval
        self.bounds = []
        self.regions = []

    def intercept(self, cpu, address):
        r0, _, r2, _ = (cpu.reg_read(reg) for reg in regs)
        lr = cpu.reg_read(UC_ARM_REG_LR)
        if address == 0x15C05E:
            cpu.reg_write(regs[0], 1)
        elif address == 0x356F0:
            # Give the publisher a view reference. The fixture records its outgoing fields.
            cpu.reg_write(regs[1], root)
            return True
        elif address == 0x3B26B0:
            pass
        elif address == 0x3B2AD0:
            code = get(r0)[0]
            if code == 0xCF and lr in (0x35C55, 0x35C81):
                self.bounds.append((lr, pair(*get(r2, 2))))
            elif code == 0xD0 and lr in (0x3591B, 0x35953):
                self.regions.append((lr, pair(*get(r2, 2))))
        else:
            return super().intercept(cpu, address)
        cpu.reg_write(UC_ARM_REG_PC, lr)
        return True

    def check(self, mode, events):
        LoadedFreeze.check(self, mode, events)
        parked_tick = round((self.position - self.anchor) * beat / time_per_beat)
        assert self.geometry == [(parked_tick, 0, 8)]
        assert self.bounds == [(0x35C55, self.position), (0x35C81, self.position)]
        self.bounds.clear()
        self.regions.clear()

        self.send(0x15)
        interval = self.next_interval
        origin = nearest_tick(parked_tick, interval)
        edges = [self.source_time(origin + index * interval) for index in range(9)]
        assert self.bounds == [(0x35C55, edges[0]), (0x35C81, edges[-1])], (self.bounds, edges)
        assert self.regions == [
            field for index in range(8) for field in ((0x3591B, edges[index]), (0x35953, edges[index + 1]))
        ]
        assert pair(*get(controller + 0x98, 2)) == (edges[0] + edges[-1]) // 2
        assert self.transport_state() == self.transport

        self.bounds.clear()
        self.regions.clear()
        self.next_interval *= 2
        self.send(0x15)
        assert not self.bounds and not self.regions


if __name__ == "__main__":
    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    cases = list(product(
        (0, 3 * time_per_beat // 4, 7 * time_per_beat // 8),
        (0, 3 * time_per_beat // 8, 16 * time_per_beat),
        (beat // 2, 5 * beat // 8, beat),
    ))
    for position, anchor, interval in cases:
        replay(1, False, False, False, False, 0, 0, seek, length, 0xAA, restored_cue=record,
               clock_probe=PublishedRegions(position, anchor, interval), press=0xAF)
    print(f"{len(cases)} archived waveform bounds and slice publication cases passed.")
