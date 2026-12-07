"""Replay occupied ordinary Hotcue press and release in TDJ1 1.6.8.67."""

from collections import Counter
from hashlib import sha256
from itertools import product
from pathlib import Path
from struct import pack, unpack
import sys

from unicorn import UC_ARCH_ARM, UC_HOOK_CODE, UC_MODE_THUMB, Uc
from unicorn.arm_const import (
    UC_ARM_REG_C1_C0_2, UC_ARM_REG_FPEXC, UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R0, UC_ARM_REG_R1,
    UC_ARM_REG_R2, UC_ARM_REG_R3, UC_ARM_REG_SP,
)


def replay_archive(archive):
    arm = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
    arm.reg_write(UC_ARM_REG_C1_C0_2, 0xF00000)
    arm.reg_write(UC_ARM_REG_FPEXC, 1 << 30)
    arm.mem_map(0x4000, 0x7FC000)
    arm.mem_write(0x4000, archive[0x4000:0x800000])
    arm.mem_map(0x1000000, 0x10000)
    controller, deck, voices, voice, cue_list = range(0x1000000, 0x1005000, 0x1000)
    clock, input_event, output_event = range(0x1005000, 0x1008000, 0x1000)
    stack, sentinel = 0x100C000, 0x100E000
    one_beat = 4096

    def write(address, *values):
        arm.mem_write(address, pack("<" + "I" * len(values), *(v & 0xFFFFFFFF for v in values)))

    def read(address, count=1):
        return unpack("<" + "I" * count, arm.mem_read(address, count * 4))

    def float_bits(value):
        return unpack("<I", pack("<f", value))[0]

    def dispatch(message):
        write(input_event, message)
        for register, value in zip(
            (UC_ARM_REG_SP, UC_ARM_REG_LR, UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3),
            (stack, sentinel | 1, controller, input_event, clock, output_event),
        ):
            arm.reg_write(register, value)
        arm.emu_start(0x34781, sentinel, count=6000)
        assert arm.reg_read(UC_ARM_REG_PC) == sentinel, hex(message)

    def replay(slot, messages, playing, synced, flux, cue_position, phase, quantum, release_matches, preview):
        arm.mem_write(controller, bytes(0x8000))
        # Controller state 6 uses the ordinary non-loop branch with no output allocation.
        write(controller, deck, 0, 6)
        write(controller + 0x20, 48000, 0)
        write(controller + 0xD8, -1)
        write(deck + 0x30, voices, voices + 4)
        write(deck + 0x54, cue_list, cue_list + 32)
        arm.mem_write(deck + 0x14, bytes((synced, 0, flux)))
        arm.mem_write(deck + 0xBC, bytes((playing,)))
        arm.mem_write(deck + 0xC2, bytes((preview,)))
        write(voices, voice)
        for cue_slot in range(8):
            cue = cue_list + 0x100 + cue_slot * 0x40
            write(cue_list + cue_slot * 4, cue)
            write(cue + 0x14, cue_position + (cue_slot - slot) * one_beat, 0)
            write(cue + 0x20, cue_slot, 0)
        write(clock, 0x71, 19 * one_beat + phase, 0, quantum, 0)
        write(input_event + 4, slot)
        reference_position = 15 * one_beat + phase
        calls = []

        def bridge(cpu, address, _size, _data):
            r0, r1, r2, r3 = (
                cpu.reg_read(reg) for reg in (UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3)
            )
            if address == 0x32D72E:
                cpu.reg_write(UC_ARM_REG_R0, read(r0)[0])
            elif address == 0x32D996:
                assert r1 == 0x27
                write(r2, read(r0 + 4)[0])
                cpu.reg_write(UC_ARM_REG_R0, 1)
            elif address == 0x17F468:
                write(r2, reference_position, 0)
            elif address == 0x176C00:
                # Use equal source and beat units for this replay.
                write(r0, r2, r3)
            elif address == 0x173830:
                cpu.reg_write(UC_ARM_REG_R0, 0)
            elif address == 0x20C160:
                write(r2, r2 + 8, 0)
                write(r3, reference_position, 0)
            elif address == 0x17B980:
                assert r0 == voice and r2 == r3 == 0
                calls.append(("seek", r1))
            elif address == 0x183100:
                calls.append(("arm", r1, r2, r3))
            elif address == 0x180558:
                calls.append(("release_flux", r1, r2, r3))
            elif address == 0x17FE44:
                calls.append(("park", *read(r1, 2)))
                return
            elif address == 0x2A3B0:
                write(r0 + 8, read(r1)[0])
            elif address == 0x32D5F4:
                assert r1 == 0x19
                calls.append(("message_position", r2, r3))
            elif address == 0x32D48A:
                if r1 == 0x1B:
                    calls.append(("message_quantum", r2))
                else:
                    assert r1 == 0x22
            elif address == 0x5D055C:
                cpu.reg_write(UC_ARM_REG_R0, float_bits((r1 << 32) | r0))
            elif address in (0x7F0000, 0x7F0004):
                # Supply an idle voice lookup and an ordinary release notification.
                cpu.reg_write(UC_ARM_REG_R0, 0)
            elif address not in (
                0x32DBF6, 0x32D732, 0x32D2FA, 0x32DACA,
                0x5D045C, 0x5D047C, 0x179500, 0x20C0BA, 0x29F7C,
            ):
                return
            cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

        # Use a local vtable with no-op methods for the release notification.
        vtable = deck + 0x200
        write(deck, vtable)
        write(vtable + 0xC, 0x7F0001, 0x7F0005)
        hook = arm.hook_add(UC_HOOK_CODE, bridge)
        try:
            dispatch(messages[0])
            timing = (0x71, 19 * one_beat + phase, 0)
            assert read(controller + 0xD8) == (slot,)
            if playing:
                assert calls == [("seek", cue_position)], calls
                assert read(deck + 0x44, 2) == (cue_position, 0)
                assert read(controller + 0x20, 2) == (48000 + cue_position - reference_position, 0)
            else:
                sent_quantum = quantum / one_beat if synced else 0
                if sent_quantum == 4:
                    sent_quantum = 1
                assert calls == [
                    ("message_quantum", float_bits(sent_quantum)),
                    ("message_position", cue_position, 0),
                    ("arm", *timing),
                ], calls
                assert read(controller + 0x2C, 2) == (cue_position, 0)
            before_release = calls.copy()

            write(input_event + 4, slot if release_matches else (slot + 1) % 8)
            dispatch(messages[1])
            if playing or not release_matches:
                assert calls == before_release, calls
                assert read(controller + 0xD8) == (slot,)
                return "release ignored"

            assert read(controller + 0xD8) == (0xFFFFFFFF,)
            if preview:
                assert calls == before_release + [("park", cue_position, 0)], calls
                assert read(deck + 0x44, 2) == (cue_position, 0)
                assert arm.mem_read(deck + 0xBC, 1) == b"\x00"
                return "release parks at cue"
            if flux:
                assert calls == before_release + [("release_flux", *timing)], calls
                return "Flux release"
            assert calls == before_release, calls
            return "release clears slot only"
        finally:
            arm.hook_del(hook)

    return Counter(replay(*case) for case in product(
        range(8), ((0xA4, 0xA6), (0xA4, 0xA8), (0xA9, 0xAA)),
        (False, True), (False, True), (False, True),
        (12 * one_beat, 20 * one_beat + 63), (0, one_beat - 1),
        (one_beat // 4, one_beat // 2, one_beat, 4 * one_beat), (False, True), (False, True),
    ))


if __name__ == "__main__":
    binary = Path(sys.argv[1]).read_bytes()
    if sha256(binary).hexdigest() != "9d4f0e78c58bc2bff472c2fcf0e7433d9c0d72c950b4b6ff55dec98ae69d2fa7":
        raise SystemExit("Use the TDJ1 1.6.8.67 ARMv7 executable.")
    outcomes = replay_archive(binary)
    print(f"{outcomes.total()} ordinary Hotcue press and release sequences passed.")
    for route, count in sorted(outcomes.items()):
        print(f"{count:4} {route}")
