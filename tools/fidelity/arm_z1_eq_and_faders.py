"""Replay the original Z1 EQ, trim, volume and crossfader message builders."""
from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_channel_filter import as_float, float_word
from arm_deck_trim import DeckTrim
from arm_hotcue_launch import arm, get, put, regs
from arm_s4mk2_cue_mix import divide_signed
from compare_key_lock import ArchiveStretch

TRIM = (0x15B8F4, 0x15B964)
VOLUME = (0x15BB8C, 0x15BBFC)
EQ = ((0x15BC6C, 0x15BCFE, 0x15BD90), (0x15BE22, 0x15BEB4, 0x15BF46))
CROSSFADER = 0x15B9D4


def replay(archive):
    action, mapping, positions, sink, vtable, callback, field, message = (
        archive.allocate(0x100) for _ in range(8)
    )
    put(action + 4, mapping)
    put(mapping + 0x24, positions)
    put(mapping + 0x80, sink)
    put(sink, vtable)
    put(vtable + 0x18, callback | 1)
    emitted = []

    def collect(cpu, _address, _size, _context):
        emitted.append(bytes(cpu.mem_read(cpu.reg_read(regs[1]), 0xCC)))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def dispatch(address, value, tag):
        emitted.clear()
        put(field, value)
        archive.call(address, action, field)
        command, = emitted
        arm.mem_write(message, command)
        assert get(message)[0] == tag

    def read(key, getter=0x32DA30):
        archive.call(getter, message, key, field)
        assert arm.reg_read(regs[0]) == 1
        return get(field)[0]

    hook = arm.hook_add(UC_HOOK_CODE, collect, begin=callback, end=callback)
    archive.imports[0x5D04CC] = divide_signed
    trim_renderer = DeckTrim()
    trim_renderer.reset()
    try:
        cases = 0
        for step in range(4096):
            position = float_word(step / 4095)
            for deck, callbacks in enumerate(EQ):
                # Distinct values reveal the L/H/M message order and which band changed.
                initial = (float_word(0.125), float_word(0.75), float_word(0.375))
                put(positions + 4 * (1 + deck * 5), *initial)
                for band, address in enumerate(callbacks):
                    dispatch(address, position, 0x55)
                    assert read(2, 0x32D996) == deck and read(0x4D, 0x32D996) == 3
                    expected = list(initial)
                    expected[band] = position
                    assert [read(key) for key in (0x47, 0x48, 0x46)] == expected
                    cases += 1

                dispatch(TRIM[deck], position, 0xD)
                assert read(2, 0x32D996) == deck and read(7) == float_word(2 * as_float(position))
                dispatch(VOLUME[deck], position, 0xF)
                assert read(2, 0x32D996) == deck and read(7) == position
                cases += 2

            dispatch(CROSSFADER, position, 0x1A)
            assert read(8) == float_word(2 * as_float(position) - 1)
            cases += 1

        for deck, position in product(range(2), (0, 0.25, 0.5, 0.75, 1)):
            dispatch(TRIM[deck], float_word(position), 0xD)
            gain = as_float(read(7))
            assert trim_renderer.set_trim(gain) == 2 * position
            trim_renderer.render_trim(64)
            left, right = trim_renderer.render_trim(64)
            level = int(gain * trim_renderer.unity / 8)
            assert left == (level,) * 64 and right == (-level,) * 64
        print(f"{cases:,} mixer messages and ten stereo trim renders passed.")
    finally:
        arm.hook_del(hook)


if __name__ == "__main__":
    ref = ArchiveStretch(b"")
    try:
        replay(ref)
    finally:
        ref.accelerate.close()
