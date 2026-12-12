"""Compare the first 512 frames of saved-loop pad recall with TDJ1."""

import argparse
from array import array
from itertools import product
import json
from pathlib import Path
from struct import iter_unpack
from subprocess import check_output
import sys
import wave

from arm_grid_tap_write import CLOCK_RATE, ret
from arm_hotcue_launch import arm, beat, deck, get, pair, put, regs, voice
from arm_key_lock_cache import CHUNK_FRAMES, OVERLAP_FRAMES
from arm_scrolling_freeze_pad_mix import CLOCK, OUTPUT_FRAME, PREROLL, SAVED_FRAME
from compare_freeze_pad_drag import MusicMixer, PCM_SCALE, SOURCE_FRAMES, archive_stretch_records, differences, prepare_stretch
import compare_key_lock
from compare_key_lock import ArchiveStretch, RATE, float_word, word_float


LEAD_IN = 1024
PAD_CAPTURE = 512


def capture_controller(lead_in=LEAD_IN):
    from arm_native_stored_loop import create_restored_cue
    from arm_scrolling_freeze_pad import PlotPad, initialize_plot_runtime, make_pad_packet, read_plot_packets
    from arm_stored_loop_recall import clock, controller, replay, time_per_beat, write_pair
    from arm_superslicer_row_ownership import initialize_modes

    class PadTakeover(PlotPad):
        def intercept(self, cpu, address):
            if address == 0x4CDD0:
                write_pair(cpu.reg_read(regs[1]), self.tick)
                ret(cpu)
                return True
            return super().intercept(cpu, address)

        def check(self, mode, _events):
            assert mode == 7 and self.preview_requests == [(clock, beat)]
            self.tick += round(lead_in * 2 * beat / RATE) - 32
            self.touch_event(0xA4)
            assert self.preview_requests == [(clock, beat), (self.tick, 6 * beat)]
            assert get(controller + 8)[0] == 2 and not arm.mem_read(deck + 0x15, 1)[0]
            assert not self.voice_actions
            return self.preview_requests

    initialize_plot_runtime()
    initialize_modes()
    cue, start, length = create_restored_cue(0, 6 * beat, 7 * beat)
    packets = read_plot_packets(2, time_per_beat, 41, 0)
    packets[0xA4] = make_pad_packet(0xA4)
    arm.ctl_flush_tb()
    probe = PadTakeover(False, False, False, time_per_beat, packets, False)
    return replay(6, False, False, False, False, probe.quantum, 0, start, length, 0xA6,
                  restored_cue=cue, clock_probe=probe, press=0x8A)


