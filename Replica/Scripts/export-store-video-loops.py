"""Export the GenErik DJ header and search loops from the iPad capture and soundtrack."""

import argparse
from dataclasses import dataclass
from pathlib import Path
import subprocess


FPS = 30
LENGTH = 8
VIDEO_START = 9.2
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
    waveform_x: int
    waveform_width: int
    waveform_height: int
    upper_y: int
    lower_y: int


PLACEMENTS = (
    Placement("product-page-header", 3840, 1646, 118, 1460, 314, 188, 964),
    Placement("search-results", 1920, 1280, 336, 1080, 334, 184, 968),
)


def call(*args):
    subprocess.run(args, check=True)


def video_filter(placement, frame_only):
    frames = LENGTH * FPS
    if frame_only:
        overlap = "[0:v]fps=30[cycle];"
    else:
        overlap = (
            f"[0:v]fps={FPS},split=3[allbody][alltail][allhead];"
            f"[allbody]trim=start_frame={FADE_FRAMES}:end_frame={frames},setpts=PTS-STARTPTS[body];"
            f"[alltail]trim=start_frame={frames}:end_frame={frames + FADE_FRAMES},setpts=PTS-STARTPTS[tail];"
            f"[allhead]trim=end_frame={FADE_FRAMES},setpts=PTS-STARTPTS[head];"
            f"[tail][head]blend=all_expr='A+(B-A)*N/{FADE_FRAMES}':shortest=1[join];"
            "[body][join]concat=n=2:v=1:a=0,split[long][short];"
            f"[long]trim=start_frame={ROTATE_FRAMES},setpts=PTS-STARTPTS[lead];"
            f"[short]trim=end_frame={ROTATE_FRAMES},setpts=PTS-STARTPTS[follow];"
            "[lead][follow]concat=n=2:v=1:a=0[cycle];"
        )
    upper_height = 2 * ((placement.height + 2) // 4)
    lower_height = placement.height - upper_height
    upper = (
        f"[a]crop={placement.waveform_width}:{placement.waveform_height}:{placement.waveform_x}:{placement.upper_y},"
        f"scale={placement.width}:{upper_height}:flags=lanczos:in_range=full:out_range=limited,"
        "eq=gamma=1.20:contrast=1.10[top];"
    )
    lower = (
        f"[b]crop={placement.waveform_width}:{placement.waveform_height}:{placement.waveform_x}:{placement.lower_y},"
        f"scale={placement.width}:{lower_height}:flags=lanczos:in_range=full:out_range=limited,"
        "eq=gamma=1.28:contrast=1.08,colorbalance=rs=-0.07:gs=0.045:bs=0.04:"
        "rm=-0.12:gm=0.075:bm=0.095:rh=-0.13:gh=0.04:bh=0.04[bottom];"
    )
    return (
        overlap + "[cycle]split[a][b];" + upper + lower
        + "[top][bottom]vstack[decks];[decks][1:v]overlay=format=yuv420:shortest=1,setsar=1[video]"
    )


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


def render(placement, recording, audio, output, frame_only):
    stem = f"generik-dj-{placement.name}-{placement.width}x{placement.height}"
    overlay = output / f"overlay-{placement.name}.png"
    call("swift", Path(__file__).with_name("store-video-overlay.swift"),
         str(placement.width), str(placement.height), overlay)

    base = (
        "ffmpeg", "-nostdin", "-v", "error", "-y",
        "-ss", f"{VIDEO_START + (1 + (FADE_FRAMES + ROTATE_FRAMES) / FPS if frame_only else 0):.9f}",
        "-i", recording, "-loop", "1", "-framerate", str(FPS), "-i", overlay,
    )
    if frame_only:
        call(*base, "-filter_complex_threads", "2", "-filter_complex", video_filter(placement, True),
             "-map", "[video]", "-frames:v", "1", "-update", "1", output / f"{stem}.png")
    else:
        call(*base, "-i", audio, "-filter_complex_threads", "2", "-filter_complex", video_filter(placement, False),
             "-map", "[video]", "-map", "2:a", "-t", str(LENGTH), "-r", str(FPS),
             "-c:v", "libx264", "-preset", "fast", "-crf", "17", "-threads", "4",
             "-pix_fmt", "yuv420p", "-color_range", "tv", "-colorspace", "bt709",
             "-color_primaries", "bt709", "-color_trc", "bt709",
             "-c:a", "aac", "-b:a", "256k",
             "-metadata", "title=GenErik DJ", "-metadata", "artist=GenErik",
             "-metadata", "comment=Soundtrack: Demon Beat by GenErik", "-movflags", "+faststart", output / f"{stem}.mp4")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("recording", type=Path)
    parser.add_argument("track", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--frame-only", action="store_true")
    arguments = parser.parse_args()
    arguments.output.mkdir(parents=True, exist_ok=True)
    audio = arguments.output / "demon-beat-loop.wav"
    if not arguments.frame_only:
        soundtrack(arguments.track, audio)
    for placement in PLACEMENTS:
        render(placement, arguments.recording, audio, arguments.output, arguments.frame_only)


if __name__ == "__main__":
    main()
