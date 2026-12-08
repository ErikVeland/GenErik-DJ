"""Trace the TDJ1 controller clock inputs and replay them on a playing Hotcue."""

from itertools import product
import json

from arm_hotcue_launch import arm, get, pair, put, regs, sentinel, voice
from arm_playing_hotcue_pitch import CLOCK_SCALE, TONE_HZ, TonalHotcue, pitch
from arm_scratch_release_cache import BLOCK, double_words, increment
from compare_key_lock import ArchiveStretch, float_word, word_float
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC


BRIDGE_POINTER = 0x798124
BRIDGE_VTABLE = 0x79F3A0
MIX_DECKS = 0x190016
UI_SINK = 0x7FF004
TEMPO_FADERS = (0x14FF80, 0x14FFEE)
JOG_CONTACTS = (0x1514F2, 0x151578)
JOG_CONTACT_MASKS = (0x80000, 8)
JOG_MOTION = 0x15C44A


class ControllerClock:
    def __init__(self, archive):
        self.archive = archive
        self.provider = get(BRIDGE_POINTER)[0]
        assert self.provider == 0x81D550 and get(BRIDGE_VTABLE)[0] == 0x148549
        allocate = archive.allocate
        self.engine = allocate(0x400)
        self.clocks = tuple(allocate(0x200) for _ in range(4))
        self.input = allocate(0x40)
        self.host = allocate(0x40)
        self.mapping = allocate(0x40)
        self.mapping_state = allocate(0x40)
        self.report = allocate(0x40)
        put(self.mapping + 4, self.host, self.mapping_state)
        put(self.mapping_state + 0x30, self.report)
        self.queue = allocate(0xCC00)
        ui, table = allocate(0x40), allocate(0x40)
        put(ui, table)
        put(table + 0x18, UI_SINK | 1)
        put(self.host + 0x10, ui)
        self.ui = ui
        self.snapshots = []
        self.bridges = {
            0x1719A4: archive.runtime_noop,
            0x32D326: archive.runtime_noop,
            0x32D48A: archive.runtime_noop,
            0x32DACA: archive.runtime_noop,
            0x32D2D0: archive.runtime_noop,
            0x32D2E2: self.packet,
            0x32D732: self.packet,
            0x331898: lambda *_: double_words(1),
            UI_SINK: archive.runtime_noop,
        }
        self.hooks = [
            arm.hook_add(UC_HOOK_CODE, self.bridge, begin=address, end=address)
            for address in (*self.bridges, MIX_DECKS)
        ]
        archive.imports.update({
            0x5D01DC: allocate,
            0x5D03DC: increment,
            0x5D055C: lambda low, high, *_: float_word(pair(low, high)),
        })

    def close(self):
        for hook in self.hooks:
            arm.hook_del(hook)

    @staticmethod
    def packet(address, kind, *_):
        put(address, kind)
        return address

    def bridge(self, cpu, address, _size, _data):
        if address == MIX_DECKS:
            self.snapshots.append([get(clock + 0x94, 4) for clock in self.clocks[:2]])
            cpu.reg_write(UC_ARM_REG_PC, sentinel)
            return
        result = self.bridges[address](*(cpu.reg_read(reg) for reg in regs))
        if result is not None:
            for reg, word in zip(regs, result if isinstance(result, tuple) else (result,)):
                cpu.reg_write(reg, word & 0xFFFFFFFF)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def reset(self):
        arm.mem_write(self.provider, bytes(0xDC))
        put(self.provider, BRIDGE_VTABLE)
        put(self.provider + 8, self.queue, 0, 0)
        # The two encoder timing factors from ControlBridge's constructor.
        put(self.provider + 0xB8, 0xC751F177, 0x3EE7C6F8, 0xC3ECE2A5, 0x3EE5D867)
        put(self.provider + 0xD8, self.ui)
        put(self.input, 5)
        self.archive.call(0x331254, self.provider + 0xA0, self.input)
        self.archive.call(0x331254, self.provider + 0xAC, self.input)
        put(self.engine + 0xA8, *self.clocks)
        self.archive.call(0x16F4F2, self.engine, self.provider)

    def capture(self, block):
        before = len(self.snapshots)
        self.archive.call(0x16E662, self.engine, 0, 0, 0, stack_args=(0, 4 * block))
        assert len(self.snapshots) == before + 1
        assert all(row[3] == 0x3FCE3175 for row in self.snapshots[-1])
        return self.snapshots[-1]

    def contact(self, deck, held):
        put(self.report, JOG_CONTACT_MASKS[deck] if held else 0)
        put(self.input, int(held))
        self.archive.call(JOG_CONTACTS[deck], self.mapping, self.input)

    def run(self, deck, block, steps):
        self.reset()
        capture = {}
        idle = self.capture(block)
        capture["idle"] = idle
        assert all(row[:3] == (0, 0, 0) for row in idle)

        slider = 0.75 if deck == 0 else 0.25
        put(self.input, float_word(slider))
        self.archive.call(TEMPO_FADERS[deck], self.host, self.input)
        assert word_float(get(self.provider + deck * 0x18 + 0x44)[0]) == 1 - 2 * slider
        assert get(self.queue)[0] == 0x1F
        capture["tempo_fader"] = self.capture(block)
        assert capture["tempo_fader"] == idle

        self.contact(deck, True)
        capture["contact"] = self.capture(block)
        assert capture["contact"][deck][:3] == (0, 1, 0)
        for index in range(1, 6):
            put(self.input, 0, 1000 * index, steps, 0)
            self.archive.call(JOG_MOTION, self.host, deck, self.input)
            capture[f"move_{index}"] = self.capture(block)
            rate, enabled, reference, _ = capture[f"move_{index}"][deck]
            assert word_float(rate) * steps > 0 and enabled == 1
            assert word_float(reference) == steps * 128 / block

        capture["held"] = self.capture(block)
        assert capture["held"][deck][:3] == (rate, 1, 0)
        self.contact(deck, False)
        capture["release"] = self.capture(block)
        assert capture["release"][deck][:3] == (rate, 0, 0)
        assert all(snapshot[1 - deck] == idle[1 - deck] for snapshot in capture.values())
        return {"deck": deck, "block": block, "steps": steps, "clock_words": capture}


