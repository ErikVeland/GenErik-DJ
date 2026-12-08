"""Verify the archived scratch gain arithmetic and following voice filter."""

from itertools import product
import json
from struct import unpack

from unicorn import UC_HOOK_CODE

from arm_hotcue_launch import arm, regs
from arm_s2mk2_mixer_release import MixerRelease
from arm_s2mk2_release_voice import ReleaseTiming
from compare_key_lock import ArchiveStretch


GAIN = 0x18DCA0
GAIN_RETURN = 0x19542A
FILTER = 0x19515A
FILTER_RETURN = 0x19515E


def samples(address, count):
    return unpack(f"<{count}i", arm.mem_read(address, 4 * count))


class GainRelease(MixerRelease):
    def __init__(self, archive):
        super().__init__(archive)
        self.hooks += [arm.hook_add(UC_HOOK_CODE, self.trace, begin=at, end=at)
                       for at in (GAIN, GAIN_RETURN, FILTER, FILTER_RETURN)]
        self.pending_gain = None
        self.pending_filter = None
        self.counts = {}
        self.filter_coefficients = set()

    def trace(self, cpu, address, _size, _data):
        if address == GAIN and self.renderer in (self.outgoing, self.incoming):
            state, pcm, _, count = (cpu.reg_read(reg) for reg in regs)
            mode, gain, delay = samples(state, 3)
            if mode in (1, 3):
                self.pending_gain = (self.renderer == self.outgoing, mode, gain, delay, pcm, samples(pcm, count))
        elif address == GAIN_RETURN and self.pending_gain is not None:
            outgoing, mode, gain, delay, pcm, before = self.pending_gain
            first = gain >> 16
            target = gain & 0xFF80
            if mode == 1:
                expected = [value * min(target, first + 128 * n) // 32768 for n, value in enumerate(before)]
            else:
                expected = [value if n < delay else value * max(0, first - 128 * (n - delay)) // 32768
                            for n, value in enumerate(before)]
            actual = samples(pcm, len(before))
            assert actual == tuple(expected), (mode, gain, delay, actual[:8], expected[:8])
            field = "outgoing_gain" if outgoing else "incoming_gain"
            self.counts[field] += len(before)
            self.pending_gain = None
        elif address == FILTER and self.renderer == self.outgoing:
            state, pcm, count, _ = (cpu.reg_read(reg) for reg in regs)
            self.pending_filter = (pcm, samples(pcm, count), samples(state, 9))
        elif address == FILTER_RETURN and self.pending_filter is not None:
            pcm, before, state = self.pending_filter
            b0, b1, b2, a1, a2, x1, x2, y1, y2 = state
            expected = []
            for x in before:
                y = (b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) // (1 << 24)
                expected.append(y)
                x2, x1 = x1, x
                y2, y1 = y1, y
            actual = samples(pcm, len(before))
            assert actual == tuple(expected), (state, actual[:8], expected[:8])
            self.counts["filter_samples"] += len(before)
            self.counts["filter_changed"] += sum(a != b for a, b in zip(actual, before))
            self.filter_coefficients.add(state[:5])
            self.pending_filter = None

    def capture_gain(self, timing, key_lock, block, delay, platter_rate):
        self.counts = dict(incoming_gain=0, outgoing_gain=0, filter_samples=0, filter_changed=0)
        record = self.measure(timing, key_lock, block, delay, 300_000, platter_rate=platter_rate)
        assert all(self.counts[field] > 0 for field in ("incoming_gain", "outgoing_gain", "filter_samples", "filter_changed"))
        record.update(self.counts, platter_rate=platter_rate)
        return record


def main():
    archive = ArchiveStretch(b"")
    replay = GainRelease(archive)
    try:
        cases = [
            replay.capture_gain(ReleaseTiming(synced=sync, rate=rate), lock, block, delay, 0.5)
            for sync, lock, rate, block, delay in product(
                (False, True), (False, True), (1, 1.25), (64, 128, 256), (0, 63))
        ]
        for platter_rate, block, delay in product((-0.85, -0.5, 0.25, 0.85, 1), (96, 160), (0, 63)):
            cases.append(replay.capture_gain(ReleaseTiming(), True, block, delay, platter_rate))
        print(json.dumps(dict(cases=cases, filter_coefficients=sorted(replay.filter_coefficients)), indent=2))
    finally:
        replay.close()
        archive.accelerate.close()


if __name__ == "__main__":
    main()
