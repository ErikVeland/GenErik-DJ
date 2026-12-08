"""Replay Reverb feed slews and changes while reflections remain in flight."""

from itertools import product
from struct import unpack

from unicorn import UC_HOOK_CODE

from arm_channel_filter import float_word
from arm_reverb_release import NativeReverb, arm, regs
from arm_room_response import amplitude


impulses = (0, 4096, 4352, 8256, 12288, 16448, 16640)
left_reference = ((5333, -1026210), (5334, 147751), (9429, -560487), (9685, 0),
                  (14762, 119121), (16426, -129760), (17621, 0), (21781, -241675),
                  (21973, -585145), (27306, 116231))
right_reference = ((5653, -981775), (9749, -539941), (14452, 123391), (16550, -121229),
                   (22101, -229106), (22293, -552588), (26996, 128427), (31000, 813))


def position(effect, x, y):
    effect.call(0x1A36D8, effect.effect, float_word(x), float_word(y), count=250_000)


def check_slew(effect, start, end, stop, block):
    captured = []

    def read_feed(cpu, _address, _size, _data):
        left = cpu.reg_read(regs[1])
        captured.extend(unpack("<64i", cpu.mem_read(left, 64 * 4)))

    hook = arm.hook_add(UC_HOOK_CODE, read_feed, begin=0x1A4082, end=0x1A4082)
    effect.start(False, 0.25, start)
    effect.render([amplitude] * block)
    captured.clear()
    if stop:
        effect.enable(False)
    else:
        position(effect, 0.25, end)
    for _ in range(512 // block):
        effect.render([amplitude] * block)
    arm.hook_del(hook)

    current, target = int(start * 32767), int(end * 32767)
    expected = []
    for _ in range(8):
        if current == target:
            expected.extend([amplitude if current == 32767 else amplitude * current // 32768] * 64)
            continue
        grid, target_grid = current // 128, target // 128
        direction = 1 if target_grid > grid else -1
        for _ in range(64):
            expected.append(amplitude * grid // 256)
            if grid != target_grid:
                grid += direction
        current = target if grid == target_grid else grid * 128
    assert captured == expected, (start, end, stop, block)


def replay(effect, source, block):
    effect.start(False, 0.2, 0.75)
    for _ in range(2048 // block):
        effect.render([0] * block)
    output = [], []
    for frame in range(0, 32768, block):
        if frame == 4096:
            position(effect, 0.2, 0)
        elif frame == 8192:
            position(effect, 0.5, 0)
        elif frame == 12288:
            effect.enable(False)
        elif frame == 16384:
            position(effect, 0.35, 0.6)
            effect.enable(True)
        stereo = [[0] * block for _ in range(2)]
        for impulse in impulses:
            if frame <= impulse < frame + block:
                stereo[source][impulse - frame] = amplitude
        for destination, samples in zip(output, effect.render(*stereo)):
            destination.extend(samples)
    for impulse in impulses:
        output[source][impulse] -= amplitude
    return output


if __name__ == "__main__":
    reverb = NativeReverb()
    blocks = (64, 128, 256)
    for (start, end, stop), block_size in product(((0, 1, False), (1, 0, False), (0.2, 0.8, False),
                                                   (0.2, 0.21, False), (1, 0, True)), blocks):
        check_slew(reverb, start, end, stop, block_size)
    for source in (0, 1):
        reference = replay(reverb, source, 64)
        for block_size in blocks[1:]:
            assert replay(reverb, source, block_size) == reference
        if source == 0:
            for samples, expected in zip(reference, (left_reference, right_reference)):
                assert all(samples[frame] == value for frame, value in expected)
    print("15 archived feed slews and six stereo motion renders passed across three callback sizes.")
    print("Amount changes affect the feed. Size changes preserve the delay history. Lift from zero keeps the tail.")
