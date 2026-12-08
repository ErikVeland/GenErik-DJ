"""Replay archived recording row identity, qualification and XML input order."""
from itertools import product
import json

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, get, pair, put, regs, root, sentinel, stack

RATE = 44100
GUID_A = (0x1234, 0xCAFE)
GUID_B = (0x5678, 0xCAFE)


def replay(origin, inverted, reload):
    arm.mem_write(root, bytes(0x9000))
    recorder, entries, rows, export = (root + offset for offset in (0, 0x100, 0x200, 0xD00))
    put(recorder, origin, origin >> 32)
    put(recorder + 0xC, entries, entries, entries + 0x40)
    allocated = 0
    observed = []

    def bridge(cpu, address, _size, _data):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == 0x5D01EC:
            nonlocal allocated
            assert r0 == 0x50
            result = rows + allocated * 0x80
            allocated += 1
        elif address == 0x5D04CC:
            assert (r2, r3) == (RATE, 0)
            result = pair(r0, r1) // RATE
            cpu.reg_write(regs[1], 0)
        elif address == 0x20CB20:
            # Supply vector storage while retaining the app's append order.
            first, end, _ = get(r0, 3)
            if not first:
                first = end = export
            put(end, get(r1)[0])
            put(r0, first, end + 4, first + 0x40)
            result = 0
        elif address == 0x20C314:
            first, end = get(r1, 2)
            for address in range(first, end, 4):
                row = get(address)[0]
                observed.append([*get(row + 0x30, 3), get(row + 0x20)[0]])
            result = 0
        elif address in (0x3A1280, 0x5D01CC, 0x5D045C, 0x5D047C):
            result = 0
        else:
            return
        cpu.reg_write(regs[0], result)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def call(address, *args, stack_args=()):
        put(stack, *stack_args, 0, 0, 0)
        arm.reg_write(UC_ARM_REG_SP, stack)
        arm.reg_write(UC_ARM_REG_LR, sentinel | 1)
        for reg, value in zip(regs, (*args, 0, 0, 0, 0)):
            arm.reg_write(reg, value & 0xFFFFFFFF)
        arm.emu_start(address | 1, sentinel, count=3000)
        assert arm.reg_read(UC_ARM_REG_PC) == sentinel

    def observe(elapsed, guid, deck_id, active=True):
        stamp = origin + elapsed
        call(0x20CC54, recorder, stamp, stamp >> 32, guid[0], stack_args=(guid[1], deck_id, active))

    hook = arm.hook_add(UC_HOOK_CODE, bridge)
    try:
        observe(0, GUID_A, 7)
        observe(RATE, GUID_A, 7, not inverted)
        observe(RATE, GUID_B, 8)
        observe(2 * RATE, (0x1111, 0xCAFE), 9)
        observe(3 * RATE, GUID_A, 7)
        observe(5 * RATE, GUID_A, 7)
        observe(5 * RATE + 1, GUID_A, 7)
        observe(6 * RATE + 1, GUID_B, 8)
        observe(8 * RATE + 1, GUID_A, 7)
        if reload:
            observe(9 * RATE, GUID_A, 10)
            observe(14 * RATE + 1, GUID_A, 10)
        call(0x20CE58, recorder, 0)
    finally:
        arm.hook_del(hook)
    expected = [[*GUID_A, 7, 3 if inverted else 0], [*GUID_B, 8, 1]]
    if reload:
        expected.append([*GUID_A, 10, 9])
    assert observed == expected, (observed, expected)
    return {"origin": origin, "restart_first_interval": inverted, "reload": reload, "xml_rows": observed}


if __name__ == "__main__":
    print(json.dumps([replay(*case) for case in product((0, (1 << 32) - RATE), (False, True), (False, True))], indent=2))
