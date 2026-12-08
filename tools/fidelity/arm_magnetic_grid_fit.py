"""Replay the TDJ1 magnetic grid scorer on supplied event times."""

import json
from math import exp, fmod
from random import Random
from struct import pack, unpack

from arm_hotcue_launch import arm, get, pair, put, regs, sentinel, stack
from compare_key_lock import ArchiveStretch, float_word, word_float
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP


class MagneticFit(ArchiveStretch):
    def __init__(self):
        super().__init__(b"")
        self.imports.update({
            0x5D01CC: self.runtime_noop,
            0x5D01EC: self.allocate,
            0x5D051C: lambda value, *_: unpack("<II", pack("<q", int(word_float(value)))),
            0x5D0A0C: lambda value, *_: float_word(exp(word_float(value))),
            0x5D0ACC: self.fmod_double,
            0x5D0ADC: lambda left, right, *_: float_word(fmod(word_float(left), word_float(right))),
        })
        self.passes = []
        self.commit = None
        arm.hook_add(UC_HOOK_CODE, self.sort_floats, begin=0x5CFD8C, end=0x5CFD8C)
        arm.hook_add(UC_HOOK_CODE, self.capture_pass, begin=0x33CE00, end=0x33CE00)
        for address in (0x5BE8C, 0x5AEBE):
            arm.hook_add(UC_HOOK_CODE, self.capture_commit, begin=address, end=address)

    @staticmethod
    def fmod_double(left_low, left_high, right_low, right_high):
        left, right = unpack("<dd", pack("<IIII", left_low, left_high, right_low, right_high))
        return unpack("<II", pack("<d", fmod(left, right)))

    @staticmethod
    def sort_floats(cpu, _address, _size, _data):
        first, end = (cpu.reg_read(reg) for reg in regs[:2])
        count = (end - first) // 4
        if count:
            values = unpack(f"<{count}f", cpu.mem_read(first, count * 4))
            cpu.mem_write(first, pack(f"<{count}f", *sorted(values)))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def capture_pass(self, cpu, _address, _size, _data):
        _, center, radius, size = (cpu.reg_read(reg) for reg in regs)
        self.passes.append([word_float(center), word_float(radius), size])

    def capture_commit(self, cpu, address, _size, _data):
        if address == 0x5BE8C:
            _, _, bpm, low = (cpu.reg_read(reg) for reg in regs)
            high, = get(cpu.reg_read(UC_ARM_REG_SP))
            self.commit = {"bpm": word_float(bpm), "anchor_ticks": pair(low, high)}
        cpu.reg_write(UC_ARM_REG_PC, sentinel | 1)

    def vector(self, data, location):
        address = self.allocate(max(64, len(data)))
        arm.mem_write(address, data)
        end = address + len(data)
        put(location, address, end, end)

    def fit(self, events, guide):
        self.passes.clear()
        self.commit = None
        engine = self.allocate(0x800)
        guide_vector = self.allocate(12)
        self.vector(pack(f"<{len(guide)}f", *guide), guide_vector)
        put(engine + 0x7CC, guide_vector)
        self.call(0x340BFC, guide_vector)
        guess = arm.reg_read(regs[0])
        arm.mem_write(stack, bytes(0x1D0))
        self.vector(b"".join(pack("<dff", position, 1, 0) for position in events), stack + 0x28)
        # Supply the saved analysis and manual grid fields for one track.
        put(stack + 0xC0, float_word(123), float_word(124), 2048, 0, -1, -1)
        put(stack + 0xF4, engine, 7, guess)
        # Enter after event detection and stop at the grid writer or the cleanup path.
        self.call(0x5AC28)
        bpm, phase = map(word_float, get(stack + 0x20, 2))
        return {
            "guide_bpm": word_float(guess),
            "candidate": {"bpm": bpm, "phase_seconds": phase} if self.passes else None,
            "passes": self.passes.copy(),
            "commit": self.commit,
        }


def single(value):
    return word_float(float_word(value))


def tempo_pass(events, center, radius, count):
    lower, upper = single(center - radius), single(center + radius)
    step = single(single(upper - lower) / (count - 1))
    rank_step = single(1 / (len(events) - 1))
    best_bpm, best_score = center, 0
    for index in range(count):
        bpm = single(lower + single(index * step))
        period = single(60 / bpm)
        phases = sorted(single(single(fmod(event, period)) / period) for event in events)
        offset_sum, squared_sum = 0.0, 0.0
        for rank, phase in enumerate(phases):
            offset = single(phase - single(rank * rank_step))
            offset_sum = single(offset_sum + offset)
            squared_sum = single(squared_sum + single(offset * offset))
        mean = single(offset_sum / len(events))
        centered_sum = single(squared_sum - single(mean * single(mean * len(events))))
        variance = single(centered_sum / (len(events) - 1))
        if variance > best_score:
            best_bpm, best_score = bpm, variance
    return best_bpm


def verify_tempo(events, result):
    center = result["guide_bpm"]
    for radius, count, entry in zip((25, 1.25, single(0.05)), (501, 101, 101), result["passes"], strict=True):
        assert entry == [center, radius, count], (events, entry, center, radius, count)
        center = tempo_pass(events, center, radius, count)
    assert center == result["candidate"]["bpm"], (events, center, result)


def main():
    scorer = MagneticFit()
    guide = [4 + beat * 0.5 for beat in range(4)]
    shifted_guide = [mark + 0.04 for mark in guide]

    def pulse(bpm, offset=0.04):
        return [4 + offset + beat * 60 / bpm for beat in range(4)]

    cases = (
        ("straight", pulse(120), guide, 120, 1763),
        ("slow", pulse(60 / 0.51, 0.02), guide, 117.647, 87152),
        ("three_events", [4.04, 4.54, 5.54], guide, 120, 1763),
        ("two_events", [4.04, 4.54], guide, 120, 0),
        ("no_events", [], shifted_guide, 120, 0),
        ("offbeats", [4.04 + beat * 0.25 for beat in range(7)], guide, 120, 1763),
        ("conflicting", [4.04, 4.41, 5.05, 5.4], guide, 122.449, 5292),
        ("slow_fit_inside", pulse(109.25), guide, 109.25, None),
        ("slow_fit_outside", pulse(108.75), shifted_guide, 120, 1763),
        ("fast_fit_inside", pulse(133.1), guide, 133.1, None),
        ("fast_fit_outside", pulse(133.6), shifted_guide, 120, 1763),
    )
    results = {}
    for name, events, marks, bpm, anchor in cases:
        result = scorer.fit(events, marks)
        assert result["guide_bpm"] == 120, (name, result)
        assert (result["candidate"] is None) == (len(events) < 3), (name, result)
        if len(events) >= 3:
            verify_tempo(events, result)
        else:
            assert not result["passes"], (name, result)
        assert abs(result["commit"]["bpm"] - bpm) < 0.002, (name, result)
        if anchor is not None:
            assert result["commit"]["anchor_ticks"] == anchor, (name, result)
        results[name] = {"events_seconds": events, "guide_seconds": marks, **result}

    rng = Random(756)
    for _ in range(48):
        period = rng.uniform(0.3, 0.9)
        guide = [4 + beat * period for beat in range(4)]
        events = sorted(3 + 3 * rng.random() for _ in range(rng.randint(3, 24)))
        verify_tempo(events, scorer.fit(events, guide))
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
