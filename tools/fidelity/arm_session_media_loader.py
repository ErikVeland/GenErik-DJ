"""Trace the parked marker returned by TDJ1's session media loader."""

from itertools import product
import json
from struct import pack, unpack

from unicorn import UC_HOOK_CODE, UC_HOOK_MEM_WRITE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, deck, get, pair, put, regs, root, sentinel, stack
from arm_session_snapshot import ClipFixture, LOADED_DECK_ID, replay


HEAP, HEAP_SIZE = 0x2000000, 0x40000
OUTPUT, TABLE, VOICE = root + 0x6400, root + 0x6500, root + 0x6000

# Supply runtime, graphics and notification services outside the deck and cue routines.
NOOP = (
    0x5D045C, 0x5D047C, 0x331254, 0x3A1280, 0x20C09A, 0x3A214C, 0x17DC78, 0x334BD8,
    0x4FC30, 0x481C4, 0x328DBE, 0x490B0, 0x225132, 0x3290B4, 0x3A136A, 0x3A1752,
    0x3A14C6, 0x5D185C, 0x5D01CC, 0x5CD29C, 0x3B2290, 0x3B2558, 0x3B26B0, 0x3B2974,
    0x60890, 0x244E0, 0x50420, 0x1493AC, 0x21837E, 0x16F546, 0x1493C4, 0x3DB60,
    0x3E790, 0x43E1C, 0x148CFE, 0x507FC, 0x148CDC, 0x16FE2A, 0x21AB24, 0x50B40,
    0x50D2C, 0x40710, 0x148F1C, 0x401D0, 0x3A2226, 0x20BED6, 0x3A13FC, root + 0x9200,
)


def attach_voice(target, track, source_type):
    put(target + 0x30, TABLE + 0x90, TABLE + 0x94)
    put(TABLE + 0x90, VOICE)
    put(VOICE + 0xC, track, source_type)


