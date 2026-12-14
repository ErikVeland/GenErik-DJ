"""Run the archived detail waveform on local 44.1 kHz stereo WAV fixtures."""

import hashlib
import json
import struct
import sys
import wave
from pathlib import Path

from arm_waveform_reducer import FRAMES, REFERENCE_SHA256, SAMPLE_RATE
from arm_waveform_viewport import BYTES_PER_BLOCK, SOURCE_FRAMES_PER_BLOCK, WIDTH, DetailViewport


def read_pcm(path):
    with wave.open(str(path), "rb") as source:
        assert (source.getnchannels(), source.getsampwidth(), source.getframerate()) == (2, 2, SAMPLE_RATE)
        return source.readframes(source.getnframes())


def reduce_stream(viewport, samples, chunk):
    viewport.reset_reducer()
    return b"".join(viewport.reduce_block(samples[start:start + chunk]) for start in range(0, len(samples), chunk))


def project_music(viewport, stream, left, frames_per_pixel):
    span = WIDTH * frames_per_pixel
    first_block = left // SOURCE_FRAMES_PER_BLOCK
    _, meshes = viewport.project(left, frames_per_pixel, stream[first_block * BYTES_PER_BLOCK:])
    # The centre pair of each four-vertex strip section shares the source position.
    return [[(left + mesh[i + 1][0] * span, max(abs(y) for _, y in mesh[i:i + 4]))
             for i in range(0, len(mesh), 4)] for mesh in meshes]


def main():
    archive = Path(sys.argv[1]).read_bytes()
    assert hashlib.sha256(archive).hexdigest() == REFERENCE_SHA256
    viewport = DetailViewport(archive)
    tracks = {}
    for path in map(Path, sys.argv[2:]):
        pcm = read_pcm(path)
        # Supply a controlled stereo average at the original reducer's numerical scale.
        samples = [(left + right) * 0.5 for left, right in struct.iter_unpack("<hh", pcm)]
        frames = len(samples)
        samples.extend([0.0] * ((-frames) % FRAMES + 2 * FRAMES))
        stream = reduce_stream(viewport, samples, FRAMES)
        assert stream == reduce_stream(viewport, samples, SOURCE_FRAMES_PER_BLOCK)
        cases = []
        for frames_per_pixel in (8, 32, 48, 128):
            span = WIDTH * frames_per_pixel
            for left in range(0, frames - span, span):
                cases.append({"left": left, "fpp": frames_per_pixel,
                              "bands": project_music(viewport, stream, left, frames_per_pixel)})
        assert path.stem not in tracks and cases
        tracks[path.stem] = {"pcm_sha256": hashlib.sha256(pcm).hexdigest(), "frames": frames, "cases": cases}
    print(json.dumps(tracks))


if __name__ == "__main__":
    main()
