"""Replay the TDJ1 S4 MK2 transport lamps through the accessory report writer."""

from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_D8, UC_ARM_REG_D13, UC_ARM_REG_D15, UC_ARM_REG_LR, UC_ARM_REG_PC
from unicorn.arm_const import UC_ARM_REG_R4, UC_ARM_REG_R6, UC_ARM_REG_R8, UC_ARM_REG_R10, UC_ARM_REG_R11, UC_ARM_REG_SP

from arm_channel_filter import float_word
from arm_hotcue_launch import arm, get, put, regs, sentinel, stack
from arm_scratch_release_cache import increment, words
from compare_key_lock import ArchiveStretch, long_word


def verify_stripe_release(archive, controller, deck, voice, entries, engine, mapping, set_deck, transport):
    binding, listener, bits, contact, reply, field, queue = (
        archive.allocate(size) for size in (8, 0x80, 8, 4, 0xCC, 4, 256 * 0xCC)
    )
    rate_word, unwind = (archive.allocate(size) for size in (4, 0x200))
    provider = get(0x798124)[0]
    saved_provider = bytes(arm.mem_read(provider, 0xDC))
    put(binding + 4, listener)
    put(listener + 0x30, bits)
    motion_targets, preview_requests = [], []
    initial_cursor = 100_000_000
    parked_cursor = initial_cursor + 2_500_000
    put(engine + 0x7F8, entries + 4)
    put(engine + 0xA98, 0, 0, 0, 0, float_word(120))
    put(rate_word, float_word(2))

    def bridge(cpu, address, _size, _context):
        if address == 0x2A4D8:
            # Skip the mode notification allocation. Keep the mode write and return path.
            cpu.reg_write(UC_ARM_REG_PC, 0x2A5C9)
            return
        if address == 0x33BB0:
            # The archive has stored the anchor. Skip the UI notification.
            cpu.reg_write(UC_ARM_REG_PC, 0x33C5B)
            return
        if address == 0x17AB48:
            # Supply the active voice report used to anchor the stripe.
            cursor = parked_cursor if cpu.reg_read(UC_ARM_REG_LR) == 0x18196F else initial_cursor
            put(cpu.reg_read(regs[2]), *words(cursor))
            put(cpu.reg_read(regs[3]), 0, 0)
        if address == 0x34BA8:
            motion_targets.append(long_word(*get(cpu.reg_read(regs[1]), 2)))
        if address == 0x1808FE:
            # Supply the render schedule output. This replay measures input and lights.
            preview_requests.append(long_word(*get(cpu.reg_read(regs[3]), 2)))
            put(get(cpu.reg_read(UC_ARM_REG_SP) + 4)[0], 0, 0)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hooks = [
        arm.hook_add(UC_HOOK_CODE, bridge, begin=address, end=address)
        for address in (0x2A4D8, 0x17AB48, 0x33BB0, 0x34BA8, 0x1808FE, 0x352E4, 0x17B118, 0x18E3B0, 0x179524)
    ]
    arm.mem_write(controller + 0xBD, b"\1")

    def cue_level(side):
        set_deck(side, 1, 0, 0, 0, 0, 0, phase=1)
        put(stack + 0x3C, side, engine, mapping + 0x90, 0)
        arm.reg_write(UC_ARM_REG_SP, stack)
        arm.emu_start(0x4A527, 0x4A550, count=100)
        assert arm.reg_read(UC_ARM_REG_PC) == 0x4A550
        return transport(side)[0][2]

    def send_packets(side, first, expected, shifted=None):
        assert get(provider + 0x10)[0] == first + len(expected)
        for index, kind in enumerate(expected, start=first):
            message = queue + index * 0xCC
            assert get(message)[0] == kind
            archive.call(0x32D996, message, 2, field)
            assert arm.reg_read(regs[0]) == 1 and get(field)[0] == side
            if shifted is not None and kind in (0xB0, 0xB2):
                archive.call(0x32DBF6, message, 0x39, field)
                assert arm.reg_read(regs[0]) == 1 and get(field)[0] & 0xFF == shifted
            archive.call(0x2A710, controller, message, entries, reply)

    def move(side, delta, held):
        cursor = long_word(*get(controller + 0x2C, 2))
        before = get(provider + 0x10)[0]
        put(provider + side * 24 + 0x78, delta)
        archive.call(0x148344, provider, side, rate_word)
        message = queue + before * 0xCC
        archive.call(0x32DBF6, message, 0x3A, field)
        assert arm.reg_read(regs[0]) == 1 and get(field)[0] & 0xFF == held
        send_packets(side, before, [0xB1])
        assert motion_targets.pop() == cursor + delta * (500_000 if held else 100_000)
        assert preview_requests.pop() == 4 * 4096
        assert get(controller + 8)[0] == 5 and cue_level(side) == 54

    try:
        for side, shift_at_lift, rate in product((0, 1), (0, 1), (-3.001, -3, 0, 3, 3.001)):
            callback = (0x1591C6, 0x159240)[side]
            arm.mem_write(provider, bytes(0xDC))
            put(provider + 8, queue, 0, 0)
            put(deck + 8, 100 + side)
            arm.mem_write(deck + 0xC1, b"\1\0\0")
            arm.mem_write(voice + 0x4C, b"\1")
            put(controller + 8, 1, 1)
            put(controller + 0x2C, 0, 0)
            put(bits, 1 << 27 if side == 1 else 0, 1 << 3 if side == 0 else 0)
            put(contact, 1)
            archive.call(callback, binding, contact)
            send_packets(side, 0, [0xB0], 1)
            assert get(controller + 8)[0] == 5 and cue_level(side) == 54
            assert long_word(*get(controller + 0x2C, 2)) == initial_cursor
            move(side, -2, 1)

            before = get(provider + 0x10)[0]
            put(provider + side * 24 + 0x40, float_word(rate))
            put(bits, shift_at_lift << 27 if side == 1 else 0, shift_at_lift << 3 if side == 0 else 0)
            put(contact, 0)
            archive.call(callback, binding, contact)
            lift = [0xB2, 0x26] if abs(rate) <= 3 else [0xB2]
            send_packets(side, before, lift, shift_at_lift)
            assert get(controller + 8)[0] == 5 and cue_level(side) == 54

            move(side, 1, 0)

            message = queue + 5 * 0xCC
            archive.call(0x32D2E2, message, 0x17)
            archive.call(0x32D2D0, reply)
            archive.call(0x2A710, controller, message, entries, reply)
            assert get(controller + 8)[0] == 1 and cue_level(side) == 6
            assert get(reply)[0] == 0xB5
            assert arm.mem_read(voice + 0x4C, 1) == b"\1"

            arm.mem_write(stack + 0x1204, bytes(arm.mem_read(reply, 0xCC)))
            arm.reg_write(UC_ARM_REG_SP, stack)
            arm.reg_write(UC_ARM_REG_R8, stack + 0xC88)
            arm.reg_write(UC_ARM_REG_R10, unwind)
            arm.reg_write(UC_ARM_REG_R11, engine)
            arm.emu_start(0x57C0B, 0x1819A6, count=1500)
            assert arm.reg_read(UC_ARM_REG_PC) == 0x1819A6
            assert arm.mem_read(deck + 0xC1, 3) == bytes(3)
            assert arm.mem_read(voice + 0x4C, 1) == b"\0"
            assert long_word(*get(deck + 0x44, 2)) == parked_cursor
    finally:
        arm.mem_write(provider, saved_provider)
        for hook in hooks:
            arm.hook_del(hook)
    print("20 stripe navigation sequences, 40 held/released wheel turns and 20 Stop replies passed.")


