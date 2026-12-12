"""Replay TDJ1's queued Freeze wave on a fixed 120 BPM reference clock."""

from array import array
from itertools import product
import json
from math import floor
from subprocess import check_output
import sys

from arm_hotcue_launch import arm, beat, get, pair, put
from arm_key_lock_cache import CHUNK_FRAMES, OVERLAP_FRAMES
from arm_scratch_release_cache import TAG
from arm_scrolling_freeze_pad_mix import CLOCK, MovedLiftMixer, OUTPUT_FRAME, PREROLL
from compare_freeze_pad_drag import SOURCE_FRAMES
from compare_freeze_pad_onset import OnsetMixer
from compare_key_lock import ArchiveStretch, RATE, float_word, word_float


def capture_controller():
    from arm_native_stored_loop import create_restored_cue
    from arm_scrolling_freeze_pad import initialize_plot_runtime, read_plot_packets
    from arm_scrolling_freeze_pad_clock import PreviewClock, SOURCE_TIME
    from arm_stored_loop_recall import clock, replay, time_per_beat
    from arm_superslicer_row_ownership import initialize_modes

    class QueuedPreview(PreviewClock):
        def check(self, mode, _events):
            source = SOURCE_TIME * beat // time_per_beat
            target = clock + (source - clock) % self.quantum
            assert mode == 7 and self.preview_requests == [(target, source)] and target > clock
            return clock, target, source

    initialize_plot_runtime()
    initialize_modes()
    cue, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    packets = read_plot_packets(2, SOURCE_TIME, 41, 0)
    arm.ctl_flush_tb()
    probe = QueuedPreview(True, True, False, 6 * beat, 0, (0, OUTPUT_FRAME), packets)
    return replay(6, False, True, False, False, probe.quantum, 0, seek, length, 0x94,
                  restored_cue=cue, clock_probe=probe, press=0x8A)


def verify_queued_preview(archive_path):
    command, target, source = json.loads(check_output([sys.executable, __file__, archive_path, "--controller"], text=True))
    cue = round(source * RATE / (2 * beat))
    tag = 1 << 20
    value = array("i", [tag]) * (CHUNK_FRAMES + OVERLAP_FRAMES)
    archive = ArchiveStretch(b"")
    mixer = OnsetMixer(archive)
    mixer.key_lock = True
    mixer.samples = [(0, 0)] * SOURCE_FRAMES
    fade = PREROLL + 1
    try:
        for delay, speed, block in product((None, 64, 128, 255, 256, 512), (0.8, 1.25), (64, 128, 256)):
            mixer.base_tick = command if delay is None else target
            mixer.preview_output_offset = delay or 0
            mixer.playback_rate = word_float(float_word(speed))
            read = int(word_float(float_word(cue / mixer.playback_rate))) - int(PREROLL / mixer.playback_rate)
            first = read // CHUNK_FRAMES
            mixer.stretched = {chunk: (value, value) for chunk in range(first, first + 5)}
            _, renderers, render = mixer.prepare_preview(block, source_beat=source, target_beat=target)
            start = pair(*get(renderers[0] + 0x190, 2)) - OUTPUT_FRAME
            deadline = start + PREROLL
            assert delay is None or deadline == delay
            assert pair(*get(renderers[0] + 0xC, 2)) == read
            put(CLOCK, OUTPUT_FRAME + (delay or 0), 0, mixer.base_tick, 0, float_word(120))

            audio = [sample for begin in range(0, deadline + fade * 2, block)
                     for sample in render(OUTPUT_FRAME + begin)[-1]]
            first_audible = next(i for i, (left, right) in enumerate(audio) if left or right)
            assert first_audible == max(0, start) + 1
            # The archive can round the entry gain by one step at a render or cache boundary.
            for index, (left, right) in enumerate(audio[max(0, start):max(0, start) + fade]):
                expected = tag * index // fade
                assert left == right and abs(left - expected) <= tag // fade, (deadline, speed, block, index, left, right, expected)
            print(json.dumps(dict(deadline=deadline, captured_controller_clock=delay is None, block=block,
                                  speed=speed, source_read=read * mixer.playback_rate, first_audible=first_audible)))
    finally:
        archive.accelerate.close()


