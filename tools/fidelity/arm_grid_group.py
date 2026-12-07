from pathlib import Path
import sys
from struct import pack, unpack
from unicorn import Uc, UC_ARCH_ARM, UC_MODE_THUMB, UC_HOOK_CODE
from unicorn.arm_const import (
    UC_ARM_REG_C1_C0_2, UC_ARM_REG_FPEXC, UC_ARM_REG_LR, UC_ARM_REG_PC,
    UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3, UC_ARM_REG_SP,
)

archive = Path(sys.argv[1]).read_bytes()
vm = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
vm.mem_map(0, 0x800000)
vm.mem_write(0x4000, archive[0x4000:0x800000])
vm.mem_map(0x800000, 0x20000)
engine, master, follower, voice_a, voice_b, vtable, data, stop, stack = [0x800000 + i * 0x1000 for i in range(9)]
vm.reg_write(UC_ARM_REG_C1_C0_2, 0xf00000)
vm.reg_write(UC_ARM_REG_FPEXC, 1 << 30)
R0, R1, R2, R3 = UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3
seek_beat = None
requested_bpm = None
beat = 4096
bar = 4 * beat
projected = 0
play_entry = None

def put(address, *words):
    vm.mem_write(address, pack("<" + "I" * len(words), *words))

def putq(address, value):
    vm.mem_write(address, pack("<q", value))

def getq(address):
    return unpack("<q", vm.mem_read(address, 8))[0]

def regq(lo, hi):
    return unpack("<q", pack("<II", vm.reg_read(lo), vm.reg_read(hi)))[0]

def setregq(lo, hi, value):
    a, b = unpack("<II", pack("<q", value))
    vm.reg_write(lo, a)
    vm.reg_write(hi, b)

def hooks(_, address, _size, _arg):
    global play_entry, seek_beat, requested_bpm
    if address == vtable + 0x100:
        vm.reg_write(R0, int(vm.reg_read(R0) in active_decks))
    elif address == 0x33164a:
        vm.reg_write(R0, 1)
    elif address == 0x176450:
        putq(vm.reg_read(R3), projections[vm.reg_read(R0)])
    elif address == 0x1816f2:
        sp = vm.reg_read(UC_ARM_REG_SP)
        play_entry = getq(sp + 0x3c), getq(sp + 0x44)
        vm.emu_stop()
        return
    elif address == 0x1791e0:
        seeks[vm.reg_read(R0)] = getq(vm.reg_read(UC_ARM_REG_SP))
    elif address == 0x416e8:
        requested_bpm = unpack("<f", pack("<I", vm.reg_read(R1)))[0]
    elif address == 0x5d054c:
        setregq(R0, R1, unpack("<q", pack("<d", float(regq(R0, R1))))[0])
    elif address == 0x5d050c:
        value = unpack("<d", pack("<q", regq(R0, R1)))[0]
        setregq(R0, R1, int(value))
    elif address in (0x18f638, 0x1ca1c0, 0x3315f2):
        vm.reg_write(R0, 0)
    elif address == 0x16fca2:
        pass
    elif address == 0x5d055c:
        vm.reg_write(R0, unpack("<I", pack("<f", regq(R0, R1)))[0])
    elif address == 0x5d05cc:
        a, b = regq(R0, R1), regq(R2, R3)
        remainder = abs(a) % abs(b)
        setregq(R0, R1, -remainder if a < 0 else remainder)
    elif address not in (0x5d045c, 0x5d047c, 0x331a7c, 0x42ee18, 0x17dc78):
        return
    vm.reg_write(UC_ARM_REG_PC, vm.reg_read(UC_ARM_REG_LR))

vm.hook_add(UC_HOOK_CODE, hooks)

