"""Replay the TDJ1 Freeze on Load regions and their first span update."""

from itertools import product
from struct import pack

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_freeze_on_load import LoadedFreeze
from arm_hotcue_launch import arm, beat, get, message, pair, regs
from arm_native_stored_loop import create_restored_cue
from arm_stored_loop_recall import clock, controller, replay, time_per_beat, write_pair
from arm_superslicer_row_ownership import initialize_modes


def nearest_tick(tick, interval):
    return ((tick + interval // 2) // interval) * interval


class LoadedRegions(LoadedFreeze):
    def __init__(self, position, anchor, interval, columns):
        super().__init__(1)
        self.position = position
        self.anchor = anchor
        self.interval = interval
        self.columns = columns
        self.next_interval = interval * 2
        self.geometry = []

    def source_time(self, tick):
        return round(tick * time_per_beat / beat) + self.anchor

    def intercept(self, cpu, address):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == 0x34DE0:
            sp = cpu.reg_read(UC_ARM_REG_SP)
            self.geometry.append((pair(r2, r3), pair(*get(sp, 2)), get(sp + 8)[0]))
            return True
        if address == 0x32DA30 and r0 == message and get(message)[0] == 0x15 and r1 == 0x1B:
            arm.mem_write(r2, pack("<f", self.next_interval / beat))
            cpu.reg_write(regs[0], 1)
        elif address == 0x17F468:
            write_pair(r2, self.position)
        elif address == 0x176368:
            write_pair(r0, self.source_time(pair(r2, r3)))
        elif address == 0x176C00:
            write_pair(r0, round((pair(r2, r3) - self.anchor) * beat / time_per_beat))
        elif address == 0x17A9B8:
            write_pair(r0, round(pair(r2, r3) * time_per_beat / beat))
        elif address == 0x15C068:
            cpu.reg_write(regs[0], int(self.columns == 8))
        else:
            return super().intercept(cpu, address)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
        return True

    def check_regions(self, start, interval):
        start_times = []
        step = interval * self.columns // 8
        for table in (0x5C, 0x6C):
            for column in range(8):
                region = get(get(controller + table)[0] + column * 4)[0]
                first, last = (pair(*get(region + offset, 2)) for offset in (0, 8))
                expected_start = self.source_time(start + column * step)
                expected_end = expected_start + round(step * time_per_beat / beat)
                assert (first, last) == (expected_start, expected_end), (vars(self), first, last)
                assert arm.mem_read(region + 16, 1) == b"\1"
                if table == 0x6C:
                    start_times.append(first)
        return start_times

    def check(self, mode, events):
        super().check(mode, events)
        source_tick = round((self.position - self.anchor) * beat / time_per_beat)
        origin = nearest_tick(source_tick, self.interval)
        expected_geometry = [(origin, self.interval, self.columns)]
        assert self.geometry == expected_geometry, (vars(self), expected_geometry)
        self.check_regions(origin, self.interval)

        # The real message handler reads the new region interval in beats.
        self.send(0x15)
        resized_origin = nearest_tick(origin, self.next_interval)
        expected_geometry.append((resized_origin, self.next_interval, self.columns))
        assert self.geometry == expected_geometry, (vars(self), expected_geometry)
        assert arm.mem_read(controller + 0x96, 1) == b"\0"
        origins = self.check_regions(resized_origin, self.next_interval)

        self.next_interval *= 2
        self.send(0x15)
        assert self.geometry == expected_geometry
        assert pair(*get(controller + 0x50, 2)) == self.next_interval
        assert self.check_regions(resized_origin, self.next_interval // 2) == origins
        assert self.transport_state() == self.transport

        subdivision = self.next_interval
        for column in (0, 7):
            self.touch_index = column
            self.preview_requests.clear()
            self.touch_event(0xA9)
            tick = round((origins[column] - self.anchor) * beat / time_per_beat)
            assert self.preview_requests == [(clock, tick // subdivision * subdivision)], (vars(self), column)
            self.touch_event(0xAA)


if __name__ == "__main__":
    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    cases = list(product(
        (0, 5 * time_per_beat // 16, 7 * time_per_beat // 8),
        (0, 3 * time_per_beat // 8), (beat // 8, beat // 2), (4, 8),
    ))
    for position, anchor, interval, columns in cases:
        replay(1, False, False, False, False, 0, 0, seek, length, 0xAA, restored_cue=record,
               clock_probe=LoadedRegions(position, anchor, interval, columns), press=0xAF)
    print(f"{len(cases)} archive cases passed for region placement, first span update and edge-column touches.")
