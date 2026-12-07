"""Create a TDJ1 saved loop, round-trip its collection record and replay recall."""

from collections import Counter
from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, beat, deck, get, message, pair, put, regs, root, voice, voices
from arm_stored_loop_recall import call, clock, controller, cue_list, heap, output, replay, time_per_beat, write_pair

arm.mem_map(0x800000, 0x10000)

timing = root + 0xA000
exported = root + 0xA100
library = root + 0xA200
item = root + 0xA300
collection_records = root + 0xA400
imported = root + 0xA500
new_deck = root + 0xA600
new_cue_list = root + 0xA900


def create_restored_cue(slot, loop_start, loop_end):
    arm.mem_write(root, bytes(0xB000))
    put(controller, deck, 0, 1)
    put(deck, deck + 0x200, heap + 0x240, 1, 1)
    put(deck + 0x218, 0x17F469)
    put(deck + 0x30, voices, voices + 4)
    put(deck + 0x54, cue_list, cue_list, cue_list + 0x80)
    put(voices, voice)
    arm.mem_write(deck + 0x14, b"\1\1\0")
    arm.mem_write(deck + 0xBC, b"\1")
    write_pair(deck + 0x1C, loop_start)
    write_pair(deck + 0x24, loop_end)
    put(timing, clock, 0, 0, beat, 0, 0, 8)
    put(exported + 4, exported + 0x20, exported + 0x20, exported + 0x40)
    put(library + 0x74, item)
    put(item + 0xB0, collection_records, collection_records, collection_records + 0x100)
    put(imported + 4, imported + 0x20, imported + 0x20, imported + 0x40)
    put(new_deck + 0x54, new_cue_list, new_cue_list, new_cue_list + 0x80)
    allocation = heap + 0x300
    notifications = []

    # Supply system allocation, synthetic grid conversion and UI services.
    # The archive creates the cue and copies its own numeric fields at each stage.
    def bridge(cpu, address, _size, _data):
        nonlocal allocation
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == 0x32D72E:
            cpu.reg_write(regs[0], get(r0)[0])
        elif address == 0x32D996:
            assert r1 == 0x27
            put(r2, slot)
            cpu.reg_write(regs[0], 1)
        elif address == 0x32DBF6:
            arm.mem_write(r2, b"\0")
            cpu.reg_write(regs[0], 0)
        elif address == 0x32D732:
            put(r0, r1)
            notifications.append(r1)
        elif address == 0x17F468:
            write_pair(r2, 10 * time_per_beat)
        elif address in (0x176C00, 0x176368):
            source = pair(r2, r3)
            value = round(source * time_per_beat / beat) if address == 0x176368 else round(
                source * beat / time_per_beat)
            write_pair(r0, value)
        elif address == 0x329B50:
            write_pair(r0, clock)
        elif address == 0x5D01EC:
            assert r0 == 0x38
            cpu.reg_write(regs[0], allocation)
            allocation += 0x40
        elif address not in (
            0x29F7C, 0x32D2FA, 0x34488, 0x3A1280, 0x3A136A, 0x3A13FC, 0x3A1752,
            0x8E6B0, 0xFB74C, 0x182218, 0x20BD58, 0x5D045C, 0x5D047C,
        ):
            return
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hook = arm.hook_add(UC_HOOK_CODE, bridge)
    try:
        put(message, 0xA4)
        call(0x34780, controller, message, timing, output)
        assert get(deck + 0x58)[0] == cue_list
        put(message, 0xA6)
        call(0x34780, controller, message, timing, output)
        assert notifications == [0xB3]
        assert get(deck + 0x58)[0] == cue_list + 4
        created = get(cue_list)[0]
        numeric_fields = get(created + 0x14, 9)
        source_start = round(loop_start * time_per_beat / beat)
        source_end = round(loop_end * time_per_beat / beat)
        assert pair(*numeric_fields[:2]) == source_start
        assert numeric_fields[3:5] == (slot, 1)
        assert pair(*numeric_fields[5:7]) == loop_end - loop_start
        assert pair(*numeric_fields[7:9]) == source_end - source_start

        call(0x1860B8, deck, exported)
        assert get(get(exported + 0x20)[0] + 0x14, 9) == numeric_fields
        call(0x32A85C, library, exported)
        assert get(item + 0xB4)[0] == collection_records + 0x38
        assert get(collection_records + 0x14, 9) == numeric_fields
        call(0x32A5B4, library, imported)
        assert get(get(imported + 0x20)[0] + 0x14, 9) == numeric_fields
        call(0x186284, new_deck, imported)
        restored = get(new_cue_list)[0]
        assert restored != created
        assert get(restored + 0x14, 9) == numeric_fields
        return bytes(arm.mem_read(restored, 0x38)), source_start, source_end - source_start
    finally:
        arm.hook_del(hook)


if __name__ == "__main__":
    counts = Counter()
    handoffs = Counter()
    for slot, loop_start, duration in product((0, 7), (4 * beat, 5 * beat + 750), (beat, 18 * beat)):
        record, start, length = create_restored_cue(slot, loop_start, loop_start + duration)
        for state, playing, sync, flux, active_loop, quantum in product(
            (1, 2, 6, 9), (False, True), (False, True), (False, True), (False, True),
            (beat // 4, beat // 2, beat, 4 * beat),
        ):
            counts[replay(state, playing, sync, flux, active_loop, quantum, slot, start, length, 0xA6,
                          restored_cue=record)] += 1
        for state, sync, flux, audible, has_clock, quantum in product(
            (1, 2, 6, 9), (False, True), (False, True), (False, True), (False, True),
            (beat // 4, beat // 2, beat, 4 * beat),
        ):
            handoffs[replay(state, False, sync, flux, False, quantum, slot, start, length, 0xA6,
                            (audible, has_clock), restored_cue=record)] += 1
    print("8 TDJ1 cue creation and collection round trips passed.")
    print(f"{counts.total()} restored-cue pad sequences passed.")
    for name, count in sorted(counts.items()):
        print(f"{count:4} {name}")
    print(f"{handoffs.total()} restored-cue Play handoffs and releases passed.")
    for name, count in sorted(handoffs.items()):
        print(f"{count:4} {name}")
