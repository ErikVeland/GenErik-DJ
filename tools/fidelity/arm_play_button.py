"""Replay TDJ1 Play button routing with independent deck and voice flags."""

from hashlib import sha256
from itertools import product
from pathlib import Path
from struct import pack, unpack
import sys

from unicorn import UC_ARCH_ARM, UC_HOOK_CODE, UC_MODE_THUMB, Uc
from unicorn.arm_const import (
    UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R0, UC_ARM_REG_R1,
    UC_ARM_REG_R2, UC_ARM_REG_R3, UC_ARM_REG_SP,
)

archive = Path(sys.argv[1]).read_bytes()
if sha256(archive).hexdigest() != "9d4f0e78c58bc2bff472c2fcf0e7433d9c0d72c950b4b6ff55dec98ae69d2fa7":
    raise SystemExit("Use the TDJ1 1.6.8.67 ARMv7 executable.")

arm = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
arm.mem_map(0x4000, 0x7FC000)
arm.mem_write(0x4000, archive[0x4000:0x800000])
arm.mem_map(0x1000000, 0x10000)
stack, sentinel = 0x1008000, 0x1009000
controller, entries = 0x1000000, 0x1001000
decks = (0x1002000, 0x1003000)
clock_deck_id = 0x71
routes = {0x1806EC: "stop", 0x181338: "schedule", 0x1818F8: "resume"}


def words(address, *values):
    arm.mem_write(address, pack("<" + "I" * len(values), *values))


def word(address):
    return unpack("<I", arm.mem_read(address, 4))[0]


def replay(selected, synced, mixer_audible, deck_play, start_requested, voice_active, transient_voice):
    arm.mem_write(controller, bytes(0x5000))
    words(controller + 0x7F4, entries, entries + 8)
    selected_id = 1
    for index, deck in enumerate(decks):
        item = entries + 8 + index * 16
        voices = deck + 0x400
        voice = deck + 0x600
        identity = selected_id if index == selected else clock_deck_id
        words(entries + 4 * index, item)
        words(item, deck, 0, 0)
        words(deck, 0x7A2B70)
        words(deck + 8, identity, identity)
        words(deck + 0x30, voices, voices + 4)
        words(voices, voice)
        arm.mem_write(deck + 0x14, bytes([synced]))
        if index == selected:
            arm.mem_write(deck + 0xBC, bytes([deck_play]))
            arm.mem_write(deck + 0xC1, bytes([start_requested, transient_voice]))
            arm.mem_write(voice + 0x4C, bytes([voice_active]))
        elif mixer_audible:
            arm.mem_write(deck + 0xBC, b"\x01")
            arm.mem_write(deck + 0xC1, b"\x01")
            arm.mem_write(voice + 0x4C, b"\x01")

    observed = []

    def bridge(cpu, address, _size, _data):
        if address in routes:
            observed.append(routes[address])
            if address != 0x181338:
                return
        elif address == 0x40A58:
            # Supply the mixer result. Keep the real deck and voice tests.
            audible = mixer_audible and word(cpu.reg_read(UC_ARM_REG_R1)) == clock_deck_id
            cpu.reg_write(UC_ARM_REG_R0, int(audible))
        elif address == 0x43C5C:
            # Keep the deck in the ordinary mixer context.
            cpu.reg_write(UC_ARM_REG_R0, 0)
        elif address == 0x17F3FC:
            # Supply the two clock coordinates requested from the audio engine.
            words(cpu.reg_read(UC_ARM_REG_R2), 0, 0)
            words(cpu.reg_read(UC_ARM_REG_R3), 0, 0)
        elif address != 0x4CDD0:
            return
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hook = arm.hook_add(UC_HOOK_CODE, bridge)
    try:
        arm.reg_write(UC_ARM_REG_SP, stack)
        arm.reg_write(UC_ARM_REG_LR, sentinel | 1)
        arm.reg_write(UC_ARM_REG_R0, controller)
        arm.reg_write(UC_ARM_REG_R1, selected_id)
        arm.emu_start(0x4CED9, sentinel, count=1800)
        assert arm.reg_read(UC_ARM_REG_PC) == sentinel
    finally:
        arm.hook_del(hook)

    want = "stop" if deck_play else "resume" if transient_voice else "schedule"
    state = (selected, synced, mixer_audible, deck_play, start_requested, voice_active, transient_voice)
    assert observed == [want], (state, observed)
    assert arm.mem_read(decks[selected] + 0xC3, 1) == bytes([deck_play])
    return want


counts = dict.fromkeys(routes.values(), 0)
for case in product((False, True), repeat=7):
    counts[replay(*case)] += 1
print(f"{sum(counts.values())} Play button state comparisons passed.")
print("Routes across both decks, Sync and mixer states:", counts)
