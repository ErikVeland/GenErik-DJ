"""Compare live Key Lock changes on the same stereo PCM and separate held controls."""

from hashlib import sha256
from itertools import product
import json
from math import log10, sqrt
from pathlib import Path
from struct import iter_unpack, pack, unpack
from subprocess import run
import sys
import wave

from arm_hotcue_launch import arm, get, put
from arm_key_lock_cache import CHUNK_FRAMES
from arm_key_lock_handoff import KeyLockHandoff
from arm_s2mk2_keylock_audio import PCM_SCALE, stretched_chunks
from compare_key_lock import ArchiveStretch, RATE, SOURCE_FRAMES


class StereoKeyLockHandoff(KeyLockHandoff):
    stereo_pcm = True

    def __init__(self, archive, data, speeds):
        samples = unpack(f"<{SOURCE_FRAMES * 2}h", data)
        self.channels = samples[::2], samples[1::2]
        self.stretched = {speed: stretched_chunks(archive, speed, end_source=90_000) for speed in speeds}
        super().__init__(archive)

    def cache_block(self, index, chunk, speed, tag):
        if speed == 1:
            start = chunk * CHUNK_FRAMES
            samples = [channel[start:start + CHUNK_FRAMES] for channel in self.channels]
            if start < 0 or len(samples[0]) != CHUNK_FRAMES:
                return
            pcm = [pack(f"<{CHUNK_FRAMES}i", *(sample * 512 for sample in channel)) for channel in samples]
        else:
            pcm = self.stretched[speed].get(chunk)
            if pcm is None:
                return
        super().cache_block(index, chunk, speed, tag)
        cache = self.caches[index]
        record = cache + 0x25000 + (get(cache + 0x30B94)[0] - 1) * 0x30
        for address, channel in zip(get(record + 8, 2), pcm):
            arm.mem_write(address, channel)


def comparison(changed, held, start, end):
    output = [channel[start:end] for channel in changed]
    control = [channel[start:end] for channel in held]
    assert all(len(channel) == end - start for channel in (*output, *control))
    energy = sum(sample * sample for channel in output for sample in channel)
    reference_energy = sum(sample * sample for channel in control for sample in channel)
    error = sum((a - b) ** 2 for ch, reference in zip(output, control) for a, b in zip(ch, reference))
    return {
        "rms_change": sqrt(error / (2 * (end - start))),
        "level_change_db": 10 * log10(energy / reference_energy),
        "silent_frames": sum(a == b == 0 for a, b in zip(*output)),
        "peak_step": max(abs(a - b) for channel in changed
                         for a, b in zip(channel[start - 1:end - 1], channel[start:end])),
    }


def handoff(changed, held, event):
    samples = list(zip(*changed))[event:]
    control = list(zip(*held))[event:]
    return {
        "first_changed_frame": next(index for index, pair in enumerate(zip(samples, control)) if pair[0] != pair[1]),
        "silent_frames": sum(left == right == 0 for left, right in samples),
    }


def native(probe, pcm, archived, block, speed, enable, toggle, loop):
    output = run([str(probe), str(pcm), str(SOURCE_FRAMES), str(archived["start_source"]),
                  str(speed), str(int(enable)), str(int(toggle)), str(block), str(len(archived["pcm"][0])), str(int(loop))],
                 check=True, capture_output=True)
    left, right, cue_left, cue_right = zip(*iter_unpack("<4f", output.stdout))
    after = block * 6
    cue_sample = cue_right[after]
    assert set(cue_left[after:]) == {0.0} and set(cue_right[after:]) == {cue_sample}
    assert abs(cue_sample - 0.0625 * 0.85) < 1e-7
    return (left, right), float(output.stderr), cue_sample


def main():
    if len(sys.argv) != 5:
        raise SystemExit("Use compare_key_lock_toggle.py ARCHIVE HOST_PROBE INPUT_WAVE OUTPUT_PCM")
    _, _, probe, source, raw = sys.argv
    with wave.open(source, "rb") as music:
        assert (music.getnchannels(), music.getsampwidth(), music.getframerate()) == (2, 2, RATE)
        data = music.readframes(SOURCE_FRAMES)
    assert len(data) == SOURCE_FRAMES * 4
    raw = Path(raw)
    raw.write_bytes(data)
    speeds = (0.8, 1.25)
    archive = ArchiveStretch(data)
    try:
        put(0x798098, archive.allocate(16))
        put(get(0x798098)[0], 3)
        replay = StereoKeyLockHandoff(archive, data, speeds)
        for block, speed, enable, loop in product((128,), speeds, (False, True), (False, True)):
            ref = replay.run(block, speed, enable, loop=loop, capture=True)
            held = replay.run(block, speed, enable, loop=loop, capture=True, toggle=False)
            assert ref["event_source"] == held["event_source"]
            a = [[sample / PCM_SCALE for sample in ch] for ch in ref["pcm"]]
            ac = [[sample / PCM_SCALE for sample in ch] for ch in held["pcm"]]
            if len(a[0]) != len(ac[0]):
                raise ValueError("Archive control length differs.")
            n, source_frame, cue_sample = native(probe, raw, ref, block, speed, enable, True, loop)
            nc, held_frame, held_cue = native(probe, raw, ref, block, speed, enable, False, loop)
            event = block * 6
            assert held_cue == cue_sample
            assert held_frame == source_frame and all(ch[:event] == ctl[:event] for ch, ctl in zip(a, ac))
            assert all(ch[:event] == ctl[:event] for ch, ctl in zip(n, nc))
            assert abs(ref["event_source"] - source_frame) <= 1
            fade = event + ref["delay"] - 255
            windows = {"command": (event, event + 256), "archive_fade": (fade, fade + 255),
                       "settled": (fade + 384, fade + 640)}
            print(json.dumps({
                "source_sha256": sha256(data).hexdigest(), "block": block, "speed": speed, "enabled": enable, "loop": loop,
                "archive_deadline_frames": ref["delay"], "archive_command_source": ref["event_source"],
                "native_command_source": source_frame, "native_peer_cue_sample": cue_sample,
                "archive_wraps": ref.get("wraps"),
                "archive_handoff": handoff(a, ac, event), "native_handoff": handoff(n, nc, event),
                "archive": {name: comparison(a, ac, *bounds) for name, bounds in windows.items()},
                "native": {name: comparison(n, nc, *bounds) for name, bounds in windows.items()},
            }), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
