"""Replay the TDJ1 detail tap from the stripe preview controller."""

from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_channel_filter import float_word
from arm_hotcue_launch import arm, get, put, regs
from arm_scratch_release_cache import words
from compare_key_lock import ArchiveStretch, long_word


def replay(archive):
    controller, deck, context, clock, message, reply, field = (
        archive.allocate(size) for size in (0x200, 0x400, 12, 0x80, 0xCC, 0xCC, 8)
    )
    put(controller, deck)
    put(deck, 0x7A2B70, clock, 100)
    put(context, clock, 4096, 0)
    arm.mem_write(controller + 0xBD, b"\1")
    observed = []

    def capture(cpu, address, _size, _context):
        loop_enabled = cpu.mem_read(deck + 0x15, 1)[0]
        if address == 0x183100:
            assert get(cpu.reg_read(UC_ARM_REG_SP))[0] == 0
            observed.append(("disable", loop_enabled))
        elif address == 0x182ADC:
            assert loop_enabled == 0
            observed.append(("write", loop_enabled))
            cpu.reg_write(UC_ARM_REG_PC, 0x182B8D)
        elif address == 0x183138:
            # Leave voice release to the separate loop-exit replay.
            cpu.reg_write(UC_ARM_REG_PC, 0x1836BB)
        elif address == 0x2E4A4:
            observed.append(("jump", loop_enabled))
        elif address == 0x2A4D8:
            cpu.reg_write(UC_ARM_REG_PC, 0x2A5C9)
        elif address == 0x34BA8:
            cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    for address in (0x183100, 0x182ADC, 0x183138, 0x2E4A4, 0x2A4D8, 0x34BA8):
        arm.hook_add(UC_HOOK_CODE, capture, begin=address, end=address)

    for looping, synced, source in product((0, 1), (0, 1), (4097, 40000)):
        put(controller + 8, 5, 1)
        arm.mem_write(deck + 0x14, bytes([synced, looping]))
        arm.mem_write(deck + 0xC1, b"\1")
        archive.call(0x32D2E2, message, 0x8A)
        archive.call(0x32D5F4, message, 0x19, *words(source))
        archive.call(0x32D326, message, 0x35, 17)
        archive.call(0x32D2D0, reply)
        observed.clear()
        archive.call(0x2A710, controller, message, context, reply)
        expected = [("disable", looping)] + ([("write", 0)] if looping else []) + [("jump", 0)]
        assert observed == expected, observed
        assert get(reply)[0] == 0xA3
        archive.call(0x32DC90, reply, 0x19, field)
        assert arm.reg_read(regs[0]) == 1 and long_word(*get(field, 2)) == source
        archive.call(0x32DA30, reply, 0x1B, field)
        assert arm.reg_read(regs[0]) == 1 and get(field)[0] == float_word(4)
        assert get(controller + 0xA8)[0] == 17 and get(controller + 8)[0] == 1
    print("8 archive stripe detail taps disabled the loop before emitting the jump.")


if __name__ == "__main__":
    replay(ArchiveStretch([]))
