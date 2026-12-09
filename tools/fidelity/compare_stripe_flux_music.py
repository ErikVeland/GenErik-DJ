"""Compare a terminal stripe Flux fade over stereo Key Lock audio."""

from hashlib import sha256
from itertools import product
import json
from math import floor, sqrt
from os import environ
from pathlib import Path
from struct import iter_unpack, unpack
from subprocess import check_output
from sys import argv
from tempfile import TemporaryDirectory
import wave

from arm_hotcue_launch import arm, beat, deck, get, pair, put, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_s2mk2_keylock_audio import PCM_SCALE, stretched_chunks
from arm_s2mk2_release_voice import ReleaseTiming
from arm_scratch_release_cache import CLOCK, TAG, words
from arm_stripe_flux_file_end import StripeFluxFileEnd
from compare_key_lock import ArchiveStretch, RATE, float_word, word_float
from compare_stripe_flux_tail import CAPTURE, HOST_PRE_TAP


class StereoFluxTail(StripeFluxFileEnd):
    stereo_pcm = True

    def __init__(self, archive):
        self.stretched = {rate: stretched_chunks(archive, rate) for rate in (0.75, 1.25)}
        super().__init__(archive)

    def prime_loop(self, entry, speed):
        for chunk in range(entry // CHUNK_FRAMES - 1, entry // CHUNK_FRAMES + 5):
            self.cache_block(1, chunk, speed, TAG)
            cache = self.caches[1]
            slot = get(cache + 0x30B94)[0] - 1
            record = cache + 0x25000 + slot * 0x30
            for pointer, channel in zip(get(record + 8, 2), self.stretched[speed][chunk]):
                arm.mem_write(pointer, channel)

    def capture(self, speed, block, hold):
        archive = self.archive
        self.file_frames = 300_000
        timing = ReleaseTiming(source_frame=35_280, rate=speed, command_frame=88_200,
                               beat_tick=5 * beat, synced=True, flux=True)
        _, loop = self.prepare(True, True, timing)

        for offset in (0x20, 0x24):
            renderer = archive.allocate(0x500)
            archive.call(0x194030, renderer, 2)
            put(self.engine + offset, renderer)
        arm.mem_write(voice + 0x100, b"\0\0")
        put(CLOCK, *words(timing.command_frame), *words(timing.beat_tick), float_word(120 * speed))
        archive.call(0x1791E0, voice, CLOCK, *words(5 * beat - beat // 8), stack_args=(*words(6000), 0))
        _, entry, cache_rate, _ = self.requests[-1]
        assert word_float(cache_rate) == speed and entry == pair(*get(loop + 0xC, 2))
        self.prime_loop(entry, speed)

        if not hold:
            put(deck + 0x1C, *words(beat), *words(2 * beat))
            put(deck + 0xF4, *words(timing.command_frame), *words(14 * beat + beat // 2), float_word(120),
                0, 0, *words(timing.beat_tick))
            arm.mem_write(deck + 0xF1, b"\1")
            arm.mem_write(deck + 0x15, b"\1")
            archive.call(0x183100, deck, CLOCK, *words(timing.beat_tick), stack_args=(0,))
            released = get(self.engine + 0x20)[0]
            assert pair(*get(released + 0xC, 2)) * speed > self.file_frames
            put(deck + 0x3C, *words(8 * beat), *words(40_000_000))
            archive.call(0x181338, deck, CLOCK, *words(8 * beat), stack_args=(0, 0, 0))
            assert get(get(self.engine + 0x24)[0] + 0x1C0)[0] == 20

        context = archive.allocate(0x200)
        left, right, *scratch = (archive.allocate(4096 * 4) for _ in range(6))
        put(context, *scratch)
        put(context + 0x10, 0x1000, 0, left, right)
        put(context + 0x20, block, 0)
        put(context + 0x30, left, right, self.engine + 0x1C20, self.engine + 0x3C20)
        put(context + 0x44, float_word(1), 1, float_word(1), float_word(1))
        pcm = []
        for frame in range(timing.command_frame - CAPTURE, timing.command_frame + CAPTURE, block):
            put(context + 0x28, *words(frame))
            for buffer in (left, right, *scratch):
                arm.mem_write(buffer, bytes(block * 4))
            archive.call(0x194C40, loop, context)
            channels = [unpack(f"<{block}i", arm.mem_read(buffer, block * 4)) for buffer in (left, right)]
            pcm.extend(tuple(value / PCM_SCALE for value in stereo) for stereo in zip(*channels))
        return pcm[CAPTURE - HOST_PRE_TAP:2 * CAPTURE]


def host_capture(binary, source, speed, block, hold, streamed=False):
    settings = dict(environ, GENERIK_FIDELITY_CALLBACK_FRAMES=str(block),
                    GENERIK_FIDELITY_TERMINAL_TEMPO=str(int(120 * speed)),
                    GENERIK_FIDELITY_TERMINAL_MUSIC=str(source))
    if streamed:
        settings["GENERIK_FIDELITY_TERMINAL_STREAM"] = "1"
    mode = "terminal-stripe-flux-hold" if hold else "terminal-stripe-flux"
    return list(iter_unpack("<ff", check_output([binary, mode, str(CAPTURE)], env=settings)))


def envelope_comparison(changed, held, deadline):
    assert len(changed) == len(held) == CAPTURE + HOST_PRE_TAP
    assert changed[:HOST_PRE_TAP] == held[:HOST_PRE_TAP]
    stereo = held[:HOST_PRE_TAP + deadline]
    held_rms = tuple(sqrt(sum(value * value for value in channel) / len(stereo)) for channel in zip(*stereo))
    assert min(held_rms) > 0.001 and max(abs(left - right) for left, right in stereo) > 0.01
    errors = []
    for index, (actual, reference) in enumerate(zip(changed[HOST_PRE_TAP:], held[HOST_PRE_TAP:])):
        gain = min(1, max(0, 1 - (index - deadline + 1) / 256))
        errors.extend(abs(y - gain * x) for x, y in zip(reference, actual))
    return dict(peak_error=max(errors), held_channel_rms=held_rms)


def compare(binary, source, replay):
    for speed, block in product((0.75, 1.25), (64, 96, 128)):
        archive, archive_hold = (replay.capture(speed, block, hold) for hold in (False, True))
        host, host_hold = (host_capture(binary, source, speed, block, hold) for hold in (False, True))
        streamed, streamed_hold = (host_capture(binary, source, speed, block, hold, streamed=True)
                                   for hold in (False, True))
        assert (host, host_hold) == (streamed, streamed_hold), (speed, block)
        tempo = 120 * speed
        ticks = floor(0.012 * tempo * 4096 / 60 + 0.5)
        deadline = floor(ticks * RATE * 60 / (4096 * tempo)) - 255
        archived = envelope_comparison(archive, archive_hold, deadline)
        gen_erik = envelope_comparison(host, host_hold, deadline)
        assert max(archived["peak_error"], gen_erik["peak_error"]) < 0.00001, (speed, block, archived, gen_erik)
        yield dict(speed=speed, block=block, deadline=deadline, archive=archived, gen_erik=gen_erik)


if __name__ == "__main__":
    with wave.open(argv[3], "rb") as wave_file:
        assert (wave_file.getnchannels(), wave_file.getsampwidth(), wave_file.getframerate()) == (2, 2, RATE)
        pcm = wave_file.readframes(300_000)
    archive = ArchiveStretch(pcm)
    try:
        with TemporaryDirectory(prefix="generik-flux-") as directory:
            source = Path(directory) / "stereo.s16le"
            source.write_bytes(pcm)
            print(json.dumps(dict(pcm_sha256=sha256(pcm).hexdigest(),
                                  cases=list(compare(argv[2], source, StereoFluxTail(archive)))), indent=2))
    finally:
        archive.accelerate.close()
