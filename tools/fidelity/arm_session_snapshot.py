"""Replay the TDJ1 session snapshot, clip lookup and deck application."""
from dataclasses import dataclass
from hashlib import sha256
from itertools import product
import json
from struct import pack, unpack
import sys
from typing import Optional

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R4, UC_ARM_REG_R5, UC_ARM_REG_SP

from arm_hotcue_launch import archive, arm, deck, get, pair, put, regs, root, sentinel, stack


LOADED_DECK_ID = 27


@dataclass(frozen=True)
class ClipFixture:
    mixer_position: Optional[int]
    continue_play: Optional[int]
    uid: int
    resolves: bool
    gain: float = 0.625
    resource_type: str = ""
    bus_id: Optional[int] = 7
    name: str = "Test clip"


def replay(slot, synced, keylock, looping, flux, bounds, clip_fixture=None, *,
           follow_load=False, parked_beat=0xC791, snapshot_gain=0.75):
    assert not follow_load or clip_fixture is not None
    arm.mem_write(root, bytes(0x9000))
    session, entries, child, xml_vtable, node = range(root + 0x2000, root + 0x2500, 0x100)
    snapshot, output, name, clock = range(root + 0x2500, root + 0x2900, 0x100)
    clip_child, clip_node, clip, clip_vector = range(root + 0x2A00, root + 0x2E00, 0x100)
    identifier = root + 0x2F00
    put(session + 8, entries, entries + 4)
    if clip_fixture is not None:
        put(child + 0x18, clip_child)
        put(clip_child, xml_vtable)
        put(clip_node + 0x20, name)
        arm.mem_write(identifier, f"{clip_fixture.uid:016x}\0".encode())
        arm.mem_write(identifier + 0x40, clip_fixture.name.encode() + b"\0")
        arm.mem_write(identifier + 0x80, clip_fixture.resource_type.encode() + b"\0")
    put(child, xml_vtable)
    xml_callback = root + 0x8E00
    put(xml_vtable + 0x2C, xml_callback | 1)
    put(node + 0x20, name)
    put(stack + 0x28, session)
    put(deck, 0x7A2B70)

    integer = {"deckpos": slot, "sync": synced, "keylock": keylock, "looping": looping}
    if flux is not None:
        integer["fluxmode"] = flux
    decimal = {"loopstartms": bounds[0], "loopendms": bounds[1], "gain": snapshot_gain}
    clip_fields = {}
    if clip_fixture is not None:
        clip_fields = {"gain": clip_fixture.gain}
        if clip_fixture.bus_id is not None:
            clip_fields["busid"] = clip_fixture.bus_id
        if clip_fixture.mixer_position is not None:
            clip_fields["mixerpos"] = clip_fixture.mixer_position
        if clip_fixture.continue_play is not None:
            clip_fields["contplay"] = clip_fixture.continue_play
    clip_reads = []
    fields = []
    load_requests = []
    lookup_requests = []
    transport = []

    def bridge(cpu, address, _size, _data):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == xml_callback:
            assert r0 in (child, clip_child)
            result = node if r0 == child else clip_node
        elif address == 0x5D154C:
            assert archive[r1:archive.index(b"\0", r1)] == b"%08lX%08lX"
            assert (r2, r3) == (clip_fixture.uid >> 32, clip_fixture.uid & 0xffffffff)
            encoded = f"{clip_fixture.uid:016X}\0".encode()
            arm.mem_write(r0, encoded)
            result = len(encoded) - 1
        elif address == 0x328DBE:
            put(r0, 0, 0)
            result = r0
        elif address == 0x1C9050:
            assert r0 == root + 0x6D8
            uid, = unpack("<Q", arm.mem_read(r1, 8))
            lookup_requests.append(uid)
            if clip_fixture.resolves:
                put(r2, 42 + slot, 1)
            result = int(clip_fixture.resolves)
        elif address == 0x418F0:
            assert r0 == root
            load_requests.append((r1, r2, r3))
            if follow_load:
                # Supply the deck and its parked position as the media loader's result.
                table = root + 0x3000
                put(root + 0x7F4, table, table + 4)
                put(table, table + 4)
                put(table + 4, deck)
                put(deck + 8, LOADED_DECK_ID)
                put(get(cpu.reg_read(UC_ARM_REG_SP))[0], LOADED_DECK_ID)
                put(deck + 0x3C, parked_beat, 0, 0, 0)
                put(root + 0xAA8, 0x42F00000)
                put(root + 0x818, table + 0x30, table + 0x30, table + 0x34)
            result = 0
        elif follow_load and address in (0x17E558, 0x181A40, 0x1867AC):
            if address == 0x17E558:
                transport.append(["snapshot", r2])
            elif address == 0x181A40:
                transport.append(["sync", get(cpu.reg_read(UC_ARM_REG_SP))[0]])
            else:
                transport.append(["key_lock", r2])
            return
        elif follow_load and address == 0x20BE1C:
            result = 1
        elif follow_load and address in (0x43C5C, 0x15C0AA, 0x17F2B4, 0x1994A6, 0x3DB60,
                                         0x43E1C, 0x3B26B0, 0x3B2974, 0x60890, 0x244E0):
            # Supply the ordinary mixer mode, empty auxiliary state and notification sinks.
            result = 0
        elif address in (0x3C9074, 0x3C92A6):
            key = archive[r1:archive.index(b"\0", r1)].decode()
            assert r0 in (node, clip_node)
            if r0 == clip_node:
                clip_reads.append(key)
                if key in clip_fields:
                    if address == 0x3C9074:
                        put(r2, clip_fields[key])
                    else:
                        arm.mem_write(r2, pack("<d", clip_fields[key]))
                result = int(key in clip_fields)
                cpu.reg_write(regs[0], result)
                cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
                return
            fields.append(key)
            if key in integer:
                put(r2, int(integer[key]))
            elif key in decimal:
                arm.mem_write(r2, pack("<d", decimal[key]))
            else:
                assert key in ("uitype", "fxsnapshot", "fluxmode"), key
            result = int(key in integer or key in decimal)
        elif address == 0x3C9040:
            assert r0 == clip_node
            key = archive[r1:archive.index(b"\0", r1)].decode()
            clip_reads.append(key)
            result = {"uid": identifier, "name": identifier + 0x40, "restype": identifier + 0x80}[key]
        elif address == 0x3A2022:
            key = archive[r1:archive.index(b"\0", r1)]
            assert key in (b"snapshot", b"clip", b"soundcloud")
            result = int(key != b"soundcloud")
        elif address == 0x5D01EC:
            allocations = {0x4C: snapshot, 0x40: clip, 4: clip_vector}
            if follow_load:
                allocations[0x14] = root + 0x3400
            assert r0 in allocations, (hex(r0), hex(cpu.reg_read(UC_ARM_REG_LR)))
            result = allocations[r0]
        elif address == 0x3A1FB8:
            result = identifier
        elif address == 0x5D172C:
            assert (r0, r2) == (identifier, 16)
            cpu.reg_write(regs[1], clip_fixture.uid >> 32)
            result = clip_fixture.uid & 0xffffffff
        elif address == 0x5D050C:
            value = int(unpack("<d", pack("<II", r0, r1))[0])
            cpu.reg_write(regs[1], (value >> 32) & 0xFFFFFFFF)
            result = value & 0xFFFFFFFF
        elif address in (0x3A136A, 0x3A1752, 0x17DC78, 0x3A1280, 0x3A13FC, 0x5D045C, 0x5D047C):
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
        arm.emu_start(address | 1, stop, count=7500)
        assert arm.reg_read(UC_ARM_REG_PC) == stop

    hook = arm.hook_add(UC_HOOK_CODE, bridge)
    try:
        # Feed one decoded XML child into the original parser.
        call(0x219064, 0x2195E4, 0, 0, child)
        assert get(entries) == (snapshot,)
        assert get(snapshot + 0x2C)[0] == slot
        assert bytes(arm.mem_read(snapshot + 8, 4)) == pack("<f", snapshot_gain)
        call(0x21B076, sentinel, snapshot, output)
        retained = [pair(*get(output + offset, 2)) for offset in (0x10, 0x18)]
        assert retained == [int(value * 4096) for value in bounds]
        frame = stack + 0x500
        put(frame + 0x28, snapshot, 0, root)
        loaded = True
        clip_details = {}
        if clip_fixture is None:
            put(frame + 0x234, 42, 1)
            call(0x41050, 0x4106A, frame=frame)
            assert load_requests == [(slot, 42, 1)]
        else:
            assert get(snapshot + 0x20, 2) == (clip_vector, clip_vector + 4)
            assert clip_reads == ["uid", "busid", "gain", "mixerpos", "contplay", "name", "restype"]
            clip_out = output + 0x80
            call(0x21B200, sentinel, snapshot, 0, clip_out)
            assert arm.reg_read(regs[0]) == 1
            assert unpack("<Q", arm.mem_read(clip_out + 0x38, 8)) == (clip_fixture.uid,)
            continue_play = arm.mem_read(clip_out + 0x30, 1)[0]
            expected = clip_fixture.continue_play if clip_fixture.continue_play is not None else 1
            assert continue_play == expected
            digest = sha256(bytes(arm.mem_read(clip_out, 0x40))).hexdigest()
            arm.reg_write(UC_ARM_REG_R4, snapshot)
            arm.reg_write(UC_ARM_REG_R5, frame + 0x1B8)
            loaded = clip_fixture.resolves
            call(0x40E94, 0x4106A if loaded else 0x41520, frame=frame)
            assert lookup_requests == [clip_fixture.uid]
            assert load_requests == ([(slot, 42 + slot, 1)] if loaded else [])
            clip_details = {
                "clip_fields_read": clip_reads, "clip_record_sha256": digest, "clip_uid": clip_fixture.uid,
                "mixer_position_input": clip_fixture.mixer_position, "continue_play_input": clip_fixture.continue_play,
                "continue_play_after_decode": continue_play, "resolved": loaded, "load_requests": load_requests,
            }

        if loaded:
            indicator = root + 0xAAC + slot * 0x1B8 + 0x1D
            arm.mem_write(indicator, b"\1")
            if follow_load:
                call(0x4106A, 0x41520, frame=frame)
                assert transport == [["snapshot", slot], ["sync", synced], ["key_lock", keylock]]
                clip_details["after_load_calls"] = transport
            else:
                # Apply the snapshot separately from clip lookup.
                put(deck + 0x3C, parked_beat, 0)
                call(0x17E558, sentinel, deck, snapshot, slot)
                put(frame + 0x24, deck, snapshot)
                put(frame + 0x30, root)
                call(0x41478, 0x414A0, 0, frame + 0x34, frame=frame)
            assert tuple(pair(*get(deck + offset, 2)) for offset in (0x1C, 0x24)) == tuple(retained)
            assert get(deck + 0x3C, 2) == (parked_beat, 0)
            assert arm.mem_read(deck + 0x14, 5) == bytes([synced, 0, bool(flux), 0, keylock])
            assert arm.mem_read(deck + 0xBC, 8) == bytes(8)
            assert arm.mem_read(indicator, 1) == b"\0"
            if clip_fixture is not None:
                clip_details["parked_beat_marker_after_apply"] = pair(*get(deck + 0x3C, 2))
    finally:
        arm.hook_del(hook)
    return {
        "deck_slot": slot, "fields_read": fields, "sync": synced, "keylock": keylock,
        "saved_loop": looping, "flux": flux, "flux_after_restore": bool(flux),
        "loop_bounds_fixed": retained, "loop_after_restore": False if loaded else None,
        **clip_details,
    }


if __name__ == "__main__":
    if "--clip-lookup" in sys.argv[2:]:
        cases = product(range(2), (0, 1, 7182), (None, 0, 1), (0x2493ABCD, 0x1234567812345678), (False, True))
        results = [
            replay(slot, True, True, True, True, (500.125, 1500.375), ClipFixture(position, contplay, uid, resolved))
            for slot, position, contplay, uid, resolved in cases
        ]
    else:
        cases = product((0, 1), (False, True), (False, True), (False, True), (False, True, None),
                        ((12.25, 42.75), (500.125, 1500.375)))
        results = [replay(*case) for case in cases]
    print(json.dumps(results, indent=2))
