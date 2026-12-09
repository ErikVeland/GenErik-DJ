"""Replay the archived pre-fader listen switch and headphone send."""

from itertools import product
from math import floor, log10
from struct import unpack

from arm_channel_volume import ChannelVolume
from arm_hotcue_launch import arm, get, put, regs, root, stack


class DeckPFL(ChannelVolume):
    router = root + 0x8000
    cue = root + 0x8300
    cue_left, cue_right = root + 0x9000, root + 0xA000

    def reset(self):
        super().reset()
        put(self.router + 0xA8, self.mixer)
        put(self.router + 0xBC, self.cue)
        put(self.cue + 4, self.cue_left, self.cue_right)
        self.call(0x17D5AC, self.mixer + 0x18)
        self.set_cue(False)

    def set_cue(self, selected):
        self.call(0x16FDF4, self.router, 0, selected)
        self.call(0x16FE2A, self.router, 0)
        assert arm.reg_read(regs[0]) == selected
        return get(self.mixer + 0x1C)[0] / self.unity

    def render_buses(self, frames):
        for output in (self.right, self.master_left, self.master_right, self.cue_left, self.cue_right):
            arm.mem_write(output, bytes(frames * 4))
        put(self.left, *([self.unity // 8] * frames))
        put(stack, 0)
        self.call(0x171D52, self.mixer, self.master, self.cue, frames, count=1000 * frames)
        assert not any(arm.mem_read(self.master_right, frames * 4))
        assert not any(arm.mem_read(self.cue_right, frames * 4))
        return tuple(
            unpack(f"<{frames}i", arm.mem_read(buffer, frames * 4))
            for buffer in (self.master_left, self.cue_left)
        )


if __name__ == "__main__":
    replay = DeckPFL()
    count = 0
    for frames, (volume, cross) in product((32, 64, 128, 255, 256, 512), ((0, 0), (0.5, 1), (1, 0), (1, 1))):
        replay.reset()
        master = replay.set_position(volume, cross)
        replay.render_buses(frames)
        on = replay.set_cue(True)
        assert abs(on - 0.85) < 1e-7
        on_db = 20 * log10(floor(on * 2048) / 2048)
        off_db = -64
        for next_gain, previous_db, next_db in ((on, off_db, on_db), (0, on_db, off_db)):
            if next_gain == 0:
                assert replay.set_cue(False) == 0
            main, cue = replay.render_buses(frames)
            assert main == (int(master * replay.unity / 8 + 0.5),) * frames
            for i, sample in enumerate(cue):
                db = previous_db + (next_db - previous_db) * i / frames
                expected = int(10 ** (floor(db * 64) / 1280) * replay.unity / 8)
                assert abs(expected - sample) < 4, (frames, i, expected, sample)
            _, held = replay.render_buses(frames)
            assert held == (int(next_gain * replay.unity / 8 + 0.5),) * frames
            count += 1
    print(f"{count} cue sweeps passed. Cue target is 0.85 and is independent of both master faders.")
