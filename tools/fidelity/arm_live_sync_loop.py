"""Replay TDJ1's live Sync takeover with an active ordinary loop."""

from itertools import product
import json

from unicorn.arm_const import UC_ARM_REG_PC

from arm_hotcue_launch import arm, beat, get, pair, put
from arm_live_sync_button import MIX_CLOCK
from arm_live_sync_tempo import TakeoverTempo
from arm_rendered_live_sync import SOURCE_BPMS
from arm_scratch_release_cache import words
from compare_key_lock import ArchiveStretch, word_float


class LoopedTakeover(TakeoverTempo):
    def __init__(self, archive):
        super().__init__(archive)
        # Initialize the original loop-type table in BSS without starting the application.
        arm.emu_start(0x17D2EA | 1, 0x17D454, count=300)
        assert arm.reg_read(UC_ARM_REG_PC) == 0x17D454
        assert get(0x814E34, 6) == (1, 1, beat, 0, beat, 0)
        self.bridges[0x176368] = self.source_time
        self.bridges[0x176C00] = self.source_beat

    def bpm(self, voice):
        return SOURCE_BPMS[self.voices.index(voice)] if voice in self.voices else 120

    def source_time(self, out, voice, low, high):
        put(out, *words(round(pair(low, high) * 600_000_000 / (self.bpm(voice) * beat))))

    def source_beat(self, out, voice, low, high):
        put(out, *words(round(pair(low, high) * self.bpm(voice) * beat / 600_000_000)))

    def issue_request(self, selected, enabled):
        player, voice = self.players[selected], self.voices[selected]
        arm.mem_write(player + 0x15, bytes((1, self.flux)))
        arm.mem_write(voice + 0x144, b"\1")
        bounds = (*words(2 * beat), *words(3 * beat))
        put(player + 0x1C, *bounds)
        put(voice + 0x1B4, *bounds)
        self.archive.call(0x1799B0, voice, MIX_CLOCK, 4 * beat, 0, stack_args=(*bounds, 1, 1))
        assert arm.mem_read(voice + 0x144, 1) == b"\1"
        self.descriptors.clear()
        self.retirements.clear()
        super().issue_request(selected, enabled)

    def measure_loop(self, deck, tempo, locked, flux):
        self.flux = flux
        bpm = SOURCE_BPMS[deck]
        self.low, self.high = (round(position * 60 * 44100 / bpm) for position in (2, 3))
        result = self.run(deck, tempo, locked, True, 9000)
        engine, press, _, replacements = self.layout
        before_tempo = len(self.descriptors)
        self.consume(engine, deck, press)
        post = self.live_replacements(replacements, deck)
        retained = [pair(*get(self.players[deck] + offset, 2)) for offset in (0x1C, 0x24)]
        assert retained == [2 * beat, 3 * beat] and post
        assert arm.mem_read(self.players[deck] + 0x15, 2) == bytes((1, flux))
        assert arm.mem_read(self.voices[deck] + 0x144, 1) == b"\1"
        assert len(self.descriptors) > before_tempo
        result.update(flux=flux, bounds=[self.low, self.high], retained=retained,
                      tempo_descriptors=len(self.descriptors) - before_tempo,
                      installed=[(start - press, cursor) for _, start, cursor in post],
                      master_bpm=word_float(get(MIX_CLOCK + 0x10)[0]))
        return result


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = LoopedTakeover(archive)
        for inputs in product((0, 1), (96, 150), (False, True), (False, True)):
            print(json.dumps(replay.measure_loop(*inputs)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
