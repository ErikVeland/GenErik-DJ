"""Replay TDJ1's EQ pane and fader contact removal for either lift order."""

from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, get, put, regs
from compare_key_lock import ArchiveStretch, float_word, word_float


class EQContactReplay:
    def __init__(self, archive):
        self.archive = archive
        self.pane = archive.allocate(0x200)
        self.faders = [archive.allocate(0x200) for _ in range(2)]
        vtable = archive.allocate(0x80)
        put(vtable + 0x44, 0x3B7920 | 1)
        for fader in self.faders:
            put(fader, vtable)
        self.pane_contacts = archive.allocate(0x20)
        self.fader_contacts = [archive.allocate(0x20) for _ in self.faders]
        self.location = archive.allocate(0x20)
        archive.imports[0x5D01CC] = archive.runtime_noop
        for address in (0x3ACA22, 0x3B7870, 0x3B6D28, 0x3B6A04):
            arm.hook_add(UC_HOOK_CODE, self.bridge, begin=address, end=address)

    def bridge(self, cpu, address, _size, _data):
        a, b, c, _ = (cpu.reg_read(register) for register in regs)
        if address == 0x3ACA22:
            assert a == self.pane and b in (0, 1)
            put(c, self.faders[b])
            result = 1
        elif address == 0x3B7870:
            result = float_word(0.5)
        elif address == 0x3B6D28:
            assert a == self.faders[0]
            result = get(b + 4)[0]
        else:
            assert address == 0x3B6A04 and b == 0
            self.updates.append((a, word_float(get(a + 0xF8)[0])))
            result = 0
        cpu.reg_write(regs[0], result)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def run(self, ending, peer_contact, offset, aligned):
        contacts = [self.archive.allocate(0x40) for _ in range(3)]
        positions = (0.5, 0.5, 0.75) if aligned else (0.25, 0.5, 0.75)
        for index, contact in enumerate(contacts):
            put(contact, index + 10, 0, float_word(positions[index]))
            put(contact + 0x0C, int(index == 2), 0, 0, float_word(offset))
            arm.mem_write(contact + 0x30, bytes((1, 1, 0, 0)))
        pane_contacts = contacts if peer_contact else contacts[:2]
        put(self.pane_contacts, *pane_contacts)
        put(self.pane + 0x104, self.pane_contacts, self.pane_contacts + 4 * len(pane_contacts))
        for index, (storage, fader) in enumerate(zip(self.fader_contacts, self.faders)):
            owned = pane_contacts[:2] if index == 0 else pane_contacts[2:]
            put(storage, *owned, 0)
            put(fader + 0x170, storage, storage + 4 * len(owned))
        put(self.location, float_word(0.5), float_word(0.5))
        self.updates = []
        self.archive.call(0x94F9C, self.pane, self.location, 10 + ending)
        surviving = contacts[1 - ending]
        assert get(self.pane + 0x108)[0] == self.pane_contacts + 4 * (len(pane_contacts) - 1)
        assert get(self.pane_contacts, len(pane_contacts) - 1) == tuple([surviving] + pane_contacts[2:])
        assert get(self.faders[0] + 0x174)[0] == self.fader_contacts[0] + 4
        assert get(self.fader_contacts[0])[0] == surviving
        assert get(self.faders[1] + 0x174)[0] == self.fader_contacts[1] + 4 * peer_contact
        assert self.updates == [(self.faders[0], positions[1 - ending] - offset)]


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay = EQContactReplay(archive)
        cases = list(product((0, 1), (False, True), (0, 0.125, -0.125), (False, True)))
        for case in cases:
            replay.run(*case)
        print(f"{len(cases)} archived EQ releases retained the surviving contact and left the other band alone.")
    finally:
        archive.accelerate.close()