def run(address, *args, extra=(0, 0, 0)):
    for reg, value in zip((R0, R1, R2, R3), (*args, 0, 0, 0, 0)[:4]):
        vm.reg_write(reg, value)
    vm.reg_write(UC_ARM_REG_SP, stack)
    vm.reg_write(UC_ARM_REG_LR, stop | 1)
    put(stack, *extra)
    vm.emu_start(address | 1, stop, count=3000)

lookups = 0
def parked_then_play(current_clock, source_beat, parked):
    global projected, play_entry
    projected = source_beat
    play_entry = None
    for address, voice, index in [(master, voice_a, 1), (follower, voice_b, 2)]:
        vm.mem_write(address, bytes(0x300))
        vm.mem_write(voice, bytes(0x300))
        put(address, vtable)
        vm.mem_write(address + 0x14, b"\x01")
        put(address + 8, index)
        put(address + 0x30, address + 0x250, address + 0x254)
        put(address + 0x250, voice)
    put(vtable + 0xc, (vtable + 0x100) | 1)
    clock, timestamp, shift = data, data + 0x30, data + 0x40
    vm.mem_write(clock, bytes(0x50))
    putq(clock + 8, current_clock)
    putq(timestamp, current_clock)
    putq(follower + 0x3c, parked)
    putq(follower + 0x44, parked)
    run(0x181ca8, master, timestamp, clock, shift)
    assert getq(shift) == (source_beat - current_clock) % bar
    new_clock = getq(clock + 8)
    run(0x181f90, follower, shift)
    assert getq(follower + 0x3c) == parked and getq(follower + 0x44) == parked
    assert getq(follower + 0xdc) == getq(shift)
    assert getq(voice_b + 0x84) == getq(shift)
    assert not vm.mem_read(follower + 0xc2, 2).strip(b"\0")
    low, high = unpack("<II", pack("<q", new_clock))
    run(0x181338, follower, clock, low, high)
    assert play_entry is not None
    return new_clock, play_entry

