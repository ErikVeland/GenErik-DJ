"""Replay TDJ1's UIKit cancellation and per-contact end dispatch."""

from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import archive as executable, arm, get, put, regs
from compare_key_lock import ArchiveStretch, float_word, word_float


CANCEL = 0x3C7820
END = 0x3C7534


class ContactReplay:
    def __init__(self, archive):
        self.archive = archive
        self.view, self.listener, vtable, self.callback, self.notification, guard = (
            archive.allocate(0x100) for _ in range(6)
        )
        put(self.view + 0x50, self.listener)
        put(self.listener, vtable)
        put(vtable + 0x10, self.callback | 1)
        put(0x79800C, guard)
        for address in (0x5CF1DC, 0x5CF1FC, 0x5CF21C, 0x5CF22C, 0x5CF25C,
                        0x3A118C, 0x3B2F72, self.callback):
            arm.hook_add(UC_HOOK_CODE, self.bridge, begin=address, end=address)

    @staticmethod
    def selector(address):
        return executable[address:executable.index(b"\0", address)].decode()

    def bridge(self, cpu, address, _size, _unused):
        a, b, c, d = (cpu.reg_read(reg) for reg in regs)
        result = a
        if address == 0x5CF1DC:
            method = self.selector(b)
            if method == "touchesEnded:withEvent:":
                assert (a, c, d) == (self.view, self.touch_set, self.notification)
                self.forwarded += 1
                cpu.reg_write(UC_ARM_REG_PC, END | 1)
                return
            if method == "count":
                result = len(self.sets[a])
            elif method == "allObjects":
                result = a
            elif method == "objectAtIndex:":
                result = self.sets[a][c]
            elif method == "phase":
                result = self.contacts[a][0]
            elif method == "allTouches":
                assert a == self.notification
                result = self.all_touches
            else:
                raise AssertionError(method)
        elif address == 0x5CF1FC:
            method = self.selector(c)
            assert method in ("locationInView:", "previousLocationInView:") and d == self.view
            put(a, *map(float_word, self.contacts[b][1 if method == "locationInView:" else 2]))
        elif address == 0x3A118C:
            put(a, *get(c, 2))
        elif address == self.callback:
            assert a == self.listener
            self.released.append((tuple(map(word_float, get(b, 2))), tuple(map(word_float, get(c, 2)))))
        elif address == 0x3B2F72:
            assert a == self.listener
            self.complete += 1
        cpu.reg_write(regs[0], result)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def run(self, count, end_count, cancelled):
        allocate = self.archive.allocate
        self.touch_set, self.all_touches = allocate(0x20), allocate(0x20)
        contacts = [allocate(0x20) for _ in range(count)]
        self.contacts = {
            identifier: (4 if cancelled and index < end_count else 3 if index < end_count else 1,
                         (index * 16 + 3, index * 8 + 4), (index * 16 + 1, index * 8 + 2))
            for index, identifier in enumerate(contacts)
        }
        self.sets = {self.touch_set: contacts[:end_count], self.all_touches: contacts}
        self.forwarded = self.complete = 0
        self.released = []
        self.archive.call(CANCEL if cancelled else END, self.view, 0, self.touch_set, self.notification)
        assert self.forwarded == int(cancelled)
        assert self.complete == int(end_count == count)
        assert self.released == [(self.contacts[touch][1], self.contacts[touch][2])
                                 for touch in contacts[:end_count]]


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay = ContactReplay(archive)
        cases = [(count, end_count, cancelled) for count, cancelled in product((1, 2, 3), (False, True))
                 for end_count in range(1, count + 1)]
        for case in cases:
            replay.run(*case)
        print(f"{len(cases)} archived touch endings delivered only the supplied contacts.")
    finally:
        archive.accelerate.close()
