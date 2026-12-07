"""Replay a TDJ1 stripe pinch and its surviving contact in ordinary Freeze."""

from itertools import product
from math import isclose
from struct import pack, unpack

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_freeze_load_geometry import nearest_tick
from arm_freeze_on_load import LoadedFreeze
from arm_freeze_load_viewport import PublishedRegions
from arm_hotcue_launch import beat, get, message, put, regs, root
from arm_native_stored_loop import create_restored_cue
from arm_stored_loop_recall import controller, replay, time_per_beat, write_pair
from arm_superslicer_row_ownership import initialize_modes


class FrozenPinch(PublishedRegions):
    def __init__(self, position, anchor, initial, resized):
        super().__init__(position, anchor, initial)
        self.initial = initial
        self.resized = resized
        self.finished = False
        self.target = position
        self.scale_requests = []

    def intercept(self, cpu, address):
        r0, r1, r2, _ = (cpu.reg_read(reg) for reg in regs)
        lr = cpu.reg_read(UC_ARM_REG_LR)
        if address == 0x32DA30 and r0 == message and get(message)[0] == 0x29 and r1 == 7:
            cpu.mem_write(r2, pack("<f", self.initial / self.resized))
            cpu.reg_write(regs[0], 1)
        elif address == 0x32DBF6 and r0 == message and get(message)[0] == 0x29 and r1 == 0x11:
            cpu.mem_write(r2, bytes((self.finished,)))
            cpu.reg_write(regs[0], 1)
        elif address == 0x32DC90 and get(message)[0] == 0x9B and r1 == 0x19:
            write_pair(r2, self.target)
            cpu.reg_write(regs[0], 1)
        elif address == 0x3B2290 and get(r0)[0] == 0xCE:
            self.scale_requests.append(unpack("<f", pack("<I", r2))[0])
        elif address == 0x356F0:
            return True
        elif address == 0x17F2B4 and get(message)[0] == 0x9B:
            metadata = root + 0xB100
            references = metadata + 0x100
            put(references, metadata)
            put(metadata + 0x20, 0x42F00000)
            write_pair(metadata + 0x24, 16 * time_per_beat)
            put(r1 + 4, references, references + 4, references + 4)
        elif address in (0xFB348, 0x5D01CC):
            pass
        else:
            return super().intercept(cpu, address)
        cpu.reg_write(UC_ARM_REG_PC, lr)
        return True


    def check_output(self, origin, interval, publishes_view):
        assert self.geometry[-1] == (origin, interval, 8)
        edges = [self.source_time(origin + index * interval) for index in range(9)]
        expected = [(0x35C55, edges[0]), (0x35C81, edges[-1])] if publishes_view else []
        assert self.bounds == expected, (self.bounds, expected)
        assert self.regions == [
            field for index in range(8) for field in ((0x3591B, edges[index]), (0x35953, edges[index + 1]))
        ]
        self.bounds.clear()
        self.regions.clear()

    def check(self, mode, events):
        LoadedFreeze.check(self, mode, events)
        parked_tick = round((self.position - self.anchor) * beat / time_per_beat)
        first = nearest_tick(parked_tick, self.initial)
        self.bounds.clear()
        self.regions.clear()
        self.send(0x15)
        self.check_output(first, self.initial, True)

        self.send(0x29)
        self.check_output(first, self.initial, False)
        self.next_interval = self.resized
        self.send(0x15)
        assert not self.bounds and not self.regions
        self.finished = True
        self.send(0x29)
        middle = first + 4 * self.initial
        resized_origin = nearest_tick(middle - 4 * self.resized, self.resized)
        self.check_output(resized_origin, self.resized, True)
        assert len(self.scale_requests) == 2
        assert all(isclose(value, self.initial / self.resized, rel_tol=1e-6) for value in self.scale_requests)

        self.target += 2 * time_per_beat + time_per_beat // 8
        self.send(0x9B)
        target_tick = round((self.target - self.anchor) * beat / time_per_beat)
        origin = nearest_tick(target_tick, self.resized) - 4 * self.resized
        self.check_output(origin, self.resized, False)
        assert get(controller + 8)[0] == 6
        assert self.transport_state() == self.transport


if __name__ == "__main__":
    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    cases = list(product(
        (0, 3 * time_per_beat // 8), (0, 16 * time_per_beat),
        ((beat // 2, 3 * beat // 8), (5 * beat // 8, 7 * beat // 16), (beat // 2, beat * 2)),
    ))
    for position, anchor, (initial, resized) in cases:
        replay(1, False, False, False, False, 0, 0, seek, length, 0xAA, restored_cue=record,
               clock_probe=FrozenPinch(position, anchor, initial, resized), press=0xAF)
    print(f"{len(cases)} archived Freeze pinch and surviving-contact cases passed.")
