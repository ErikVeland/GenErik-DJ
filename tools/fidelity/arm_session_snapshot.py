"""Trace TDJ1's decoded session snapshot into the deck and loop indicator."""
from itertools import product
import json
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import archive, arm, deck, get, pair, put, regs, root, sentinel, stack


def replay(slot, synced, keylock, looping, flux, bounds):
    arm.mem_write(root, bytes(0x9000))
    session, entries, child, xml_vtable, node = range(root + 0x2000, root + 0x2500, 0x100)
    snapshot, output, name, clock = range(root + 0x2500, root + 0x2900, 0x100)
    put(session + 8, entries, entries + 4)
    put(child, xml_vtable)
    xml_callback = root + 0x8E00
    put(xml_vtable + 0x2C, xml_callback | 1)
    put(node + 0x20, name)
    put(stack + 0x28, session)
    put(deck, 0x7A2B70)

    integer = {"deckpos": slot, "sync": synced, "keylock": keylock, "looping": looping}
    if flux is not None:
        integer["fluxmode"] = flux
    decimal = {"loopstartms": bounds[0], "loopendms": bounds[1], "gain": 0.75}
    fields = []
    load_requests = []

    def bridge(cpu, address, _size, _data):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == xml_callback:
            assert r0 == child
            result = node
        elif address == 0x418F0:
            assert r0 == root
            load_requests.append((r1, r2, r3))
            result = 0
        elif address in (0x3C9074, 0x3C92A6):
            key = archive[r1:archive.index(b"\0", r1)].decode()
            assert r0 == node
            fields.append(key)
            if key in integer:
                put(r2, int(integer[key]))
            elif key in decimal:
                arm.mem_write(r2, pack("<d", decimal[key]))
            else:
                assert key in ("uitype", "fxsnapshot", "fluxmode"), key
            result = int(key in integer or key in decimal)
        elif address == 0x3A2022:
            assert archive[r1:archive.index(b"\0", r1)] == b"snapshot"
            result = 1
        elif address == 0x5D01EC:
            assert r0 == 0x4C
            result = snapshot
        elif address == 0x5D050C:
            value = int(unpack("<d", pack("<II", r0, r1))[0])
            cpu.reg_write(regs[1], (value >> 32) & 0xFFFFFFFF)
            result = value & 0xFFFFFFFF
        elif address in (0x3A136A, 0x3A1752, 0x17DC78):
            result = 0
        else:
            return
        cpu.reg_write(regs[0], result)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def call(address, stop, *args, frame=stack):
        arm.reg_write(UC_ARM_REG_SP, frame)
        arm.reg_write(UC_ARM_REG_LR, sentinel | 1)
        for register, value in zip(regs, (*args, 0, 0, 0, 0)):
            arm.reg_write(register, value)
        arm.emu_start(address | 1, stop, count=4500)
        assert arm.reg_read(UC_ARM_REG_PC) == stop

    hook = arm.hook_add(UC_HOOK_CODE, bridge)
    try:
        # Feed one decoded XML child into the original parser.
        call(0x219064, 0x2195E4, 0, 0, child)
        assert get(entries) == (snapshot,)
        assert get(snapshot + 0x2C)[0] == slot
        assert get(snapshot + 8) == (0x3F400000,)
        call(0x21B076, sentinel, snapshot, output)
        retained = [pair(*get(output + offset, 2)) for offset in (0x10, 0x18)]
        assert retained == [int(value * 4096) for value in bounds]
        frame = stack + 0x500
        put(frame + 0x28, snapshot, 0, root)
        put(frame + 0x234, 42, 1)
        call(0x41050, 0x4106A, frame=frame)
        assert load_requests == [(slot, 42, 1)]
        # Run the actual deck application. The logical slot is separate from the transport cursor.
        call(0x17E558, sentinel, deck, snapshot, slot)
        assert arm.mem_read(deck + 0x14, 5) == bytes([synced, 0, bool(flux), 0, keylock])
        assert arm.mem_read(deck + 0xBC, 8) == bytes(8)
        # Run the launch tail that publishes the loop indicator for the selected deck.
        put(frame + 0x24, deck, snapshot)
        put(frame + 0x30, root)
        indicator = root + 0xAAC + slot * 0x1B8 + 0x1D
        arm.mem_write(indicator, b"\1")
        call(0x41478, 0x414A0, 0, frame + 0x34, frame=frame)
        assert arm.mem_read(indicator, 1) == b"\0"
    finally:
        arm.hook_del(hook)
    return {"deck_slot": slot, "fields_read": fields, "sync": synced, "keylock": keylock,
            "saved_loop": looping, "flux": flux, "flux_after_restore": bool(flux),
            "loop_bounds_fixed": retained, "loop_after_restore": False}


if __name__ == "__main__":
    cases = product((0, 1), (False, True), (False, True), (False, True), (False, True, None),
                    ((12.25, 42.75), (500.125, 1500.375)))
    print(json.dumps([replay(*case) for case in cases], indent=2))
