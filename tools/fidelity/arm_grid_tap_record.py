"""Replay the waveform tap using TDJ1's renderer clock and saved grid record."""

from itertools import product
import json

from arm_grid_tap_release import f32, float_word, release, wave
from arm_grid_tap_write import CLOCK_RATE, ENGINE_DECK_ID, call, conversions, engine_route, ret, translate, words
from arm_hotcue_launch import arm, deck, entries, get, pair, regs, root, sentinel, stack, put
from unicorn.arm_const import UC_ARM_REG_PC


def waveform_period(bpm):
    arm.mem_write(wave, bytes(0x400))
    # The render invalidation writes to each waveform layer's tile record.
    for offset in range(0xD0, 0xE4, 4):
        put(wave + offset, wave + 0x300)

    def skip_renderer(cpu, _address, _size, _data):
        ret(cpu)

    call(0xE4818, wave, float_word(bpm), 0, 0, patches={**conversions, 0xE0FC8: skip_renderer})
    return pair(*get(wave + 0x108, 2))


def write_record(bpm, detected, manual, interval):
    arm.mem_write(root, bytes(0x8000))
    put(root + 0x7F4, entries, entries + 4)
    put(entries, entries + 8)
    put(entries + 8, deck)
    put(deck + 8, ENGINE_DECK_ID)
    no_guide = root + 0x9000
    put(no_guide, 0, 0)
    put(stack, 0, 0, no_guide, no_guide, no_guide)
    result = []

    def bridge(cpu, address, _size, _data):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == 0x181A1C:
            put(r0, 3, 5)
        elif address == 0x1CA1C0:
            assert (r1, r2) == (3, 5)
            put(r3 + 8, float_word(bpm), 0, *words(detected), *words(manual))
            cpu.reg_write(regs[0], 1)
        elif address == 0x1C5F16:
            assert r0 == root + 0x6D8 and r2 == 1
            result.append(pair(*get(r1 + 0x18, 2)))
            cpu.reg_write(UC_ARM_REG_PC, sentinel | 1)
            return
        ret(cpu)

    hooks = {addr: bridge for addr in (0x5D045C, 0x181A1C, 0x1CA1C0, 0x1C5F16)}
    call(0x5B030, root, ENGINE_DECK_ID, *words(interval), patches={**conversions, **hooks})
    assert len(result) == 1
    return result[0]


def main():
    results = []
    for width, bpm, origin in product(
        (624, 800, 936), (40.17, 110.16, 120, 122.44902801513672, 123.45, 147, 160), (-12_345, 0, 1, 88_201),
    ):
        period = waveform_period(bpm)
        assert period == int(f32(60 / f32(bpm)) * CLOCK_RATE)
        span = 6 * 60 / bpm * CLOCK_RATE
        origin_ticks = int(origin / 44_100 * CLOCK_RATE)
        center = origin_ticks + 2 * period
        edges = [width * 155 / 936] + [width * cut / 6 for cut in range(1, 6)]
        points = sorted({edge + offset for edge, offset in product(edges, (-1.25, -0.5, 0, 0.5, 1.25))})
        for x in points:
            source, interval = release(x, width, period, span, center, False)
            written = None
            if interval is not None:
                assert translate(0x94, source, interval, None, False) == {"interval": interval, "deck": ENGINE_DECK_ID}
                route = engine_route()
                if interval:
                    assert route["argument"] == interval
                    written = write_record(bpm, origin, -1, interval)
                    assert written == write_record(bpm, 66_123, origin, interval)
                    assert written == int((origin_ticks + interval) / CLOCK_RATE * 44_100 + 0.5)
                else:
                    assert route is None
            results.append([width, bpm, origin, x, interval, written])
    print(json.dumps({"settled": results}, indent=2))


if __name__ == "__main__":
    main()