def load_request(request, existing, cue_time):
    slot, track, source_type = request
    arm.mem_write(root, bytes(0xA000))
    arm.mem_write(HEAP, bytes(HEAP_SIZE))
    put(0x798020, root + 0x9000)
    put(root + 0x9000, 0x10203040)
    put(root + 0x7F4, TABLE, TABLE, TABLE + 0x10)
    put(root + 0x818, TABLE + 0x100, TABLE + 0x100, TABLE + 0x160)

    cursor, current = HEAP, None
    changes, lookups, route = [], [], []
    attached_after_registration = False
    if existing is not None:
        current = deck
        put(root + 0x7F8, TABLE + 4)
        put(TABLE, TABLE + 0x80)
        put(TABLE + 0x80, current)
        put(current, 0x7A2B70)
        put(current + 8, LOADED_DECK_ID, slot)
        attach_voice(current, track, source_type)
        beat, time = existing
        put(current + 0x3C, beat, beat >> 32, time, time >> 32)

    def record_write(cpu, _access, address, size, value, _data):
        if current is not None and current + 0x3C <= address < current + 0x4C:
            changes.append((hex(cpu.reg_read(UC_ARM_REG_PC)), address - current, size, value))

    def bridge(cpu, address, _size, _data):
        nonlocal cursor, current, attached_after_registration
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == 0x17DEC4:
            current = r0
            route.append("construct")
            # Start with nonzero bytes to prove what the guest constructor writes.
            arm.mem_write(current + 0x3C, b"\xA5" * 16)
            return
        if address == 0x419E0:
            route.append("reuse")
            return
        if address == 0x5D01EC:
            result = cursor
            cursor += (r0 + 15) & ~15
            assert cursor < HEAP + HEAP_SIZE
        elif address in NOOP:
            result = 0
        elif address == 0x4E8B4:
            # Supply the local media voice at the file attachment boundary.
            assert (r0, r1, r2, r3) == (root, track, source_type, get(current + 8)[0])
            first, end = get(root + 0x7F4, 2)
            assert any(get(get(entry)[0])[0] == current for entry in range(first, end, 4))
            attached_after_registration = True
            attach_voice(current, r1, r2)
            result = 0
        elif address == 0x20BE1C:
            result = 1
        elif address in (0x5D0F7C, 0x5D0F8C):
            arm.mem_write(r0, bytes(arm.mem_read(r1, r2)))
            result = r0
        elif address == 0x5D0FAC:
            arm.mem_write(r0, bytes(arm.mem_read(r1, 16)) * (r2 // 16))
            result = r0
        elif address == 0x5D050C:
            value = int(unpack("<d", pack("<II", r0, r1))[0])
            cpu.reg_write(regs[1], (value >> 32) & 0xFFFFFFFF)
            result = value & 0xFFFFFFFF
        elif address == 0x32A5B4:
            cue, vtable, vector = root + 0x9100, root + 0x9160, root + 0x9180
            put(r1 + 4, vector, vector + 4, vector + 4)
            put(vector, cue)
            put(cue, vtable)
            put(vtable + 4, root + 0x9201)
            put(cue + 0x14, cue_time, 0, 0, 1, 0)
            result = 0
        elif address == 0x1CA1C0:
            assert (r1, r2) == (track, source_type)
            put(r3, track, source_type, 0x42F00000, 0, 1_875_000, 0, -1, -1)
            result = 1
        elif address == 0x1C5744:
            lookups.append(get(r1, 2))
            result = 1
        else:
            return
        cpu.reg_write(regs[0], result)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hooks = (arm.hook_add(UC_HOOK_CODE, bridge), arm.hook_add(UC_HOOK_MEM_WRITE, record_write))
    try:
        put(stack, OUTPUT)
        arm.reg_write(UC_ARM_REG_SP, stack)
        arm.reg_write(UC_ARM_REG_LR, sentinel | 1)
        for register, value in zip(regs, (root, slot, track, source_type)):
            arm.reg_write(register, value)
        arm.emu_start(0x418F1, sentinel, count=40000)
        assert arm.reg_read(UC_ARM_REG_PC) == sentinel
    finally:
        for hook in hooks:
            arm.hook_del(hook)

    assert current is not None and get(OUTPUT) == get(current + 8)
    parked = tuple(pair(*get(current + offset, 2)) for offset in (0x3C, 0x44))
    if existing is None:
        assert route == ["construct"] and parked == (0, 0)
        assert attached_after_registration
        assert changes and all(value == 0 for _, _, _, value in changes)
        assert lookups and all(item == (track, source_type) for item in lookups)
        first, end = get(current + 0x54, 2)
        assert end - first == 4 and pair(*get(get(first)[0] + 0x14, 2)) == cue_time
    else:
        assert route == ["reuse"] and parked == existing and not changes
    return dict(route=route[0], position_writes=changes, parked_beat=parked[0], parked_time=parked[1],
                media_attachment_after_registration=attached_after_registration)


def main():
    arm.mem_map(HEAP, HEAP_SIZE)
    arm.mem_map(0x800000, 0x300000)
    results = []
    for slot, mixer_position, existing, cue_time in product(
        range(2), (0, 1, 7182), (None, (8192, 10_000_000), (14337, 17_501_221)), (1_250_000, 3_750_000)
    ):
        clip = ClipFixture(mixer_position, None, 0x1234567812345678, True)
        decoded = replay(slot, False, True, True, True, (2.0, 3.0), clip)
        request, = decoded["load_requests"]
        loaded = load_request(request, existing, cue_time)
        applied = replay(slot, False, True, True, True, (2.0, 3.0), clip,
                         follow_load=True, parked_beat=loaded["parked_beat"])
        assert applied["parked_beat_marker_after_apply"] == loaded["parked_beat"]
        results.append(dict(slot=slot, mixer_position=mixer_position, cue_time=cue_time, **loaded))
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