def verify_cache_overlap(archive_path):
    command, target, _ = json.loads(check_output([sys.executable, __file__, archive_path, "--controller"], text=True))
    tag = 1 << 20
    record_frames = CHUNK_FRAMES + OVERLAP_FRAMES
    value = array("i", [tag]) * record_frames
    silence = array("i", [0]) * record_frames
    archive = ArchiveStretch(b"")
    mixer = OnsetMixer(archive)
    mixer.key_lock = True
    mixer.samples = [(0, 0)] * SOURCE_FRAMES
    fade = PREROLL + 1
    try:
        for delay, speed, block, source in product((None, 64, 128), (0.8, 1.25), (64, 128, 256, 512), (beat, 10240, 6 * beat)):
            mixer.base_tick = command if delay is None else target
            mixer.preview_output_offset = delay or 0
            mixer.playback_rate = word_float(float_word(speed))
            cue = round(source * RATE / (2 * beat))
            read = int(word_float(float_word(cue / mixer.playback_rate))) - int(PREROLL / mixer.playback_rate)
            first = read // CHUNK_FRAMES
            mixer.stretched = {first + chunk: (value, value if chunk % 2 else silence) for chunk in range(6)}
            engine, renderers, render = mixer.prepare_preview(block, following_frames=8192, source_beat=source, target_beat=target)
            start = max(0, pair(*get(renderers[0] + 0x190, 2)) - OUTPUT_FRAME)
            put(CLOCK, OUTPUT_FRAME + (delay or 0), 0, mixer.base_tick, 0, float_word(120))
            overlap_samples = 0
            reports = 0
            segment_frames = min(block, 128)
            for begin in range(0, start + 4600, block):
                active = max(begin, start)
                for frame, (left, right) in enumerate(render(OUTPUT_FRAME + begin)[-1], begin):
                    if frame < start:
                        assert (left, right) == (0, 0)
                        continue
                    age = frame - start
                    segment = active + (frame - active) // segment_frames * segment_frames
                    cursor = read + age
                    chunk, inside = divmod(cursor, CHUNK_FRAMES)
                    overlaps = chunk > first and read + segment - start < chunk * CHUNK_FRAMES + OVERLAP_FRAMES
                    new_gain = min(inside, OVERLAP_FRAMES) if overlaps else fade
                    old_gain = OVERLAP_FRAMES - new_gain if overlaps else 0
                    wave_gain = min(age, PREROLL) if segment < start + fade else fade
                    right_gain = new_gain if (chunk - first) % 2 else old_gain
                    expected = (tag * (new_gain + old_gain) * wave_gain // (fade * fade),
                                tag * right_gain * wave_gain // (fade * fade))
                    assert (left, right) == expected, (delay, speed, block, source, frame, (left, right), expected)
                    overlap_samples += overlaps
                elapsed = max(0, begin + block - start)
                cursor = pair(*get(renderers[0] + 0xC, 2))
                assert cursor == read + elapsed
                report = pair(*get(engine + 0x1C20, 2))
                expected_report = floor(cursor * mixer.playback_rate + 0.5) + max(0, PREROLL - elapsed) if elapsed else 0
                assert report == expected_report, (speed, block, source, elapsed, report, expected_report)
                reports += elapsed > 0
            assert overlap_samples > 0
            print(json.dumps(dict(speed=speed, block=block, delay=delay, source=source, read=read,
                                  start=start, overlap_samples=overlap_samples, reports=reports)))
    finally:
        archive.accelerate.close()


class ColdMixer(MovedLiftMixer):
    stretch_ready = False

    def seed(self, frame, left, right, following_frames=4096, *, stretched=False):
        if self.stretch_ready or not stretched:
            super().seed(frame, left, right, following_frames, stretched=stretched)


def verify_cold_preview(archive_path):
    command, target, source = json.loads(check_output([sys.executable, __file__, archive_path, "--controller"], text=True))
    archive = ArchiveStretch(b"")
    mixer = ColdMixer(archive)
    mixer.key_lock = True
    mixer.base_tick = command
    try:
        for speed, block, delay in product((0.8, 1.25), (64, 128, 256), (-512, 0, 64, 255, 512, None)):
            mixer.playback_rate = word_float(float_word(speed))
            mixer.stretch_ready = False
            _, renderers, render = mixer.prepare_preview(block, source_beat=source, target_beat=target)
            voice = renderers[0]
            start = pair(*get(voice + 0x190, 2)) - OUTPUT_FRAME
            first_read = pair(*get(voice + 0xC, 2))
            publication = None
            read_at_publication = None
            audio = []
            for begin in range(0, start + 1280, block):
                cursor = pair(*get(voice + 0xC, 2))
                assert cursor == first_read + max(0, begin - start)
                if publication is None and delay is not None and begin >= start + delay:
                    publication = begin
                    read_at_publication = cursor
                    mixer.stretch_ready = True
                    mixer.seed(cursor, TAG * 2, TAG // 2, stretched=True)
                audio.extend(render(OUTPUT_FRAME + begin)[-1])
            first_audible = next((i for i, sample in enumerate(audio) if any(sample)), None)
            fade_start = None if publication is None else max(start, publication)
            assert first_audible == (None if fade_start is None else fade_start + 1)
            if publication is not None:
                steady = audio[-1][0]
                assert steady > 0
                for age, (left, _) in enumerate(audio[fade_start:fade_start + PREROLL + 1]):
                    expected = steady * age / (PREROLL + 1)
                    assert abs(left - expected) <= 2 * steady / (PREROLL + 1), (speed, block, delay, age)
            print(json.dumps(dict(speed=speed, block=block, deadline=start + PREROLL, delay=delay,
                                  publication=publication, first_audible=first_audible,
                                  first_read=first_read, read_at_publication=read_at_publication)))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    if "--controller" in sys.argv:
        print(json.dumps(capture_controller()))
    elif "--cache-overlap" in sys.argv:
        verify_cache_overlap(sys.argv[1])
    elif "--cold" in sys.argv:
        verify_cold_preview(sys.argv[1])
    else:
        verify_queued_preview(sys.argv[1])