class OnsetMixer(MusicMixer):
    def install(self, speed, key_lock):
        super().install(speed, key_lock)
        arm.mem_write(voice + 0x4C, b"\0")

    def capture_onset(self, block, requests, waveform_records, pad_records, lead_in=LEAD_IN):
        (waveform_tick, waveform_source), (pad_tick, pad_source) = requests
        self.base_tick = waveform_tick
        self.stretched = waveform_records
        engine, renderers, render = self.prepare_preview(block, source_beat=waveform_source)
        waveform_read = pair(*get(renderers[0] + 0xC, 2)) * self.playback_rate
        put(voice + 0x50, SOURCE_FRAMES * CLOCK_RATE // RATE, 0)
        boundary = OUTPUT_FRAME + lead_in
        audio = [sample for frame in range(OUTPUT_FRAME, boundary, block) for sample in render(frame)[-1]]
        assert pair(*get(engine + 0x3C20, 2)) == boundary
        waveform_at_pad = pair(*get(engine + 0x1C20, 2))
        waveform_cursor_at_pad = pair(*get(renderers[0] + 0xC, 2)) * self.playback_rate

        self.stretched = pad_records
        cue = int(word_float(float_word(SAVED_FRAME / self.playback_rate)))
        self.seed(cue, 0, 0, stretched=True)
        # Place the controller's sampled beat tick at the callback that receives the pad request.
        put(CLOCK, boundary, 0, pad_tick, 0, float_word(120))
        put(CLOCK + 0x24, boundary, 0)
        self.requests.clear()
        self.archive.call(0x1791E0, voice, CLOCK, pad_tick, 0, stack_args=(pad_source, 0, 0))
        read = pair(*get(renderers[1] + 0xC, 2))
        assert pair(*get(renderers[1] + 0x190, 2)) == boundary - PREROLL
        assert pair(*get(renderers[0] + 0x198, 2)) == boundary - PREROLL
        assert self.requests == [(7, read, float_word(self.playback_rate), 3)]
        assert read == cue - int(PREROLL / self.playback_rate)
        last_wave, first_pad = None, None
        for frame in range(boundary, boundary + PAD_CAPTURE, block):
            outgoing, mixed, _ = render(frame)
            audio.extend(mixed)
            for index, (old, total) in enumerate(zip(outgoing, mixed, strict=True)):
                offset = frame - boundary + index
                if any(old):
                    last_wave = offset
                if first_pad is None and old != total:
                    first_pad = offset
        state = dict(waveform_first_read=waveform_read, waveform_at_pad=waveform_at_pad,
                     waveform_cursor_at_pad=waveform_cursor_at_pad,
                     pad_first_read=read * self.playback_rate,
                     first_pad_sample=first_pad, last_wave_sample=last_wave,
                     at_512=pair(*get(engine + 0x1C20, 2)))
        return state, [(l / PCM_SCALE, r / PCM_SCALE) for l, r in audio]


def compare(manifest, captures, excerpt, speed, block, archived, reference, waveform_frame, lead_in):
    rows = [row for row in manifest if (row["excerpt"], row["speed"], row["block"]) == (excerpt, speed, block)]
    assert len(rows) == 8
    capture = rows[0]
    state = {key: capture[key] for key in ("waveformStart", "waveformAtPad", "cueAtPad", "padOutput", "pad")}
    assert state["padOutput"] == lead_in and capture["cue"] == SAVED_FRAME
    size = (lead_in + PAD_CAPTURE) * 8
    body = (captures / capture["pcm"]).read_bytes()[:size]
    assert len(body) == size
    for row in rows[1:]:
        assert all(row[key] == value for key, value in state.items())
        assert (captures / row["pcm"]).read_bytes()[:size] == body
    candidate = [(2 * l, 2 * r) for l, r in iter_unpack("<2f", body)]
    fade = PREROLL + 1
    spans = dict(waveform_entry=(0, min(lead_in, fade)), fade=(lead_in, lead_in + fade),
                 pad=(lead_in + fade, lead_in + PAD_CAPTURE))
    if lead_in >= 2 * fade:
        spans["waveform"] = (lead_in - fade, lead_in)
    windows = {name: differences(reference[start:end], candidate[start:end]) for name, (start, end) in spans.items()}
    pad_end = lead_in + PAD_CAPTURE
    pad_start = pad_end - 96
    # Check the read offset independently of the outgoing preview and transition.
    expected_lag = round((archived["pad_first_read"] - state["cueAtPad"]) / speed)
    lags = range(expected_lag - 4, min(0, expected_lag + 4) + 1)
    best = min(lags, key=lambda lag: differences(reference[pad_start:pad_end],
                                                 candidate[pad_start + lag:pad_end + lag])["relative_rms"])
    remainder = differences(reference[pad_start:pad_end], candidate[pad_start + best:pad_end + best])
    return dict(excerpt=excerpt, speed=speed, block=block, waveform_cue=waveform_frame, archive=archived, app=state,
                windows=windows, pad_best_lag=best, aligned_pad=remainder)


def verify_envelope(archive_path, lead_in=LEAD_IN):
    requests = json.loads(check_output([sys.executable, __file__, archive_path, "--controller", str(lead_in)], text=True))
    tag = 1 << 20
    length = CHUNK_FRAMES + OVERLAP_FRAMES
    values, silence = array("i", [tag]) * length, array("i", [0]) * length

    def records(source, speed, channels):
        read = int(word_float(float_word(source / speed))) - int(PREROLL / speed)
        first = read // CHUNK_FRAMES
        return {chunk: channels for chunk in range(first, first + 5)}

    archive = ArchiveStretch(b"")
    mixer = OnsetMixer(archive)
    mixer.key_lock = True
    mixer.samples = [(0, 0)] * SOURCE_FRAMES
    fade = PREROLL + 1
    initial_frames = min(lead_in, fade)
    ramp = min(lead_in, PREROLL)
    try:
        for speed, block in product((0.8, 1.25), (64, 128, 256)):
            if lead_in % block:
                continue
            mixer.playback_rate = word_float(float_word(speed))
            waveform = records(RATE // 2, mixer.playback_rate, (values, silence))
            pad = records(SAVED_FRAME, mixer.playback_rate, (silence, values))
            state, audio = mixer.capture_onset(block, requests, waveform, pad, lead_in)
            entry = [(int(l * PCM_SCALE), int(r * PCM_SCALE)) for l, r in audio[:initial_frames]]
            observed = [(int(l * PCM_SCALE), int(r * PCM_SCALE)) for l, r in audio[lead_in:lead_in + fade]]
            read = round(state["waveform_first_read"] / mixer.playback_rate)
            segment = min(block, 128)

            def cache_gain(frame):
                position = read % CHUNK_FRAMES + frame
                return OVERLAP_FRAMES if position >= CHUNK_FRAMES and position % CHUNK_FRAMES < OVERLAP_FRAMES + frame % segment else fade

            initial = [(tag * frame * cache_gain(frame) // (fade * fade), 0) for frame in range(initial_frames)]
            expected = [(tag * max(0, ramp - frame) * cache_gain(lead_in + frame) // (fade * fade),
                         tag * frame // fade) for frame in range(fade)]
            assert entry == initial, (speed, block)
            assert observed == expected, (speed, block)
            assert state["last_wave_sample"] == ramp - 1 and state["first_pad_sample"] == 1
            print(json.dumps(dict(lead_in=lead_in, speed=speed, block=block, first=observed[0],
                                  middle=observed[128], last=observed[-1], last_wave=state["last_wave_sample"])))
    finally:
        archive.accelerate.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive")
    parser.add_argument("captures", type=Path)
    parser.add_argument("library", type=Path, help="Native cache comparison library, or - to compare the app capture directly.")
    parser.add_argument("excerpts", nargs="+", type=Path)
    parser.add_argument("--verify-pad-read", action="store_true")
    parser.add_argument("--verify-waveform-read", action="store_true")
    parser.add_argument("--verify-waveform-pcm", action="store_true")
    parser.add_argument("--lead-in", type=int, default=LEAD_IN)
    args = parser.parse_args()
    if args.lead_in < 64 or args.lead_in % 64:
        parser.error("The waveform lead-in must be a positive multiple of 64 frames.")
    requests = json.loads(check_output([sys.executable, __file__, args.archive, "--controller", str(args.lead_in)], text=True))
    waveform_frame = round(requests[0][1] * RATE / (2 * beat))
    assert round(requests[1][1] * RATE / (2 * beat)) == SAVED_FRAME
    manifest = json.loads((args.captures / "captures.json").read_text())
    compare_key_lock.SOURCE_FRAMES = SOURCE_FRAMES
    archive = ArchiveStretch(b"")
    mixer = OnsetMixer(archive)
    mixer.key_lock = True
    try:
        for excerpt in args.excerpts:
            with wave.open(str(excerpt), "rb") as reader:
                assert (reader.getnchannels(), reader.getsampwidth(), reader.getframerate()) == (2, 2, RATE)
                archive.pcm = reader.readframes(SOURCE_FRAMES)
            assert len(archive.pcm) == SOURCE_FRAMES * 4
            mixer.samples = list(iter_unpack("<hh", archive.pcm))
            for speed in (0.8, 1.25):
                mixer.playback_rate = word_float(float_word(speed))
                if args.library == Path("-"):
                    waveform_records = archive_stretch_records(mixer, waveform_frame)
                    pad_records = archive_stretch_records(mixer, SAVED_FRAME)
                else:
                    prepare_stretch(mixer, args.library, cue_frame=waveform_frame)
                    waveform_records = mixer.stretched
                    prepare_stretch(mixer, args.library)
                    pad_records = mixer.stretched
                for block in (size for size in (64, 128, 256) if args.lead_in % size == 0):
                    archived, reference = mixer.capture_onset(block, requests, waveform_records, pad_records, args.lead_in)
                    result = compare(manifest, args.captures, excerpt.name, speed, block, archived, reference, waveform_frame,
                                     args.lead_in)
                    print(json.dumps(result), flush=True)
                    if args.verify_pad_read:
                        assert abs(result["app"]["cueAtPad"] - archived["pad_first_read"]) < 1e-6, result
                        assert abs(result["app"]["pad"] - archived["at_512"]) < 1, result
                        assert result["pad_best_lag"] == 0 and result["windows"]["pad"]["relative_rms"] < 1e-5, result
                    if args.verify_waveform_read:
                        assert abs(result["app"]["waveformStart"] - archived["waveform_first_read"]) < 1e-6, result
                        assert abs(result["app"]["waveformAtPad"] - archived["waveform_cursor_at_pad"]) < 1, result
                    if args.verify_waveform_pcm:
                        if "waveform" in result["windows"]:
                            assert result["windows"]["waveform"]["relative_rms"] < 1e-4, result
                        assert result["windows"]["waveform_entry"]["relative_rms"] < 0.005, result
                        fade_limit = 0.005 if args.lead_in < PREROLL + 1 else 1e-4
                        assert result["windows"]["fade"]["relative_rms"] < fade_limit, result
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    if "--controller" in sys.argv:
        print(json.dumps(capture_controller(int(sys.argv[3]) if len(sys.argv) > 3 else LEAD_IN)))
    elif "--envelope" in sys.argv:
        verify_envelope(sys.argv[1], int(sys.argv[3]) if len(sys.argv) > 3 else LEAD_IN)
    else:
        main()
