"""Replay the settled grid tap from screen point to the saved origin."""

from itertools import product
import json
from struct import pack, unpack

from arm_grid_tap_write import (
    CLOCK_RATE, call, clear_message, conversions, engine_route, ret, translate, words, write_origin,
)
from arm_hotcue_launch import arm, get, pair, put, regs, root, sentinel, stack
from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_R6, UC_ARM_REG_R7


wave, deck, guide, delegate, table, frame, scratch = range(root, root + 0x7000, 0x1000)
position_fn, width_fn, guide_fn, deck_fn, publish_fn = range(root + 0x8000, root + 0x8050, 0x10)


def float_word(value):
    return unpack("<I", pack("<f", value))[0]


def f32(value):
    return unpack("<f", pack("<f", value))[0]


def release(x, width, period, span, center, moved):
    arm.mem_write(root, bytes(0x8000))
    put(wave, table)
    put(table + 0x18, position_fn | 1, 0, width_fn | 1)
    put(wave + 0xF0, *words(center), float_word(0.5))
    put(wave + 0x100, *words(int(span / width)), *words(period))
    put(wave + 0x1C4, float_word(1))
    put(deck, table + 0x100)
    put(table + 0x154, deck_fn | 1)
    put(deck + 0x10C, wave)
    put(deck + 0x468, guide)
    put(deck + 0x4C0, 10)
    put(deck + 0xD0, delegate)
    arm.mem_write(deck + 0x1BC, bytes([moved]))
    put(guide + 0x100, table + 0x200)
    put(table + 0x200, table + 0x210)
    put(table + 0x228, guide_fn | 1)
    put(delegate, table + 0x300)
    put(table + 0x308, publish_fn | 1)
    put(frame + 8, scratch, 9)
    put(scratch, float_word(x))

    def geometry(cpu, address, _size, _data):
        if address == position_fn:
            put(cpu.reg_read(regs[0]), 0, 0)
        elif address == guide_fn:
            put(cpu.reg_read(regs[0]), float_word(f32(155 / 936) * f32(width)), 0)
        else:
            cpu.reg_write(regs[0], float_word(width) if address == width_fn else 2)
        ret(cpu)

    layout = {addr: geometry for addr in (position_fn, width_fn, guide_fn, deck_fn)}
    call(0xE50C8, scratch + 8, wave, float_word(x), patches=layout)
    source = pair(*get(scratch + 8, 2))
    put(stack + 0xC, *words(source))
    arm.reg_write(UC_ARM_REG_R6, deck)
    arm.reg_write(UC_ARM_REG_R7, frame)
    packet = []

    def capture(cpu, address, _size, _data):
        if address == publish_fn:
            packet.append(bytes(cpu.mem_read(cpu.reg_read(regs[1]), 0xCC)))
        cpu.reg_write(UC_ARM_REG_PC, sentinel | 1)

    call(0xF5A30, patches={
        **layout, **conversions, 0x5D0F9C: clear_message,
        publish_fn: capture, 0xF5B6C: capture,
    })
    if not packet:
        return source, None
    arm.mem_write(scratch + 0x100, packet[0])
    assert get(scratch + 0x100) == (0x94,)
    call(0x32DC90, scratch + 0x100, 0x1A, scratch + 0x200)
    assert arm.reg_read(regs[0]) == 1
    return source, pair(*get(scratch + 0x200, 2))


def main():
    results = []
    for width, bpm, center in product((624, 800, 936), (120, 147, 160), (-123_000, 100_032_000)):
        period = int(60 / bpm * CLOCK_RATE)
        span = 6 * 60 / bpm * CLOCK_RATE
        edges = [width * 155 / 936] + [width * cut / 6 for cut in range(1, 6)]
        points = sorted({edge + offset for edge, offset in product(edges, (-1.25, -0.5, 0, 0.5, 1.25))})
        for x in points:
            source, interval = release(x, width, period, span, center, False)
            if interval is not None:
                message = translate(0x94, source, interval, None, False)
                assert message == {"interval": interval, "deck": 2}
                route = engine_route()
                if interval:
                    assert route["argument"] == interval
                else:
                    assert route is None
            for rate in (44_100, 48_000):
                origin = write_origin(center, interval, rate) if interval else None
                results.append([width, bpm, center, x, interval, origin, rate])
    for x in (220, 325, 635, 779):
        assert release(x, 936, 5_000_000, 30_000_000, 100_000_000, True)[1] is None
    print(json.dumps({"settled": results, "moved": 4}, indent=2))


if __name__ == "__main__":
    main()
