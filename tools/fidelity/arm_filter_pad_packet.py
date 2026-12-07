"""Capture the message TDJ1 sends when its filter pad supplies an axis update."""

from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R4, UC_ARM_REG_R6, UC_ARM_REG_R8, UC_ARM_REG_SP

from arm_channel_filter import as_float, float_word
from arm_hotcue_launch import arm, get, message, put, regs, root, stack


class FilterPane:
    address = root + 0x1000
    pad = root + 0x2000
    fader = root + 0x3000
    lock = root + 0x4000
    contacts = root + 0x5000

    def replay(self, x, y, touches_pad, touches_fader, locked):
        self.axes = {"xpos": x, "ypos": y}
        self.keys, self.fields, self.packets = {}, {}, []
        put(message, 0x0B)
        put(self.address + 0xDC, self.lock)
        put(self.address + 0xE4, self.contacts, self.contacts)
        put(self.address + 0xF0, self.fader, self.pad)
        put(self.fader + 0x170, self.contacts, self.contacts + 4 * touches_fader)
        put(self.pad + 0x158, self.contacts, self.contacts + 4 * touches_pad)
        arm.mem_write(self.lock + 0xF6, bytes((locked,)))
        arm.reg_write(UC_ARM_REG_SP, stack)
        arm.reg_write(UC_ARM_REG_R4, self.address)
        arm.reg_write(UC_ARM_REG_R6, 0)
        arm.reg_write(UC_ARM_REG_R8, message)
        hook = arm.hook_add(UC_HOOK_CODE, self.bridge)
        try:
            arm.emu_start(0x9414D, 0x9433C, count=2000)
        finally:
            arm.hook_del(hook)
        assert arm.reg_read(UC_ARM_REG_PC) == 0x9433C
        assert self.packets == [(0x36, {
            "fxslot": 4, "xpos": x, "ypos": y, "enable": touches_pad or touches_fader, "hold": locked,
        })], self.packets

    def bridge(self, cpu, address, _size, _data):
        r0, r1, r2 = (cpu.reg_read(reg) for reg in regs[:3])
        if address == 0x3A136A:
            self.keys[r0] = bytes(cpu.mem_read(r1, 32)).split(b"\0", 1)[0].decode()
        elif address == 0x3B2C38:
            assert r0 == message
            put(r2, float_word(self.axes[self.keys[r1]]))
        elif address in (0x3B2558, 0x3B2290, 0x3B2974):
            assert get(r0)[0] == 0x36
            field = self.keys[r1]
            if address == 0x3B2290:
                r2 = as_float(r2)
            elif address == 0x3B2974:
                r2 = bool(cpu.mem_read(r2, 1)[0])
            self.fields[field] = r2
        elif address == 0x3AF02C:
            assert r0 == self.address
            self.packets.append((get(r1)[0], self.fields.copy()))
        elif address != 0x3A1752:
            return
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))


if __name__ == "__main__":
    pane = FilterPane()
    cases = list(product((0.125, 0.5, 0.875), (0.25, 0.75), (False, True), (False, True), (False, True)))
    for args in cases:
        pane.replay(*args)
    print(f"{len(cases)} archived filter pad packets carried both axes, enable and hold in one slot-4 message.")
