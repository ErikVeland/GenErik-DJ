"""Replay TDJ1 iPad crossfader motion and release after contact admission."""

from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, get, put, regs
from compare_key_lock import ArchiveStretch, float_word, word_float


class CrossfaderContacts:
    def __init__(self, archive):
        self.archive = archive
        self.strip = archive.allocate(0x200)
        self.list = archive.allocate(0x20)
        self.location = archive.allocate(0x20)
        self.contacts = [archive.allocate(0x20) for _ in range(2)]
        geometry, enabled, target, vtable = (archive.allocate(0x100) for _ in range(4))
        put(self.strip, vtable)
        put(vtable + 0x0C, geometry | 1)
        put(vtable + 0x20, enabled | 1)
        put(vtable + 0x9C, target | 1)
        archive.imports[0x5D01CC] = archive.runtime_noop
        for address, callback in ((geometry, self.geometry), (enabled, self.enabled), (target, self.target)):
            arm.hook_add(UC_HOOK_CODE, self.bridge, callback, begin=address, end=address)

    @staticmethod
    def bridge(cpu, _address, _size, callback):
        result = callback(*(cpu.reg_read(reg) for reg in regs))
        cpu.reg_write(regs[0], result)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def geometry(self, output, strip, *_):
        assert strip == self.strip
        put(output, float_word(50), float_word(50))
        return output

    def enabled(self, strip, *_):
        assert strip == self.strip
        return float_word(1)

    def target(self, strip, target, flag, *_):
        assert strip == self.strip and flag == 0
        self.targets.append(word_float(target))
        put(strip + 0xF8, target)
        return 0

    def send(self, address, contact, position):
        put(self.location, float_word(position), float_word(position))
        self.archive.call(address, self.strip, self.location, contact)

    def run(self, vertical, last_first, final_location):
        put(self.strip + 0x108, self.list, self.list + 8, self.list + 16)
        put(self.strip + 0xD0, float_word(100), float_word(100))
        put(self.strip + 0xF8, float_word(0.5), float_word(0.5))
        arm.mem_write(self.strip + 0x100, bytes((vertical,)))
        put(self.list, *self.contacts)
        for index, item in enumerate(self.contacts):
            position = 25 + 50 * index
            put(item, float_word(position), float_word(position), 0, 0, 10 + index, 0, 0, 1)
        self.targets = []
        self.send(0xFA980, 10, 36)
        assert self.targets == []
        self.send(0xFA980, 11, 82)
        assert len(self.targets) == 1
        first_lift = 11 if last_first else 10
        other_contact = 21 - first_lift
        survivor = self.contacts[other_contact - 10]
        self.archive.call(0xFA640, self.strip, survivor)
        stored_target = word_float(arm.reg_read(regs[0]))
        self.send(0xFAAF8, first_lift, final_location)
        assert get(self.strip + 0x10C)[0] == self.list + 4 and get(self.list)[0] == survivor
        assert self.targets[-1] == stored_target and len(self.targets) == 2
        self.send(0xFA980, other_contact, 66)
        assert len(self.targets) == 3
        self.send(0xFAAF8, other_contact, final_location)
        assert get(self.strip + 0x10C)[0] == self.list
        assert len(self.targets) == 3


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay = CrossfaderContacts(archive)
        cases = list(product((False, True), (False, True), (4, 50, 96)))
        for case in cases:
            replay.run(*case)
        print(f"{len(cases)} archived crossfader contact sequences passed in both orientations.")
    finally:
        archive.accelerate.close()
