"""Replay TDJ1 grid reset followed by a periodic write or grid exit."""

from itertools import product
from struct import pack, unpack

from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_grid_tap_write import call, clear_message, conversions, ret, words
from arm_hotcue_launch import arm, deck, entries, get, message, pair, peer, put, regs, root, sentinel
from arm_s4mk2_grid_tempo import float_word


def replay(side, original_bpm, pending, expected_origin, poll_first, live=None, shared_clock=None, commands=None):
    controllers = (root + 0x6000, root + 0x6200)
    selected, other = controllers[side], controllers[1 - side]
    selected_deck, other_deck = (deck, peer)[side], (deck, peer)[1 - side]
    notices = root + 0x6700
    detected_origin, edited_origin = 8820, 9800
    detected_bpm = float_word(120)
    saved_tempo, saved_origin = float_word(original_bpm), edited_origin
    arm.mem_write(root, bytes(0x8000))
    put(root + 0x7F4, entries, entries + 8)
    put(root + 0x81C, root + 0x6800, root + 0x6900)
    put(entries, *controllers)
    put(controllers[0], deck)
    put(controllers[1], peer)
    put(selected + 8, 10, 1)
    put(selected + 0x14, notices, notices, notices + 32)
    put(selected + 0x2C, *words(27_500_000))
    put(selected + 0x48, *words(pending))
    put(other + 0x48, *words(24680))
    put(deck, 0x7A2B70, 0, 1, 0)
    put(peer, 0x7A2B70, 0, 2, 1)
    writes, voice_calls, continuations = [], [], []
    voice, voice_array = root + 0x7100, root + 0x7500
    position = 171_000
    reference_voice, reference_array = root + 0x7300, root + 0x7510
    clock_address = root + 0xA98
    if shared_clock is not None:
        put(clock_address, *words(500_000), *words(160_000), float_word(128))
        put(root + 0x804, *words(shared_clock))
        put(reference_array, reference_voice)
        put(other_deck + 0x30, reference_array, reference_array + 4)
        put(reference_voice + 0xC, 4, 5)
        put(reference_voice + 0xBC, 4, 5, float_word(128), 0, *words(12_000), *words(-1))
        arm.mem_write(other_deck + 0x14, bytes((1,)))
        arm.mem_write(other_deck + 0xC1, bytes((1,)))
        arm.mem_write(other_deck + 0x1A4, bytes((1,)))
        arm.mem_write(reference_voice + 0x4C, bytes((1,)))
    if live is not None:
        synced, loop = live
        put(voice_array, voice)
        put(selected_deck + 0x30, voice_array, voice_array + 4)
        put(voice + 0xC, 3, 5)
        put(voice + 0xBC, 3, 5, detected_bpm, saved_tempo, *words(detected_origin), *words(edited_origin))
        arm.mem_write(selected_deck + 0x14, bytes((synced, loop)))
        arm.mem_write(selected_deck + 0xC1, bytes((1,)))
        arm.mem_write(voice + 0x4C, bytes((1,)))
        if loop:
            put(selected_deck + 0x1C, *words(168_000), *words(184_000))

    def beat_ticks(voice_address, source):
        bpm = unpack("<f", pack("<I", get(voice_address + 0xC8)[0] or get(voice_address + 0xC4)[0]))[0]
        phase = pair(*get(voice_address + 0x160, 2))
        return int((source - phase) / 10_000_000 * 4096 * bpm / 60 + 0.5)

    def bridge(cpu, address, _size, _data):
        nonlocal saved_tempo, saved_origin, position
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == 0x512C4:
            cpu.reg_write(regs[0], root)
            return
        if address == 0x181A1C:
            put(r0, 3 if r1 == selected_deck else 4, 5)
        elif address == 0x1CA1C0:
            assert (r1, r2) == (3, 5)
            put(r3, r1, r2)
            put(r3 + 8, detected_bpm, saved_tempo, *words(detected_origin), *words(saved_origin))
            cpu.reg_write(regs[0], 1)
        elif address == 0x1C5F16:
            assert r0 == root + 0x6D8 and r2 == 1
            saved_tempo = get(r1 + 0xC)[0]
            saved_origin = pair(*get(r1 + 0x18, 2))
            assert get(r1 + 0x10, 2) == words(detected_origin)
            writes.append((saved_tempo, saved_origin))
        elif address == 0x173830:
            if shared_clock is not None:
                return
            cpu.reg_write(regs[0], detected_bpm)
        elif address == 0x173838:
            if shared_clock is not None:
                return
        elif address in (0x2184BA, 0x218414):
            cpu.reg_write(regs[0], float_word(1))
        elif address == 0x17ECD0:
            effective = pair(*get(r1 + 0x18, 2))
            voice_calls.append((r0, detected_origin if effective == -1 else effective))
            if live is not None:
                return
        elif address == 0x5D055C:
            cpu.reg_write(regs[0], float_word(pair(r0, r1)))
        elif address in (0x5D04CC, 0x5D05CC):
            dividend, divisor = pair(r0, r1), pair(r2, r3)
            quotient = abs(dividend) // abs(divisor)
            if (dividend < 0) != (divisor < 0):
                quotient = -quotient
            value = quotient if address == 0x5D04CC else dividend - quotient * divisor
            for register, word in zip(regs, words(value)):
                cpu.reg_write(register, word)
        elif address == 0x18F638:
            cpu.reg_write(regs[0], 0)
        elif address == 0x17AB48:
            assert r0 in (voice, reference_voice)
            put(r2, *words(source_before if r0 == voice else reference_source))
            put(r3, 0, 0)
        elif address == 0x176450:
            assert r0 in (voice, reference_voice)
            if shared_clock is None:
                put(r3, *words(position))
            else:
                source = source_before if r0 == voice else reference_source
                put(r3, *words(beat_ticks(r0, source)))
        elif address in (0x1791E0, 0x179638):
            assert r0 == voice
            args = get(cpu.reg_read(UC_ARM_REG_SP), 6)
            position = pair(*args[4:6] if address == 0x179638 else args[:2])
            continuations.append((address, position, pair(r2, r3)))
            if commands is not None:
                commands.append((address, pair(r2, r3), args))
        elif address == 0x2A4D8:
            cpu.reg_write(UC_ARM_REG_PC, 0x2A5C9)
            return
        elif address == 0x5D01EC:
            cpu.reg_write(regs[0], root + 0x7000)
        elif address == 0x59638:
            cpu.reg_write(UC_ARM_REG_PC, sentinel | 1)
            return
        ret(cpu)

    # Supply the database, host runtime and UI queue. Track and voice callbacks expose the new grid.
    hooks = (
        0x512C4, 0x181A1C, 0x1CA1C0, 0x1C5F16, 0x17ECD0, 0x1820C8, 0x173830, 0x173838, 0x17F468,
        0x47F80, 0x61058, 0x3E790, 0x490B0, 0x40B68, 0x1C9A6C, 0x4FFC8, 0x5D045C, 0x5D047C,
        0x2A168, 0x60890, 0x244E0, 0x3B2290, 0x2A4D8, 0x5D01EC, 0x3A136A, 0x3A1752, 0x3B26B0,
        0x17FE44, 0x59638, 0x5D055C, 0x5D05CC, 0x18F638, 0x176450, 0x176E10, 0x1791E0, 0x179638,
        0x17DC78, 0x2184BA, 0x218414, 0x17C880, 0x17AB48, 0x5D04CC, 0x331A7C, 0x42EE18,
    )
    patches = {**dict.fromkeys(hooks, bridge), **conversions, 0x5D0F9C: clear_message}

    def send(kind):
        arm.ctl_flush_tb()
        call(0x32D2E2, message, kind, patches=patches)
        if kind == 0x38:
            call(0x32D326, message, 1, side + 1, patches=patches)
        else:
            call(0x32D326, message, 2, side, patches=patches)
        call(0x51290, root, message, patches=patches, instruction_limit=12_000)

    def source_time(beat_ticks, voice_address=voice):
        result = root + 0x7600
        arm.ctl_flush_tb()
        call(0x176368, result, voice_address, *words(beat_ticks), patches=patches)
        return pair(*get(result, 2))

    if shared_clock is not None:
        arm.ctl_flush_tb()
        call(0x175928, reference_voice, reference_voice + 0xBC, patches=patches)
        reference_source = source_time(190_000, reference_voice)
        reference_before = bytes(arm.mem_read(reference_voice + 0xBC, 0xB0))
        clock_before = get(clock_address, 5)
    if live is not None:
        arm.ctl_flush_tb()
        call(0x175928, voice, voice + 0xBC, patches=patches)
        source_before = source_time(position)
        loop_before = [
            source_time(pair(*get(selected_deck + offset, 2))) for offset in (0x1C, 0x24)
        ] if loop else []

    send(0x38)
    assert (saved_tempo, saved_origin) == (detected_bpm, -1)
    assert get(selected + 8)[0] == 10
    assert pair(*get(selected + 0x48, 2)) == pending
    assert voice_calls[-2:] == [(deck, detected_origin), (peer, detected_origin)]
    if shared_clock is not None:
        expected_call = 0x179638 if loop else 0x1791E0
        next_beat = (shared_clock + 4095) // 4096 * 4096
        first_clock = shared_clock + 105
        expected_count = 2 if original_bpm == 120 else 4
        assert [item[0] for item in continuations] == [expected_call] * expected_count
        assert [item[2] for item in continuations] == [first_clock, next_beat] * (expected_count // 2)
        if original_bpm == 120:
            expected_target = next_beat
        elif next_beat == 176128:
            expected_target = 143360
        else:
            expected_target = 152597 if loop else 139264
        assert [item[1] for item in continuations[1::2]] == [expected_target] * (expected_count // 2)
        assert get(clock_address, 5) == clock_before
        assert pair(*get(root + 0x804, 2)) == shared_clock
        assert bytes(arm.mem_read(reference_voice + 0xBC, 0xB0)) == reference_before
        assert source_time(190_000, reference_voice) == reference_source
        if commands is None:
            print(side, original_bpm, loop, shared_clock, [item[1:] for item in continuations])
        return

    if live is not None:
        expected_call = 0x179638 if loop else 0x1791E0
        assert continuations and all(item[0] == expected_call for item in continuations)
        assert abs(source_time(position) - source_before) <= 611
        for offset, before in zip((0x1C, 0x24), loop_before):
            assert abs(source_time(pair(*get(selected_deck + offset, 2))) - before) <= 611
        return

    reset_write_count = len(writes)
    if poll_first:
        send(0x7E)
        if abs(pending) > 100000:
            assert writes[-1] == (detected_bpm, expected_origin)
            assert pair(*get(selected + 0x48, 2)) == 0
        else:
            assert len(writes) == reset_write_count
            assert pair(*get(selected + 0x48, 2)) == pending
    send(0x9E)
    assert get(selected + 8)[0] == 1
    assert writes[reset_write_count:] == [(detected_bpm, expected_origin)]
    assert voice_calls[-2:] == [(deck, expected_origin), (peer, expected_origin)]
    assert get(other + 8)[0] == 0 and pair(*get(other + 0x48, 2)) == 24680


if __name__ == "__main__":
    for side, tempo, (pending, expected), poll_first in product(
        (0, 1), (120, 144), ((3333, 8835), (-3333, 8805), (140000, 9437), (-140000, 8203)), (False, True)
    ):
        replay(side, tempo, pending, expected, poll_first)
    print("32 reset sequences preserved the signed platter correction until a periodic write or exit.")
    for side, tempo, synced, loop in product((0, 1), (120, 144), (False, True), (False, True)):
        replay(side, tempo, 3333, 8835, False, live=(synced, loop))
    print("16 playing reset sequences preserved the source time and loop bounds within half a grid tick.")
    for side, tempo, loop, clock in product((0, 1), (120, 144), (False, True), (171000, 172032, 172500)):
        replay(side, tempo, 3333, 8835, False, live=(True, loop), shared_clock=clock)
    print("24 two-voice resets kept the shared clock and reference voice unchanged and scheduled beat alignment.")