class ControllerHotcue(TonalHotcue):
    capture_blocks = 96

    def __init__(self, archive, clock_words):
        super().__init__(archive)
        self.clock_words = clock_words
        self.profile = "idle"

    def update_mixer_clock(self, context, callback):
        if callback == 0:
            # Start the standalone replacement renderer with one neutral clock callback.
            put(context + 0x44, float_word(1), 1, float_word(CLOCK_SCALE), float_word(CLOCK_SCALE))
            return
        state = "idle"
        if callback is not None and callback >= 8:
            if self.profile == "fader":
                state = "tempo_fader"
            elif self.profile == "jog":
                if callback == 8:
                    state = "contact"
                elif callback < 48:
                    state = "move_5"
                else:
                    state = "release"
        put(context + 0x44, *self.clock_words[state][0])

    def measure_replacement(self, blocks, samples, raw_start):
        assert arm.mem_read(voice + 0x168, 1)[0] == 1
        windows = []
        for start, end in ((3, 8), (22, 42), (65, 92)):
            advance = blocks[end - 1]["replacement_cursor"] - blocks[start - 1]["replacement_cursor"]
            windows.append({"pitch_hz": pitch(samples[start * BLOCK:end * BLOCK]),
                            "rate": advance / ((end - start) * BLOCK)})
        before, during, settled = windows
        assert abs(before["pitch_hz"] - TONE_HZ) < 0.05 and before["rate"] == 1
        assert abs(settled["pitch_hz"] - TONE_HZ) < 0.05 and settled["rate"] == 1
        if self.profile == "jog":
            assert 300 < during["pitch_hz"] < 320 and 0.68 < during["rate"] < 0.71, during
        else:
            assert abs(during["pitch_hz"] - TONE_HZ) < 0.05 and during["rate"] == 1
        return {"profile": self.profile, "windows": windows}


def main():
    archive = ArchiveStretch(b"")
    try:
        probe = ControllerClock(archive)
        cases = [probe.run(*case) for case in product((0, 1), (64, 128), (-2, 2))]
        probe.close()
        clocks = next(case["clock_words"] for case in cases if (case["deck"], case["block"], case["steps"]) == (0, 128, 2))
        replay = ControllerHotcue(archive, clocks)
        mixes = []
        for profile in ("idle", "fader", "jog"):
            replay.profile = profile
            mixes.append(replay.mix_case(1.25, 1, 0, 5, sync=True))
        assert mixes[0]["blocks"] == mixes[1]["blocks"]
        print(json.dumps({"cases": cases, "hotcue_mixes": mixes}, indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
