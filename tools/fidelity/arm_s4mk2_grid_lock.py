"""Replay TDJ1's runtime and saved grid lock updates."""

from itertools import product

from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_SL

from arm_grid_tap_write import call, ret
from arm_hotcue_launch import arm, deck, get, put, regs, root, sentinel, stack


def toggle(side, locked):
    controller, peer, controllers, record = (root + offset for offset in (0x6000, 0x6200, 0x6400, 0x6500))
    arm.mem_write(root, bytes(0x8000))
    arm.mem_write(stack, bytes(0x1800))
    put(deck + 0xC, side)
    put(root + 0x7F4, controllers)
    put(controllers + side * 4, controller)
    put(controllers + (1 - side) * 4, peer)
    arm.mem_write(controller + 0xBD, bytes((locked,)))
    arm.mem_write(peer + 0xBD, bytes((locked,)))
    put(controller + 0x48, 106666, 0)
    put(stack + 0x28, deck, root, root + 0x6D8)
    put(stack + 0x1544 + 0x74, record)
    arm.mem_write(record + 0x68, bytes((locked,)))
    arm.reg_write(UC_ARM_REG_SL, stack + 0x11F4)
    commits = []

    def bridge(cpu, address, _size, _context):
        r0, r1 = (cpu.reg_read(register) for register in regs[:2])
        if address == 0x329B50:
            put(r0, 12345, 0)
        else:
            assert r0 == root + 0x6D8 and get(r1 + 0x74)[0] == record
            commits.append(arm.mem_read(record + 0x68, 1)[0])
            cpu.reg_write(UC_ARM_REG_PC, sentinel | 1)
            return
        ret(cpu)

    call(0x57E66, patches={0x329B50: bridge, 0x1C9522: bridge})
    assert commits == [1 - locked]
    assert arm.mem_read(controller + 0xBD, 1)[0] == 1 - locked
    assert arm.mem_read(peer + 0xBD, 1)[0] == locked
    assert get(controller + 0x48, 2) == (106666, 0)


if __name__ == "__main__":
    for side, locked in product((0, 1), repeat=2):
        toggle(side, locked)
    print("4 lock toggles updated the selected controller and saved record without clearing platter phase.")
