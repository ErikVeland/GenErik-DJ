"""Replay TDJ1 iPad crossfader admission, motion and release."""

from itertools import product
from struct import pack, unpack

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
        self.strip_centre = 50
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
        put(output, float_word(self.strip_centre), float_word(self.strip_centre))
        return output

    def enabled(self, strip, *_):
        assert strip == self.strip
        return float_word(1)

    def target(self, strip, target, flag, *_):
        assert strip == self.strip and flag == 0
        self.targets.append(word_float(target))
        if self.feed_display:
            put(strip + 0xF8, float_word(-word_float(target)))
        return 0

    def send(self, address, contact, position):
        put(self.location, float_word(position), float_word(position))
        self.archive.call(address, self.strip, self.location, contact)

    def run(self, vertical, last_first, final_location):
        self.feed_display = False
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

    def run_drag(self, length, direction, cross_hardware):
        self.feed_display = True
        self.targets = []
        put(self.strip + 0x108, self.list, self.list + 4, self.list + 16)
        put(self.strip + 0xD0, float_word(length), float_word(length))
        put(self.strip + 0xF8, 0, 0)
        arm.mem_write(self.strip + 0x100, b"\x01")
        contact = self.contacts[0]
        put(self.list, contact)
        put(contact, float_word(50), float_word(50), 0, 0, 10, 0, 0, 1)
        accumulator = previous_target = 0
        position = 50
        for index, distance in enumerate((1, 1, 1, 1, 4, 1, -2, 100, -1, -100, 1)):
            if cross_hardware and index == 6:
                assert accumulator == 0
                previous_target = direction * 0.6
                put(self.strip + 0xF8, float_word(-previous_target))
            step = direction * distance
            position += step
            proposed = (accumulator or previous_target) + 2 * step / (length - 2)
            if abs(proposed) < 0.08:
                previous_target, accumulator = 0, proposed
            else:
                previous_target, accumulator = min(1, max(-1, proposed)), 0
            self.send(0xFA980, 10, position)
            assert abs(self.targets[-1] - previous_target) < 0.000002
            assert abs(word_float(get(self.strip + 0xFC)[0]) - accumulator) < 0.000002


class CrossfaderAdmission(CrossfaderContacts):
    def __init__(self, archive):
        super().__init__(archive)
        self.thumb, vtable, bounds, configure = (archive.allocate(0x100) for _ in range(4))
        put(self.strip + 0xD8, self.thumb)
        put(self.thumb, vtable)
        put(vtable + 0x0C, bounds | 1)
        put(get(self.strip)[0] + 0x88, configure | 1)
        archive.imports[0x5D01EC] = archive.allocate
        archive.imports[0x3A4F70] = lambda *_: unpack("<II", pack("<d", self.clock))
        arm.hook_add(UC_HOOK_CODE, archive.invoke, begin=0x3A4F70, end=0x3A4F70)
        for address, callback in ((bounds, self.thumb_geometry), (configure, lambda *_: 0)):
            arm.hook_add(UC_HOOK_CODE, self.bridge, callback, begin=address, end=address)

    def thumb_geometry(self, output, thumb, *_):
        assert thumb == self.thumb
        put(output, float_word(self.strip_centre), float_word(self.strip_centre))
        return output

    def reset(self, length):
        self.strip_centre = length / 2
        self.feed_display = True
        self.targets = []
        self.clock = 0
        put(self.strip + 0x108, self.list, self.list, self.list + 16)
        put(self.strip + 0xD0, float_word(length), float_word(length))
        put(self.strip + 0xF8, 0, 0)
        arm.mem_write(self.strip + 0x100, b"\x01")

    def admitted(self):
        last = get(self.strip + 0x10C)[0]
        if last == self.list:
            return False
        return bool(arm.mem_read(get(last - 4)[0] + 0x1C, 1)[0])

    def run_thumb(self, position):
        self.reset(100)
        self.send(0xFA768, 10, position)
        expected = abs(position - 50) < 22
        assert self.admitted() == expected and not self.targets
        self.send(0xFA980, 10, position + 5)
        self.send(0xFAAF8, 10, 90)
        assert len(self.targets) == expected
        if expected:
            assert abs(self.targets[0] - 10 / 98) < 0.000002

    def run_recontact(self, seconds, distance):
        self.reset(200)
        self.send(0xFA768, 10, 165)
        self.clock = 0.1
        self.send(0xFAAF8, 10, 20)
        self.clock = seconds
        self.send(0xFA768, 11, 165 - distance)
        expected = seconds < 0.245 and abs(distance) < 22
        assert self.admitted() == expected
        assert len(self.targets) == expected
        if expected:
            mapped = min(1, 1.4 * ((165 - distance) / 200 - 0.6) / 0.4)
            assert abs(self.targets[0] - mapped) < 0.000002


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay = CrossfaderContacts(archive)
        cases = list(product((False, True), (False, True), (4, 50, 96)))
        for case in cases:
            replay.run(*case)
        print(f"{len(cases)} archived crossfader contact sequences passed in both orientations.")
        drag_cases = list(product((100, 180), (-1, 1), (False, True)))
        for case in drag_cases:
            replay.run_drag(*case)
        print(f"{len(drag_cases) * 11} archived drag steps passed, including the centre detent and both stops.")
        admission = CrossfaderAdmission(archive)
        positions = (28, 29, 50, 71, 72)
        recontacts = list(product((0.244, 0.245, 0.246), (-22, -21, 21, 22)))
        for position in positions:
            admission.run_thumb(position)
        for case in recontacts:
            admission.run_recontact(*case)
        print(f"{len(positions) + len(recontacts)} archived touch admission cases passed.")
    finally:
        archive.accelerate.close()
