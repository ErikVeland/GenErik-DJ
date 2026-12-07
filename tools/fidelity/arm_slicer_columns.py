"""Replay TDJ1's horizontal slice boundaries and contact lookup."""

from itertools import product
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, get, put, regs, root
from arm_stored_loop_recall import call


def replay(width, origin, row_ratio):
    widget = root + 0x1000
    vtable = root + 0x2000
    columns = root + 0x3000
    rows = root + 0x4000
    point = root + 0x5000
    result = point + 8
    get_origin, get_width, get_height = 0x7EC000, 0x7EC004, 0x7EC008
    arm.mem_write(widget, bytes(0x128))
    put(widget, vtable)
    put(vtable + 0x18, get_origin | 1, 0, get_width | 1, get_height | 1)
    put(widget + 0xD0, 3, 8, rows, rows, rows + 32, columns, columns, columns + 72)
    arm.mem_write(widget + 0x110, pack("<d", row_ratio))

    def viewport(cpu, address, _size, _data):
        if address == get_origin:
            cpu.mem_write(cpu.reg_read(regs[0]), pack("<ff", origin, 8))
        else:
            value = width if address == get_width else 144
            cpu.reg_write(regs[0], unpack("<I", pack("<f", value))[0])
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hook = arm.hook_add(UC_HOOK_CODE, viewport, begin=get_origin, end=get_height)
    try:
        call(0xE6F18, widget)
    finally:
        arm.hook_del(hook)

    step = (width - 1) / 8
    boundaries = tuple(origin + step * index for index in range(9))
    assert get(widget + 0xE4, 2) == (columns, columns + 72)
    assert unpack("<9d", arm.mem_read(columns, 72)) == boundaries

    def hit_at(x):
        arm.mem_write(point, pack("<ff", x, 80))
        call(0xE7CE4, result, widget, point)
        return get(result)[0]

    cases = [(origin - 0.125, 0), (boundaries[-1], 0), (boundaries[-1] + 0.125, 7)]
    for index, boundary in enumerate(boundaries[:-1]):
        cases.extend(((boundary, index), (boundary + step / 2, index), (boundary + step - 0.125, index)))
    for x, index in cases:
        assert hit_at(x) == index, (width, origin, row_ratio, x, index)
    return len(cases)


if __name__ == "__main__":
    cases = sum(replay(*viewport) for viewport in product((512, 768, 1024, 1112), (0, 13.5), (1, 0.5)))
    print(f"{cases} archived horizontal slice contact cases passed")