def verify_loop_clock(archive, deck, engine, set_deck, transport, mapping):
    local, length, sample, clock = (archive.allocate(0x40) for _ in range(4))
    cases = 0
    for side, playing, looped, live, span, phases in product(
        (0, 1), (0, 1), (0, 1), (0, 1), (2048, 4095, 4096, 8192),
        ((2048, 2049), (2049, 2048), (8191, 8192), (18433, 2048), (-2049, 2049)),
    ):
        local_tick, master_tick = phases
        set_deck(side, 1, 0, 0, 0, 0, 0, mode=1)
        arm.mem_write(deck + 0x15, bytes([looped]))
        arm.mem_write(deck + 0xC1, bytes([playing, 0, 0]))
        put(deck + 0x1C, *words(1024), *words(1024 + span))
        archive.call(0x184356, length, deck)
        assert long_word(*get(length, 2)) == span
        # The voice display report keeps the signed phase within a four-beat bar.
        put(stack + 0x80, *words(local_tick))
        arm.reg_write(UC_ARM_REG_SP, stack)
        arm.emu_start(0x17F671, 0x17F68E, count=30)
        assert arm.reg_read(UC_ARM_REG_PC) == 0x17F68E
        local_phase = long_word(arm.reg_read(UC_ARM_REG_R6), arm.reg_read(UC_ARM_REG_R4))
        assert local_phase == local_tick - int(local_tick / 16384) * 16384
        put(local, *words(local_phase))
        put(engine + 0x804, *words(master_tick))
        arm.mem_write(engine + 0x800, bytes([live]))
        put(clock, 0, 0, *words(master_tick + 4096), float_word(120))
        put(stack + 0x1C, local, engine + 0x804, sample, clock)
        put(stack + 0x3C, 0, engine, mapping + 0x90, 0)
        put(stack + 0xBC, *get(length, 2))
        arm.reg_write(UC_ARM_REG_SP, stack)
        arm.reg_write(UC_ARM_REG_D13, 0)
        arm.emu_start(0x4A35D, 0x4A47E, count=1000)
        assert arm.reg_read(UC_ARM_REG_PC) == 0x4A47E
        ticks = long_word(arm.reg_read(UC_ARM_REG_R8), arm.reg_read(UC_ARM_REG_R6))
        expected = local_phase if playing and (not looped or span >= 4096) else master_tick + live * 4096
        assert ticks == expected, (side, playing, looped, live, span, phases, ticks, expected)
        pulse = arm.reg_read(UC_ARM_REG_D8) & 0xFFFFFFFF
        archive.call(0x148E34, mapping + 0x90, side, pulse)
        assert transport(side)[0][2] == (54 if expected < 0 or expected % 4096 <= 2048 else 6)
        cases += 1
    print(f"{cases} loop clock and Cue lamp cases passed.")


