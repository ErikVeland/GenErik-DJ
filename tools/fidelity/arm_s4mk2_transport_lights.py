"""Replay the TDJ1 S4 MK2 transport lamps through the accessory report writer."""

from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_channel_filter import float_word
from arm_hotcue_launch import arm, put, regs, sentinel
from compare_key_lock import ArchiveStretch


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
    finally:
        for hook in hooks:
            arm.hook_del(hook)
    print("128 steady and held cases, 10 Cue phase cases, and change-only report delivery passed.")


if __name__ == "__main__":
    replay(ArchiveStretch([]))
