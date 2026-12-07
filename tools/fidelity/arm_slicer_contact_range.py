"""Replay two held TDJ1 waveform slices through the controller and voice planner."""

from itertools import product
from struct import pack, unpack

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import archive, arm, beat, deck, get, message, pair, put, regs, root, voice
from arm_native_stored_loop import create_restored_cue
from arm_slicer_pad_contacts import OverlappingContacts
from arm_stored_loop_recall import replay


class SliceRange(OverlappingContacts):
    def __init__(self, columns, first_lifts, playing, flux):
        super().__init__(True, False, playing, flux, True)
        self.touch_index, self.second_column = columns
        self.first_lifts = first_lifts
        self.contact = 41
        self.range_requests = []
        self.voice_entries = []
        self.voice_call = None

    def intercept(self, cpu, address):
        r0, r1, r2, _ = (cpu.reg_read(reg) for reg in regs)
        sp = cpu.reg_read(UC_ARM_REG_SP)
        if address == 0x51290 and not self.begun:
            put(deck + 0x168, 5, 2, 1)
            put(voice + 0xC4, 0x42F00000)
            put(voice + 0x124, 0x3F800000)
        if address == 0x32D996 and r0 == message and r1 == 0x3D:
            put(r2, 2)
            cpu.reg_write(regs[0], 1)
        elif address == 0x32D8FC and r0 == message and r1 == 0x35:
            put(r2, self.contact)
            cpu.reg_write(regs[0], 1)
        elif address in (0x5D0F7C, 0x5D0F8C):
            cpu.mem_write(r0, bytes(cpu.mem_read(r1, r2)))
        elif address == 0x173830:
            cpu.reg_write(regs[0], 0x42F00000)
        elif address == 0x17B118:
            cpu.reg_write(regs[0], 0)
        elif address == 0x5D051C:
            cpu.reg_write(regs[0], int(unpack("<f", pack("<I", r0))[0]))
        elif address == 0x1799B0:
            self.range_requests.append((pair(*get(sp, 2)), pair(*get(sp + 8, 2)), *get(sp + 16, 2)))
            self.voice_call = cpu.context_save()
            return True
        elif address == 0x17778C:
            self.voice_entries.append(pair(*get(sp + 0xC8, 2)))
            return False
        elif address == 0x17CC36:
            # Allocate the vector that receives the planner's 80-byte events.
            buffer = root + 0xC800
            cpu.mem_write(buffer, bytes(cpu.mem_read(r1, 0x50)))
            put(r0, buffer, buffer + 0x50, buffer + 0x500)
        elif address == 0x179C52:
            # Continue with the shared fixture's voice registration and release path.
            cpu.context_restore(self.voice_call)
            return super().intercept(cpu, 0x1799B0)
        else:
            return super().intercept(cpu, address)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
        return True

    def verify_range(self, left, right, changed=True):
        step = beat // 8
        start = 2 * beat + min(left, right) * step
        end = 2 * beat + (max(left, right) + 1) * step
        expected = [(start, end, (end - start) // step, 1)] if changed else []
        assert self.range_requests == expected, (left, right, self.range_requests, expected)
        assert self.voice_entries == (list(range(start, end, step)) if changed else []), self.voice_entries
        self.range_requests.clear()
        self.voice_entries.clear()

    def touch(self, phase, contact, column):
        self.touch_index = column
        self.contact = contact
        return self.send(phase)

    def check(self, mode, _press_events):
        assert mode == 9
        first, second = self.touch_index, self.second_column
        self.verify_range(first, first)
        self.touch(0xC2, 42, second)
        self.verify_range(first, second, changed=first != second)
        self.touch(0xC3, 42, second)
        self.verify_range(first, second, changed=False)
        self.touch(0xC3, 41, 3)
        self.verify_range(3, second)
        self.touch(0xC3, 42, 0)
        self.verify_range(0, 3)
        self.touch(0xC4, 41 if self.first_lifts else 42, 3 if self.first_lifts else 0)
        self.verify_range(0 if self.first_lifts else 3, 0 if self.first_lifts else 3)
        assert self.snapshot() == (1, (int(self.playing), 1))
        release = self.touch(0xC4, 42 if self.first_lifts else 41, 0 if self.first_lifts else 3)
        assert self.snapshot() == (0, (int(self.playing), 0))
        assert get(deck + 0x1C, 4) == (2 * beat, 0, 3 * beat, 0)
        assert release == ({"end slice voice"} if self.playing else {"stop voice"})


if __name__ == "__main__":
    # Restore the real slice mode table from __DATA, outside the fixture's main mapping.
    arm.mem_write(0x814000, archive[0x810000:0x811000])
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    cases = list(product(((1, 5), (5, 1), (1, 1)), product((False, True), repeat=4)))
    for columns, (first_lifts, playing, flux, sync) in cases:
        probe = SliceRange(columns, first_lifts, playing, flux)
        replay(9, playing, sync, flux, True, beat, 0, seek, length, 0xA6,
               restored_cue=record, clock_probe=probe, press=0xC2)
    print(f"{len(cases)} archived two-contact Slice cases passed through the voice planner")