def verify_publisher(archive, mapping, set_deck, transport):
    controller, deck, voice, entries, message = (archive.allocate(0x300) for _ in range(5))
    engine = archive.allocate(0x1000)
    put(controller, deck, 0, 1)
    put(deck, 0x7A2B70)
    put(deck + 0x30, voice + 0x100, voice + 0x104)
    put(voice + 0x100, voice)
    put(engine + 0x7F4, entries, entries + 4)
    put(entries, controller)

    def end_at_hook(cpu, _address, _size, _context):
        cpu.reg_write(UC_ARM_REG_PC, sentinel)

    # Stop once platter input writes a mode, or reaches ordinary platter handling.
    hooks = [
        arm.hook_add(UC_HOOK_CODE, end_at_hook, begin=address, end=address)
        for address in (0x2A484, 0x37498, 0x33C5A)
    ]
    try:
        for shifted in (0, 1):
            put(controller + 8, 1)
            arm.mem_write(deck + 0xC1, b"\1")
            arm.mem_write(voice + 0x4C, b"\1")
            archive.call(0x32D2E2, message, 0xB0)
            archive.call(0x32DACA, message, 0x39, shifted)
            archive.call(0x33AF4, controller, message, entries)
            assert get(controller + 8)[0] == (5 if shifted else 1)
    finally:
        for hook in hooks:
            arm.hook_del(hook)

    for side in (0, 1):
        deck_lights = mapping + 0x90 + side * 0x1B8
        for requested, armed, stopping in product((0, 1), repeat=3):
            set_deck(side, 0, 0, 0, 0, 0, 0)
            arm.mem_write(deck + 0xC1, bytes([requested, 0, stopping]))
            arm.mem_write(voice + 0x4C, bytes([armed]))
            archive.call(0x17F274, deck)
            playing = arm.reg_read(regs[0])
            assert playing == (stopping or requested and armed)
            archive.call(0x148D28, mapping + 0x90, side, playing)
            assert transport(side)[0][3] == (127 if playing else 6)

        for mode in (1, 5):
            for ticks in (-1, 0, 1, 2047, 2048, 2049, 4095, 4096, 8192):
                set_deck(side, 1, 0, 0, 0, 0, 0)
                put(controller + 8, mode)
                put(stack + 0x3C, side, engine, mapping + 0x90, 0)
                arm.reg_write(UC_ARM_REG_SP, stack)
                arm.emu_start(0x4A527, 0x4A550, count=100)
                assert arm.reg_read(UC_ARM_REG_PC) == 0x4A550
                assert arm.mem_read(deck_lights + 0x154, 1)[0] == (mode == 5)

                arm.reg_write(UC_ARM_REG_R6, (ticks >> 32) & 0xFFFFFFFF)
                arm.reg_write(UC_ARM_REG_R8, ticks & 0xFFFFFFFF)
                arm.reg_write(UC_ARM_REG_D13, 0)
                arm.reg_write(UC_ARM_REG_D15, float_word(1))
                arm.emu_start(0x4A439, 0x4A47E, count=100)
                assert arm.reg_read(UC_ARM_REG_PC) == 0x4A47E
                pulse = arm.reg_read(UC_ARM_REG_D8) & 0xFFFFFFFF
                bright_half = ticks < 0 or ticks % 4096 <= 2048
                assert pulse == float_word(float(bright_half))
                archive.call(0x148E34, mapping + 0x90, side, pulse)
                assert transport(side)[0][2] == (54 if mode == 5 and bright_half else 6)
    print("Both platter modes, 36 published Cue pulse cases and 16 Play voice states passed.")
    arm.mem_write(voice + 0x4C, b"\1")
    archive.imports[0x5D055C] = lambda low, high, *_: float_word(long_word(low, high))
    archive.imports[0x5D03DC] = increment
    verify_loop_clock(archive, deck, engine, set_deck, transport, mapping)
    verify_stripe_release(archive, controller, deck, voice, entries, engine, mapping, set_deck, transport)


