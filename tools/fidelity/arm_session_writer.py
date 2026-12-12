"""Capture TDJ1's session writer attributes and replay them through deck recall."""

from itertools import product
import json
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import archive, arm, beat, deck, get, pair, peer, put, regs, root, sentinel, stack, voice
from arm_session_snapshot import ClipFixture, LOADED_DECK_ID, replay


# Supply runtime services and leave the settings, voice capture and writer branches in ARM.
SERVICES = (
    0x5D045C, 0x5D047C, 0x5D01CC, 0x5D185C, 0x5D0DEC, 0x5D072C, 0x3A1280, 0x3A13FC, 0x3A1752,
    0x32E744, 0x3992D0, 0x3A14C6, 0x15C0CC, 0x21837E, 0x1994A6, 0x2247E4, 0x21B0F8, 0x224B84,
    0x21A338, 0x3C98D4, 0x3CA8CC, 0x3C8B22, 0x3C8EEA, 0x3CADC2, 0x3C902C, 0x3316A2, 0x331734,
    0x3C89BC, 0x6A0E4,
)


def write_session(synced, keylock, looping, flux, continuing, markers):
    arm.mem_write(root, bytes(0x10000))
    guard = root + 0x8000
    put(0x798020, guard)
    put(guard, 0x1234)
    table = root + 0x5000
    put(root + 0x7F4, table, table + 8)
    arm.mem_write(root + 0x2D0, b"\1")

    for slot, (target, media) in enumerate(((deck, voice), (peer, voice + 0x300))):
        entry, media_table = table + 0x80 + slot * 4, table + 0x100 + slot * 4
        put(table + slot * 4, entry)
        put(entry, target)
        put(target, 0x7A2B70)
        put(target + 8, LOADED_DECK_ID + slot, slot, 0)
        arm.mem_write(target + 0x14, bytes((synced, looping, flux, 0, keylock, 0)))
        put(target + 0x1C, (2 + slot) * beat + 1, 0, (3 + slot) * beat + 3, 0)
        put(target + 0x30, media_table, media_table + 4)
        put(media_table, media)
        parked_beat, parked_time, voice_position = markers[slot]
        put(target + 0x3C, parked_beat, 0, parked_time, 0)
        put(media + 0xC, 42 + slot, 1, 0x12345678 + slot, 0x87654321)
        put(media + 0x34, voice_position, 0)
        arm.mem_write(media + 0x139, bytes([continuing]))

    cursor = root + 0x9000
    strings, paths, fields, saved_voice_positions = {}, [], [], []
    output = []

    def string(address):
        if not address:
            return ""
        if address < len(archive):
            return archive[address:archive.index(b"\0", address)].decode()
        return bytes(arm.mem_read(address, 48)).split(b"\0")[0].decode()

    def bridge(cpu, address, _size, _data):
        nonlocal cursor
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == 0x21B254:
            saved_voice_positions.append(pair(*get(r1 + 0x24, 2)))
            return
        if address in SERVICES:
            result = 0
        elif address == 0x21BCA6:
            result = 1
        elif address == 0x5D01EC:
            result = cursor
            cursor += (r0 + 15) & ~15
            assert cursor < stack - 0x1000
        elif address in (0x5D0F7C, 0x5D0F8C):
            arm.mem_write(r0, bytes(arm.mem_read(r1, r2)))
            result = r0
        elif address in (0x5D054C, 0x5D050C):
            bits = pack("<II", r0, r1)
            if address == 0x5D054C:
                bits = pack("<d", unpack("<q", bits)[0])
            else:
                bits = pack("<q", int(unpack("<d", bits)[0]))
            result, high = unpack("<II", bits)
            cpu.reg_write(regs[1], high)
        elif address == 0x2183B8:
            result = 0x42F00000
        elif address in (0x3A136A, 0x3A214C):
            strings[r0] = r1
            if string(r1) == "session.xml":
                paths.append("session.xml")
            result = r0
        elif address == 0x3A1FB8:
            result = strings.get(r0, 0)
        elif address == 0x3CAD58:
            put(r0, 1)
            result = r0
        elif address in (0x3C92FC, 0x3C93C2, 0x3C9490):
            if address == 0x3C92FC:
                value = r2
            elif address == 0x3C93C2:
                value, = unpack("<d", pack("<II", r2, r3))
            else:
                value = string(r2)
            fields.append((string(r1), value))
            result = 0
        elif address == 0x5D154C:
            assert string(r1) == "%08lX%08lX"
            text = f"{r2:08X}{r3:08X}".encode()
            arm.mem_write(r0, text + b"\0")
            result = len(text)
        elif address == 0x3C9D64:
            output.append(tuple(fields))
            result = 0
        else:
            return
        cpu.reg_write(regs[0], result)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hook = arm.hook_add(UC_HOOK_CODE, bridge)
    try:
        arm.reg_write(UC_ARM_REG_SP, stack)
        arm.reg_write(UC_ARM_REG_LR, sentinel | 1)
        arm.reg_write(regs[0], root)
        arm.emu_start(0x44371, sentinel, count=40000)
        assert arm.reg_read(UC_ARM_REG_PC) == sentinel
    finally:
        arm.hook_del(hook)
    assert paths == ["session.xml"]
    emitted, = output
    return emitted, saved_voice_positions


def restore(emitted, settings):
    synced, keylock, _, flux, continuing = settings
    deck_indices = [index for index, (name, _) in enumerate(emitted) if name == "deckpos"]
    first, second = deck_indices
    results = []
    for slot, fields in enumerate((emitted[first:second], emitted[second:])):
        clip_start, = [index for index, (name, _) in enumerate(fields) if name == "uid"]
        snapshot, clip = dict(fields[:clip_start]), dict(fields[clip_start:])
        assert snapshot == {
            "deckpos": slot, "fxsnapshot": 0, "sync": synced, "uitype": 0,
            "looping": 0, "fluxmode": flux, "keylock": keylock, "gain": 1.0,
            "loopstartms": 2 + slot + 1 / beat, "loopendms": 3 + slot + 3 / beat,
        }
        assert clip == {"uid": f"87654321{0x12345678 + slot:08X}", "gain": 0.0,
                        "contplay": continuing, "restype": "local"}
        clip_fixture = ClipFixture(
            None, clip["contplay"], int(clip["uid"], 16), True,
            gain=clip["gain"], resource_type=clip["restype"], bus_id=None, name="",
        )
        restored = replay(slot, bool(snapshot["sync"]), bool(snapshot["keylock"]), bool(snapshot["looping"]),
                          bool(snapshot["fluxmode"]), (snapshot["loopstartms"], snapshot["loopendms"]),
                          clip_fixture, follow_load=True, parked_beat=0, snapshot_gain=snapshot["gain"])
        assert not restored["loop_after_restore"]
        assert restored["parked_beat_marker_after_apply"] == 0
        results.append({"deck_settings": snapshot, "clip": clip, "restored": restored})
    return results


def main():
    results = []
    for settings in product((False, True), repeat=5):
        start = ((0, 0, 0), (0, 0, 0))
        moved = ((6097, 7_442_627, 441_000), (16479, 20_116_000, 882_000))
        initial, initial_positions = write_session(*settings, start)
        emitted, moved_positions = write_session(*settings, moved)
        assert initial_positions == [0, 0]
        assert len(moved_positions) == 2 and all(position > 0 for position in moved_positions)
        assert emitted == initial
        results.append({
            "settings_before_save": dict(zip(("sync", "keylock", "loop", "flux", "continuing"), settings)),
            "moved_markers": moved, "captured_voice_positions": moved_positions,
            "decks": restore(emitted, settings),
        })
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
