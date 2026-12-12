"""Compare fixed-rate Key Lock geometry with a fresh TDJ1 cache fill."""

import argparse
from collections import Counter
import json

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_R6, UC_ARM_REG_SP

from arm_hotcue_launch import arm, get, regs
from arm_key_lock_accelerate import Accelerate
from arm_key_lock_cache import CacheReplay, CHUNK_FRAMES
from arm_key_lock_phase import fixture_pcm
import compare_key_lock
from compare_key_lock import ArchiveStretch, word_float
from key_lock_source import FFT_FRAMES, rate_geometry


class RateTrace(Accelerate):
    def __init__(self):
        super().__init__()
        self.analysis = Counter()
        self.drains = Counter()
        self.hooks = [
            arm.hook_add(UC_HOOK_CODE, callback, begin=address, end=address)
            for address, callback in ((0x29D2A4, self.after_gate), (0x29B368, self.resample))
        ]

    def close(self):
        for hook in self.hooks:
            arm.hook_del(hook)
        super().close()

    def after_gate(self, cpu, _address, _size, _unused):
        state = cpu.reg_read(UC_ARM_REG_R6)
        size, _, analysis_hop, synthesis_hop, bins = get(state + 4, 5)
        phase_step = word_float(get(state + 0x4F8)[0])
        self.analysis[size, analysis_hop, synthesis_hop, bins, phase_step] += 1

    def resample(self, cpu, _address, _size, _unused):
        step = word_float(get(cpu.reg_read(UC_ARM_REG_SP))[0])
        self.drains[cpu.reg_read(regs[2]), step] += 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", help="pinned TDJ1 executable")
    parser.add_argument("speed", type=float)
    args = parser.parse_args()
    try:
        geometry = rate_geometry(args.speed)
    except ValueError as error:
        parser.error(str(error))

    compare_key_lock.Accelerate = RateTrace
    archive = ArchiveStretch(fixture_pcm("noise"))
    trace = archive.accelerate
    replay = CacheReplay(archive)
    try:
        if geometry is None:
            record = replay.read(0, 1, [("unity", None, 0)])
            assert record["pcm_reads"] == [(0, CHUNK_FRAMES)]
            assert not trace.analysis and not trace.drains
        else:
            record = replay.read(0, args.speed, [("pre-roll", 0, 0), ("stretch", 0, 0)])
            expected = (FFT_FRAMES, geometry.analysis_hop, geometry.synthesis_hop, geometry.active_bins,
                        geometry.synthesis_hop / geometry.analysis_hop)
            assert set(trace.analysis) == {expected}, ("FFT geometry", expected, trace.analysis)
            assert trace.drains and all(step == geometry.resample_step for _, step in trace.drains), trace.drains
    finally:
        replay.close()
        trace.close()

    print(json.dumps(dict(speed=args.speed, first_source_reads=record["pcm_reads"],
                          cache_sha256=record["pcm_sha256"], analysis=list(trace.analysis.items()),
                          resample=list(trace.drains.items())), indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