def replay(archive):
    mapping, adapter, buttons, fx, flags, accessory = (archive.allocate(0x600) for _ in range(6))
    lamps = archive.allocate(174)
    put(mapping + 0x20, adapter)
    put(mapping + 0x30, buttons)
    put(mapping + 0x450, fx)
    put(fx, flags)
    put(fx + 0x0C, flags)
    put(accessory, 0x7A27B4)
    put(accessory + 0x08, lamps, lamps + 174)
    put(accessory + 0x3C, accessory)
    arm.mem_write(accessory + 4, bytes([127]))
    archive.call(0x14B15C, adapter, accessory, float_word(1), float_word(0.05))

    packets = []

    def capture(cpu, address, _size, _context):
        if address == 0x1551CA:
            # End the map update before the separate sample-pad bank reads.
            cpu.reg_write(UC_ARM_REG_PC, sentinel)
            return
        pointer, count = (cpu.reg_read(reg) for reg in regs[1:3])
        packets.append(bytes(cpu.mem_read(pointer, count)))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hooks = [arm.hook_add(UC_HOOK_CODE, capture, begin=address, end=address) for address in (0x1551CA, 0x16C474)]

    def set_deck(side, playing, synced, locked, cue_ready, shift, cue, mode=0, phase=0):
        state = mapping + 0x90 + side * 0x1B8
        arm.mem_write(buttons + 4 - side, bytes([8 * shift + 2 * cue]))
        arm.mem_write(state + 0x1C, bytes([playing]))
        arm.mem_write(state + 0x20, bytes([locked]))
        arm.mem_write(state + 0x154, bytes([mode]))
        arm.mem_write(state + 0x157, bytes([cue_ready, 0, synced]))
        put(state + 0x168, float_word(phase))

    def transport(side):
        archive.call(0x154950, mapping)
        archive.call(0x16A0A4, accessory, 1)
        assert len(packets) == 1
        packet = packets.pop()
        assert len(packet) == 180 and packet[:6] == bytes.fromhex("b3 c3 00 af 00 83")
        assert packet[47] == 127
        start = 86 + 8 * side
        return tuple(packet[start:start + 4]), tuple(packet[94 - 8 * side:98 - 8 * side])

    try:
        for side in (0, 1):
            set_deck(1 - side, 0, 0, 0, 0, 0, 0)
            for playing, synced, locked, cue_ready, shift, cue in product((0, 1), repeat=6):
                set_deck(side, playing, synced, locked, cue_ready, shift, cue)
                expected = (
                    127 if shift or synced else 6,
                    127 if synced else 6,
                    127 if cue else 54 if cue_ready else 6,
                    127 if (locked if shift else playing) else 6,
                )
                assert transport(side) == (expected, (6, 6, 6, 6))
            for phase, cue_level in ((0, 6), (0.25, 18), (0.5, 30), (0.9, 49), (1, 54)):
                set_deck(side, 1, 1, 1, 0, 0, 0, mode=1, phase=phase)
                assert transport(side) == ((127, 127, cue_level, 127), (6, 6, 6, 6))

        # A clean report is suppressed unless the caller explicitly requests a send.
        archive.call(0x16A0A4, accessory, 0)
        assert not packets
        set_deck(0, 1, 0, 0, 0, 0, 0)
        archive.call(0x154950, mapping)
        archive.call(0x16A0A4, accessory, 0)
        assert len(packets) == 1 and packets.pop()[89] == 127
        archive.call(0x154950, mapping)
        archive.call(0x16A0A4, accessory, 0)
        assert not packets
        verify_publisher(archive, mapping, set_deck, transport)
    finally:
        for hook in hooks:
            arm.hook_del(hook)
    print("128 steady and held cases, 10 Cue phase cases, and change-only report delivery passed.")


if __name__ == "__main__":
    replay(ArchiveStretch([]))
