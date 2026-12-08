"""Export the GenErik DJ header and search loops from the Demon Beat track."""

import argparse
from array import array
from dataclasses import dataclass
import json
from pathlib import Path
import subprocess


FPS = 30
LENGTH = 8
AUDIO_START = 1.035
FADE_FRAMES = 8
# Start at a quiet point to keep AAC edge artefacts below nearby sample changes.
ROTATE_FRAMES = 15
AUDIO_RATE = 48_000


@dataclass(frozen=True)
class Placement:
    name: str
    width: int
    height: int

PLACEMENTS = (
    Placement("product-page-header", 3840, 1646),
    Placement("search-results", 1920, 1280),
)


def call(*args):
    subprocess.run(args, check=True)


def envelope(audio, band, columns):
    cycle_samples = LENGTH * AUDIO_RATE
    # Measure the middle cycle so the filters have continuous input at both ends.
    pcm = subprocess.check_output([
        "ffmpeg", "-nostdin", "-v", "error", "-stream_loop", "2", "-i", audio,
        "-af", f"{band},atrim=start_sample={cycle_samples}:end_sample={cycle_samples * 2}",
        "-ac", "1", "-f", "f32le", "-",
    ])
    samples = array("f")
    samples.frombytes(pcm)
    assert len(samples) == cycle_samples
    step = cycle_samples // columns
    assert step * columns == cycle_samples
    peaks = [max(map(abs, samples[x:x + step])) for x in range(0, cycle_samples, step)]
    reference = sorted(peaks)[int(columns * 0.99)]
    return [min(1, max(0, (peak / reference - 0.008))) ** 0.72 for peak in peaks]


def soundtrack(track, output):
    loop = LENGTH * AUDIO_RATE
    overlap = FADE_FRAMES * AUDIO_RATE // FPS
    start = round(AUDIO_START * AUDIO_RATE)
    rotation = ROTATE_FRAMES * AUDIO_RATE // FPS
    filter_graph = (
        f"[0:a]aresample={AUDIO_RATE},asplit=3[allbody][alltail][allhead];"
        f"[allbody]atrim=start_sample={start + overlap}:end_sample={start + loop},asetpts=PTS-STARTPTS[body];"
        f"[alltail]atrim=start_sample={start + loop}:end_sample={start + loop + overlap},asetpts=PTS-STARTPTS[tail];"
        f"[allhead]atrim=start_sample={start}:end_sample={start + overlap},asetpts=PTS-STARTPTS[head];"
        f"[tail][head]acrossfade=ns={overlap}:c1=hsin:c2=hsin[join];"
        "[body][join]concat=n=2:v=0:a=1,asplit[long][short];"
        f"[long]atrim=start_sample={rotation},asetpts=PTS-STARTPTS[lead];"
        f"[short]atrim=end_sample={rotation},asetpts=PTS-STARTPTS[follow];"
        "[lead][follow]concat=n=2:v=0:a=1,volume=-2dB[audio]"
    )
    call("ffmpeg", "-nostdin", "-v", "error", "-y", "-i", track,
         "-filter_complex", filter_graph, "-map", "[audio]", "-c:a", "pcm_s24le", output)


def render(placement, audio, output, frame_only):
    stem = f"generik-dj-{placement.name}-{placement.width}x{placement.height}"
    waveform = output / f"waveform-{placement.name}.png"
    bands = output / f"waveform-{placement.name}.json"
    overlay = output / f"overlay-{placement.name}.png"
    scripts = Path(__file__).resolve().parent
    mark = scripts.parent / "Sources/TDJInterface/Resources/HeaderArtwork/GenErikHeaderMark.png"

    period = placement.width * 2
    frames = LENGTH * FPS
    pixels_per_frame = period // frames
    assert pixels_per_frame * frames == period
    bands.write_text(json.dumps([
        envelope(audio, "lowpass=f=165", period),
        envelope(audio, "highpass=f=165", period),
    ]))
    call("swift", scripts / "store-video-waveform.swift", bands, waveform, str(placement.height))
    call("swift", scripts / "store-video-overlay.swift",
         str(placement.width), str(placement.height), overlay, mark)

    # The two tiles share one period. Frame 240 would crop the same pixels as frame zero.
    filter_graph = (
        f"[0:v]loop=loop=-1:size=1,setpts=N,crop={placement.width}:{placement.height}:"
        f"x='mod(n*{pixels_per_frame}+{period - placement.width // 2},{period})':y=0[wave];"
        "[1:v]loop=loop=-1:size=1,setpts=N[plate];"
        "[wave][plate]overlay=format=yuv420:shortest=1,setsar=1[video]"
    )
    base = (
        "ffmpeg", "-nostdin", "-v", "error", "-y",
        "-framerate", str(FPS), "-i", waveform,
        "-framerate", str(FPS), "-i", overlay,
        "-i", audio, "-filter_complex_threads", "2", "-filter_complex", filter_graph,
        "-map", "[video]",
    )
    if frame_only:
        call(*base, "-frames:v", "1", "-update", "1", output / f"{stem}.png")
    else:
        call(*base, "-map", "2:a", "-t", str(LENGTH), "-r", str(FPS),
             "-c:v", "libx264", "-preset", "fast", "-crf", "17", "-threads", "4",
             "-pix_fmt", "yuv420p", "-color_range", "tv", "-colorspace", "bt709",
             "-color_primaries", "bt709", "-color_trc", "bt709",
             "-c:a", "aac", "-b:a", "256k",
             "-metadata", "title=GenErik DJ", "-metadata", "artist=GenErik",
             "-metadata", "comment=Soundtrack: Demon Beat by GenErik", "-movflags", "+faststart",
             output / f"{stem}.mp4")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("track", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--frame-only", action="store_true")
    arguments = parser.parse_args()
    arguments.output.mkdir(parents=True, exist_ok=True)
    audio = arguments.output / "demon-beat-loop.wav"
    soundtrack(arguments.track, audio)
    for placement in PLACEMENTS:
        render(placement, audio, arguments.output, arguments.frame_only)


if __name__ == "__main__":
    main()
