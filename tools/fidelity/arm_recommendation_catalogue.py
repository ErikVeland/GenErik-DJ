"""Replay TDJ1's candidate loop and stable sort for a controlled catalogue."""
import json
from pathlib import Path
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R6, UC_ARM_REG_R7, UC_ARM_REG_S16, UC_ARM_REG_SP

from arm_hotcue_launch import arm, get, put, regs, stack

memory = 0x1600000
size = 0x10000
arm.mem_map(memory, size)
context = memory
history = memory + 0x3100
frames = memory + 0x3200
vector = memory + 0x3320
pointers = memory + 0x3400
recent = memory + 0x3500
favoured = memory + 0x3D00
secondary = memory + 0x3D10
tracks = memory + 0x4000
analyses = memory + 0x6000
strings = memory + 0x9000


def string_bytes(address):
    _, data, _, length = get(address, 4)
    return bytes(arm.mem_read(data, length)) if length else b''


def bridge(cpu, address, _size, _user):
    first, second = [cpu.reg_read(r) for r in regs[:2]]
    if address == 0x3A14C6:
        # Borrow fixture string storage. The archive executes the scoring branches.
        cpu.mem_write(first, bytes(cpu.mem_read(second, 16)))
    elif address == 0x3A20DC:
        literal = bytes(cpu.mem_read(second, 128)).split(b'\0', 1)[0]
        cpu.reg_write(regs[0], int(string_bytes(first) != literal))
    elif address not in (0x5D045C, 0x5D047C, 0x3A1752):
        raise AssertionError(hex(address))
    cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))


for addr in (0x3A14C6, 0x3A20DC, 0x3A1752, 0x5D045C, 0x5D047C):
    arm.hook_add(UC_HOOK_CODE, bridge, begin=addr, end=addr)


def metadata(track, index):
    address = tracks + index * 0x100
    analysis = analyses + index * 0x180
    identifier = track['id']
    put(address + 8, identifier, 0)
    put(address + 0x74, analysis, identifier, 1)
    put(analysis + 0x28, track.get('duration', 200) * 1000)
    put(analysis + 0x38, track.get('rating', 0))
    arm.mem_write(analysis + 0x7C, pack('<f', track.get('bpm', 0)))
    put(analysis + 0xA0, 1000, track.get('key', 1000))
    for slot, (field, offset) in enumerate((('artist', 0x34), ('album', 0x44))):
        value = track.get(field, '').encode()
        location = strings + index * 128 + slot * 64
        assert len(value) < 64
        if value:
            arm.mem_write(location, value)
            put(address + offset, 0, location, len(value), len(value))
    return address


def run(catalogue, state):
    arm.mem_write(memory, bytes(size))
    arm.mem_write(stack - 2048, bytes(4096))
    source = [catalogue['seed'], *catalogue['tracks']]
    objects = [metadata(track, i) for i, track in enumerate(source)]
    put(pointers, *objects)
    put(vector, pointers, pointers + len(objects) * 4, pointers + len(objects) * 4)
    put(context + 0x10, objects[0], history, 0)
    outer = context + 0x2FCC
    put(outer - 4, state.get('partner', 0), 0, vector)
    now = 100_000
    events = sorted(state.get('recent', {}).items(), key=lambda row: -row[1])
    put(history, recent, recent + len(events) * 28)
    for index, (track, age) in enumerate(events):
        arm.mem_write(recent + index * 28, pack('<QIIIQ', int(track), now - age, 20, 0, 0))
    loaded = state.get('loaded', [])
    for deck, track in enumerate(loaded):
        put(history + 0x18 + deck * 28, track, 0, now)
    put(favoured, favoured + 0x100, favoured + 0x100, 0)
    put(secondary, secondary + 0x100, secondary + 0x100, 0)
    put(frames + 12, now, favoured, secondary)
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(UC_ARM_REG_R6, context)
    arm.reg_write(UC_ARM_REG_R7, frames)
    arm.reg_write(regs[1], outer)
    arm.reg_write(regs[3], history)
    arm.reg_write(UC_ARM_REG_S16, unpack('<I', pack('<f', state.get('tempo', catalogue['seed']['bpm'])))[0])
    end = 0x1CB678
    arm.emu_start(0x1CB5EF, end, count=125_000)
    assert arm.reg_read(UC_ARM_REG_PC) == end, hex(arm.reg_read(UC_ARM_REG_PC))
    order = get(pointers, len(objects))
    assert set(order) == set(objects)
    scores = [unpack('<f', arm.mem_read(address + 0x80, 4))[0] for address in order]
    assert all(a >= b for a, b in zip(scores, scores[1:]))
    return [dict(id=get(address + 8)[0], score=score) for address, score in zip(order, scores)]


if __name__ == '__main__':
    catalogue = json.loads(Path(__file__).with_name('recommendation_catalogue.json').read_text())
    for state in catalogue['scenarios']:
        print(json.dumps(dict(scenario=state['name'], result=run(catalogue, state))), flush=True)
