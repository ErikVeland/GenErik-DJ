"""Verify sequential S4 phase writes against the archived origin writer."""

from itertools import product

from unicorn.arm_const import UC_ARM_REG_PC

from arm_grid_tap_record import write_record
from arm_grid_tap_release import f32, float_word
from arm_grid_tap_write import call, conversions, ret
from arm_hotcue_launch import arm, deck, entries, pair, put, regs, root, sentinel


def numbered_interval(ordinal, bpm, rate):
    arm.mem_write(root, bytes(0x8000))
    put(root + 0x7F4, entries, entries + 4)
    put(entries, entries + 8)
    put(entries + 8, deck)
    put(deck + 8, 2)
    result = []

    def bridge(cpu, address, _size, _context):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == 0x181A1C:
            put(r0, 3, 5)
        elif address == 0x1CA1C0:
            assert (r1, r2) == (3, 5)
            put(r3 + 8, float_word(bpm), 0, 88_200, 0, -1, -1)
            cpu.reg_write(regs[0], 1)
        elif address == 0x17000C:
            cpu.reg_write(regs[0], float_word(rate))
        else:
            assert (r0, r1) == (root, 2)
            result.append(pair(r2, r3))
            cpu.reg_write(UC_ARM_REG_PC, sentinel | 1)
            return
        ret(cpu)

    hooks = {address: bridge for address in (0x181A1C, 0x1CA1C0, 0x17000C, 0x5B030)}
    call(0x5B5F0, root, 2, ordinal, patches={**conversions, **hooks})
    assert len(result) == 1
    return result[0]


if __name__ == "__main__":
    for first, residual, expected_first, expected_final in (
        (106666, -3333, 88670, 88655),
        (-106666, -6666, 87730, 87701),
        (120000, 6666, 88729, 88758),
        (-113333, -3333, 87700, 87685),
    ):
        origin = write_record(120, 88200, -1, first)
        final = write_record(120, 88200, origin, residual)
        combined = write_record(120, 88200, -1, first + residual)
        assert (origin, final) == (expected_first, expected_final), (first, residual, origin, final)
        assert final != combined, (first, residual, final, combined)
        print(first, residual, origin, final, combined)
    print("4 two-write cases preserved the intermediate 44.1 kHz record.")

    for interval, expected in ((106666, 9290), (-3333, 8805)):
        assert write_record(120, 8820, -1, interval) == expected
        assert write_record(120, 2205, 8820, interval) == expected
        assert write_record(120, 8820, 2205, interval) != expected
        print(interval, expected)
    print("6 origin selections verified detected origins and manual overrides.")

    for bpm, rate, ordinal in product((120, 123.45, 147), (44_100, 48_000), range(4)):
        period = int(60 / f32(bpm) * 10_000_000)
        frames = int(period / 10_000_000 * rate + 0.5)
        expected = int(frames * ordinal / rate * 10_000_000)
        assert numbered_interval(ordinal, bpm, rate) == expected
    first = write_record(120, 88200, -1, 106666)
    numbered = write_record(120, 88200, first, numbered_interval(2, 120, 48_000))
    final = write_record(120, 88200, numbered, -3333)
    assert (first, numbered, final) == (88670, 132770, 132755)
    print("24 numbered intervals and the periodic, pad and exit origin sequence passed.")
