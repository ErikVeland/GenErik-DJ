"""Compare the saved-loop Freeze app gesture with the archived TDJ1 mixer."""

import argparse
from hashlib import sha256
import json
from pathlib import Path
from struct import iter_unpack
from subprocess import check_output
import sys
import wave

from arm_grid_tap_write import CLOCK_RATE
from arm_scrolling_freeze_pad_mix import OUTPUT_FRAME, PREROLL, SAVED_FRAME
from compare_freeze_pad_drag import MusicMixer, PCM_SCALE, PRE_DRAG, SOURCE_FRAMES, differences, inner, prepare_stretch
import compare_key_lock
from compare_key_lock import ArchiveStretch, RATE, float_word, word_float


def compare(capture, candidate, mixer, template):
    block, duration = capture["block"], capture["duration"]
    archive, pad, drag = mixer.capture_drag(template, block, duration, False)
    reference = [(l / PCM_SCALE, r / PCM_SCALE) for l, r in pad + drag]
    assert len(reference) == len(candidate) == PRE_DRAG + duration + 1024
    assert capture["liftOutput"] - capture["padOutput"] == 512 + duration
    assert capture["masterBeatAtPad"] == 0
    lift = PRE_DRAG + duration
    scratch = slice(PRE_DRAG + 256, lift)
    # The app includes the default 0.5 master gain. The archive capture is pre-master.
    candidate = [(2 * l, 2 * r) for l, r in candidate]
    gain = inner(reference[scratch], candidate[scratch]) / inner(candidate[scratch], candidate[scratch])
    assert abs(gain - 1) < 0.001, (capture, gain)

    spans = dict(pad=(0, PRE_DRAG), drag_entry=(PRE_DRAG, PRE_DRAG + 256),
                 scratch=(scratch.start, scratch.stop))
    deadline = archive["deadline"] - OUTPUT_FRAME
    archive_return = (archive["replacement_source"] + PREROLL) * archive["cache_speed"]
    result = dict(
        archive_scratch=archive["anchor_frame"] - PREROLL,
        archive_lift_source=archive["outgoing_at_lift"],
        archive_return=archive_return,
        archive_deadline=deadline,
        scratch_error=capture["scratch"] - (archive["anchor_frame"] - PREROLL),
        lift_source_error=capture["atLift"] - archive["outgoing_at_lift"],
    )
    assert capture["parked"] == SAVED_FRAME
    start = PRE_DRAG + deadline - 512
    spans.update(lift_fade=(start - PREROLL, start), continuation=(start + 64, len(reference) - 8))
    late = slice(*spans["continuation"])
    lag = min(range(-8, 9), key=lambda offset: differences(
        reference[late], candidate[late.start + offset:late.stop + offset])["relative_rms"])
    result.update(deadline_error=round(capture["deadline"] * RATE / 2) - deadline,
                  source_return_error=capture["jump"] - archive_return,
                  settled_error=capture["settled"] - archive["settled_cursor"] * archive["cache_speed"],
                  settled_lag=lag)
    assert result["deadline_error"] == 0 and abs(result["source_return_error"]) < 0.001 and lag == 0, result
    if capture["padFirst"]:
        eventual_park = template["eventual_park_source"] * RATE // CLOCK_RATE
        assert capture["parked"] == eventual_park
        assert any(candidate[-1]) and any(reference[-1])
        result.update(archive_park_on_first_lift=False, archive_eventual_park=eventual_park,
                      app_last_audible_after_lift=max((i + 1 for i, sample in enumerate(candidate[lift:])
                                                       if any(sample)), default=0),
                      tdj1_last_audible_after_lift=max((i + 1 for i, sample in enumerate(reference[lift:])
                                                        if any(sample)), default=0))
    result["windows"] = {name: differences(reference[start:end], candidate[start:end])
                         for name, (start, end) in spans.items()}
    assert result["windows"]["lift_fade"]["relative_rms"] < 0.004, result
    assert result["windows"]["continuation"]["relative_rms"] < 0.002, result
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive")
    parser.add_argument("captures", type=Path)
    parser.add_argument("library", type=Path)
    parser.add_argument("excerpts", type=Path, nargs="+")
    args = parser.parse_args()

    source = Path(__file__).with_name("arm_scrolling_freeze_pad_mix.py")
    templates = {
        pad_first: json.loads(check_output([sys.executable, source, args.archive, option], text=True))[0]
        for pad_first, option in ((False, "--capture"), (True, "--capture-pad-first"))
    }
    manifest = json.loads((args.captures / "captures.json").read_text())
    captures = {(row["excerpt"], row["speed"], row["block"], row["duration"], row["padFirst"], row["streamed"]): row
                for row in manifest}
    assert len(captures) == len(manifest) == len(args.excerpts) * 48
    compare_key_lock.SOURCE_FRAMES = SOURCE_FRAMES
    archive = ArchiveStretch(b"")
    mixer = MusicMixer(archive)
    mixer.key_lock = True
    try:
        for excerpt in args.excerpts:
            with wave.open(str(excerpt), "rb") as file:
                assert (file.getnchannels(), file.getsampwidth(), file.getframerate()) == (2, 2, RATE)
                pcm = file.readframes(SOURCE_FRAMES)
            assert len(pcm) == SOURCE_FRAMES * 4
            archive.pcm = pcm
            mixer.samples = list(iter_unpack("<hh", pcm))
            for speed in (0.8, 1.25):
                mixer.playback_rate = word_float(float_word(speed))
                # Align the already admitted pad read. Initial pad onset is a separate comparison.
                mixer.preview_output_offset = PREROLL - int(PREROLL / mixer.playback_rate)
                prepare_stretch(mixer, args.library)
                for block in (64, 128, 256):
                    for duration in (512, 3584):
                        for pad_first in (False, True):
                            key = (excerpt.name, speed, block, duration, pad_first)
                            host = captures[(*key, False)]
                            streamed = captures[(*key, True)]
                            assert all(host[field] == streamed[field] for field in host if field not in ("pcm", "streamed"))
                            candidate = (args.captures / host["pcm"]).read_bytes()
                            assert candidate == (args.captures / streamed["pcm"]).read_bytes()
                            result = compare(host, list(iter_unpack("<2f", candidate)), mixer, templates[pad_first])
                            print(json.dumps(dict(host=host, pcm_sha256=sha256(candidate).hexdigest(), **result)))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