def plan(parked, clock):
    cue_bar = parked // bar * bar
    clock_bar = clock // bar * bar
    same_phase = cue_bar + clock % bar
    advance = same_phase - parked
    if 0 <= advance < beat:
        return same_phase, clock
    start = (parked + beat // 2) // beat * beat
    launch = clock_bar + start - cue_bar + (bar if advance >= beat else 0)
    return start, launch


identity = (17, 18)
ticks_second = 10_000_000
source_rate = 8000
clock = data
metadata = data + 0x100
converted = data + 0x200
rate = data + 0x210
parked_ticks = 20_625_000
clock_beat = 5 * beat + beat // 8

def bits(value):
    return unpack("<I", pack("<f", value))[0]

def ticks_at(voice, musical_beat):
    low, high = unpack("<II", pack("<q", musical_beat))
    run(0x176368, converted, voice, low, high)
    return getq(converted)

def frame_at(voice, musical_beat):
    return ticks_at(voice, musical_beat) * source_rate / ticks_second

def setup(playing, same_id, has_cached_cue):
    global active_decks, projections, seeks, play_entry, requested_bpm
    active_decks = {master, follower} if playing else {master}
    projections = {voice_a: clock_beat, voice_b: 9 * beat + beat // 8}
    seeks = {}
    play_entry = None
    requested_bpm = None
    for address, voice, words in [
        (master, voice_a, identity),
        (follower, voice_b, identity if same_id else (identity[0], identity[1] + 1))
    ]:
        vm.mem_write(address, bytes(0x300))
        vm.mem_write(voice, bytes(0x300))
        put(address, vtable)
        vm.mem_write(address + 0x14, b"\x01")
        put(address + 0x30, address + 0x250, address + 0x254)
        put(address + 0x250, voice)
        put(voice + 0xc, *words)
        put(voice + 0xbc, *words, bits(120), bits(120))
        put(voice + 0x128, bits(120))
    put(vtable + 0xc, (vtable + 0x100) | 1)
    vm.mem_write(clock, bytes(0x80))
    putq(clock + 8, clock_beat)
    put(clock + 0x10, bits(120))
    putq(follower + 0x44, parked_ticks)
    putq(follower + 0x3c, 4 * beat + beat // 8)
    vm.mem_write(follower + 0x138, bytes([has_cached_cue]))

def check(name, origin, bpm, playing, same_id, has_cached_cue=True):
    setup(playing, same_id, has_cached_cue)
    vm.mem_write(metadata, bytes(0x3c))
    put(metadata, *identity, bits(bpm), bits(bpm))
    putq(metadata + 0x18, origin)
    tempo_fit = name == "tempo fit"
    for deck in (master, follower):
        if tempo_fit:
            run(0x17e948, deck, metadata, clock, clock_beat, extra=(0, 1))
        else:
            run(0x17ecd0, deck, metadata, clock, clock_beat, extra=(0, 1, int(not playing), 0))
    if not same_id:
        assert vm.mem_read(voice_b + 0xbc, 16) == pack("<IIff", identity[0], identity[1] + 1, 120, 120)
        assert voice_b not in seeks
        return
    assert vm.mem_read(voice_b + 0xbc, 0x3c) == vm.mem_read(metadata, 0x3c)
    if playing:
        assert set(seeks) == {voice_a, voice_b}
        source_frame = frame_at(voice_b, seeks[voice_b])
        assert abs(source_frame - 36500) > 1, (name, seeks)
        run(0x17c5ec, voice_b, clock + 0x10, rate)
        ratio = unpack("<f", vm.mem_read(rate, 4))[0]
        assert abs(ratio - 120 / bpm) < 1e-6
        print(f"{name:<9} playing: B render target {source_frame:.2f}, rate {ratio:.3f}, shared BPM 120 fixture")
        return
    assert set(seeks) == {voice_a}
    # The tempo-fit caller also rebases stopped decks from the source timestamp.
    if tempo_fit:
        run(0x17fe44, follower, follower + 0x44)
    parked = getq(follower + 0x3c)
    parked_source = frame_at(voice_b, parked)
    if not tempo_fit:
        shift = data + 0x58
        timestamp = data + 0x60
        putq(timestamp, clock_beat)
        projections[voice_a] = seeks[voice_a]
        run(0x181ca8, master, timestamp, clock, shift)
        run(0x181f90, follower, shift)
    if has_cached_cue:
        assert abs(parked_source - 16500) < 1.25, (name, parked, parked_source)
    updated_clock = getq(clock + 8)
    low, high = unpack("<II", pack("<q", updated_clock))
    run(0x181338, follower, clock, low, high)
    assert play_entry is not None
    if has_cached_cue or tempo_fit:
        launch_frame = 16800 if name == "phase" else 16000
        assert abs(frame_at(voice_b, play_entry[0]) - launch_frame) < 1, (name, play_entry)
        target_clock = {"phase": 12, "downbeat": 11, "tempo fit": 5}[name]
        assert play_entry[1] == target_clock * beat, (name, play_entry)
    print(f"{name:<9} parked : B stored {parked_source:.2f}, next start {frame_at(voice_b, play_entry[0]):.2f}, "
          f"clock {updated_clock/beat:.4f} -> {play_entry[1]/beat:.4f}, cached cue {has_cached_cue}")

for name, origin, bpm in (("phase", 4410, 120), ("downbeat", 22050, 120), ("tempo fit", 0, 150)):
    for playing in (False, True):
        check(name, origin, bpm, playing, True)
        check(name, origin, bpm, playing, False)

print("Six same-track cases and six different-ID controls passed.")
print("Internal stopped-state boundary checks follow. The no-cached-timestamp fixture bypasses the phase edit's cue conversion.")
for name, origin, bpm in (("phase", 4410, 120), ("downbeat", 22050, 120), ("tempo fit", 0, 150)):
    check(name, origin, bpm, False, True, has_cached_cue=False)
