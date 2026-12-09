"""Replay the archived S2 MK2 tempo fader through the engine after a playing Hotcue."""

from itertools import product
import json

from arm_hotcue_controller_clock import BRIDGE_POINTER, TEMPO_FADERS
from arm_hotcue_launch import arm, beat, deck, get, peer, put, regs, sentinel, voice, voices
from arm_playing_hotcue_keylock import HotcueMix
from compare_key_lock import ArchiveStretch, RATE, float_word, word_float
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_PC


class TempoHotcue(HotcueMix):
    def __init__(self, archive, faders=TEMPO_FADERS):
        super().__init__(archive)
        self.faders = faders
        self.provider = get(BRIDGE_POINTER)[0]
        self.queue = archive.allocate(0xCC00)
        self.mapping = archive.allocate(8)
        self.input = archive.allocate(4)
        self.message = archive.allocate(0xCC)
        self.index = 0
        self.synced = False
        self.slider = 0.75
        self.pitch_range = 8
        self.baseline = 1.25
        for address in (0x512C4, 0x59638, 0x502EE, 0x417AC, 0x416E8, 0x17FE18):
            arm.hook_add(UC_HOOK_CODE, self.route, begin=address, end=address)

    def bridge(self, cpu, address, size, data):
        if address == 0x32D996 and cpu.reg_read(regs[1]) == 2:
            return
        super().bridge(cpu, address, size, data)

    def route(self, cpu, address, _size, _data):
        if address == 0x512C4:
            cpu.reg_write(regs[0], self.host)
        elif address in (0x59638, 0x502EE, 0x417AC):
            # Skip notification delivery after the native transport write.
            target = {0x59638: sentinel, 0x502EE: 0x503BA, 0x417AC: 0x41882}[address]
            cpu.reg_write(UC_ARM_REG_PC, target | 1)
        else:
            first, second = (cpu.reg_read(reg) for reg in regs[:2])
            value = second if address == 0x416E8 else get(second)[0]
            self.calls.append((address, first, word_float(value)))

    def install(self, speed, key_lock):
        super().install(speed, key_lock)
        allocate = self.archive.allocate
        self.host = allocate(0x3000)
        controllers = allocate(0x100)
        other_voice = allocate(0x220)
        selected, other = (deck, peer) if self.index == 0 else (peer, deck)
        put(controllers, controllers + 0x10, controllers + 0x60)
        put(controllers + 0x10, selected)
        put(controllers + 0x60, other)
        put(controllers + 0x4C, float_word(-2))
        put(controllers + 0x9C, float_word(-2))
        put(self.host + 0x7CC, allocate(8))
        put(self.host + 0x7F4, controllers, controllers + 8)
        put(self.host + 0x8B4, float_word(120 * self.baseline))
        put(self.host + 0xA98, RATE, 0, 4 * beat, 0, float_word(120))
        put(deck + 8, 100, self.index)
        put(peer + 8, 101, 1 - self.index)
        put(peer + 0x30, voices + 4, voices + 8)
        put(voices + 4, other_voice)
        put(voice + 0xC8, float_word(120))
        put(other_voice + 0xC8, float_word(128))
        put(other_voice + 0x124, float_word(120 * self.baseline / 128))
        for player in (deck, peer):
            put(player + 0x188, float_word(self.pitch_range), 0, float_word(self.baseline))
        arm.mem_write(deck + 0x14, bytes((self.synced,)))
        arm.mem_write(peer + 0x14, b"\1")
        put(self.provider + 8, self.queue, 0, 0)
        self.calls = []
        self.fader(0.25)
        assert self.calls == []
        self.fader(0.5)
        # Keep the middle position but seed an independent tempo before the Hotcue.
        assert len(self.calls) == 1
        put(self.host + 0x8B4, float_word(120 * self.baseline))
        put(voice + 0x124, float_word(speed))
        put(deck + 0x190, float_word(self.baseline))
        put(peer + 0x190, float_word(self.baseline))
        self.calls.clear()

    def fader(self, slider):
        put(self.input, float_word(slider))
        self.archive.call(self.faders[self.index], self.mapping, self.input)
        self.archive.call(0x147D86, self.provider, self.message)
        assert arm.reg_read(regs[0]) == 1 and get(self.message)[0] == 0x1F
        self.archive.call(0x51290, self.host, self.message)

    def update_mixer_clock(self, _context, callback):
        if callback == 8:
            self.fader(0.5001)
            assert self.calls == []
            self.fader(self.slider)
            self.fader(self.slider)
            assert arm.mem_read(voice + 0x168, 1)[0] == 1
            assert arm.mem_read(voice + 0x100, 1)[0] == 1

    def measure_replacement(self, blocks, samples, raw_start):
        super().measure_replacement(blocks, samples, raw_start)
        assert len(self.calls) == 1, self.calls
        address, owner, value = self.calls[0]
        expected_rate = self.baseline + (1 - 2 * self.slider) * self.pitch_range / 100
        assert abs(word_float(get(deck + 0x190)[0]) - expected_rate) < 1e-6
        if self.synced:
            assert (address, owner) == (0x416E8, self.host)
            assert abs(value - expected_rate * 120) < 1e-4
            assert abs(word_float(get(peer + 0x190)[0]) - value / 128) < 1e-6
        else:
            assert (address, owner) == (0x17FE18, deck)
            assert abs(value - expected_rate) < 1e-6
            assert abs(word_float(get(voice + 0x124)[0]) - expected_rate) < 1e-6
            assert get(peer + 0x190)[0] == float_word(self.baseline)
        return {"controller_deck": self.index, "slider": self.slider, "pitch_range": self.pitch_range,
                "tempo_route": "master" if self.synced else "local",
                "fader_target_rate": expected_rate, "native_argument": value,
                "master_bpm": word_float(get(self.host + 0x8B4)[0]),
                "other_deck_ratio": word_float(get(peer + 0x190)[0])}


def main(faders=TEMPO_FADERS, sliders=(0.25, 0.75)):
    archive = ArchiveStretch(b"")
    try:
        replay = TempoHotcue(archive, faders)
        cases = []
        for index, synced, pitch_range, slider in product((0, 1), (False, True), (8, 16), sliders):
            replay.index, replay.synced, replay.pitch_range, replay.slider = index, synced, pitch_range, slider
            cases.append(replay.mix_case(replay.baseline, 1, 0, 5, sync=synced))
        print(json.dumps({"cases": cases}, indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
