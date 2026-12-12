"""Replay TDJ1's queued Freeze wave on a fixed 120 BPM reference clock."""

from array import array
from itertools import product
import json
from subprocess import check_output
import sys

from arm_hotcue_launch import arm, beat, get, pair, put
from arm_key_lock_cache import CHUNK_FRAMES, OVERLAP_FRAMES
from arm_scrolling_freeze_pad_mix import CLOCK, OUTPUT_FRAME, PREROLL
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


if __name__ == "__main__":
    if "--controller" in sys.argv:
        print(json.dumps(capture_controller()))
    else:
        verify_queued_preview(sys.argv[1])
