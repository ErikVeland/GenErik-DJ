"""Compare the archive and compiled Beatmasher with tagged stereo audio.

Arguments: archived executable, effect response probe, evidence directory.
"""

from pathlib import Path
from struct import iter_unpack, pack
from subprocess import run
from sys import argv

from arm_beatmasher_response import NativeBeatmasher


scale = 1 << 22


def compare(native, probe, evidence, name, press, lift, length, *, x=1, y=1, anchor=0, block=256, move=None,
            lead_correction=None):
    native.start(x, y, 88200, anchor)
    native_enabled = False
    frames = 0
    input_data, archive = bytearray(), bytearray()
    stops = [press, lift, length]
    if move is not None:
        stops.append(move[0])
    while frames < length:
        if frames in (press, lift):
            native_enabled = frames == press
            native.enable(native_enabled)
        if move is not None and frames == move[0]:
            x = move[1]
            native.pad(x, y)
        count = min(block, min(stop - frames for stop in stops if stop > frames))
        left = [32 * (index + 1) for index in range(frames, frames + count)]
        right = [-1048576 + 127 * (index % 211) for index in range(frames, frames + count)]
        tagged = [value for pair in zip(left, right) for value in pair]
        input_data += pack("<IIdddq", count, native_enabled, 120, x, y, frames - anchor)
        input_data += pack(f"<{2 * count}i", *tagged)
        l, r = native.render(frames, left, right)
        target = [value for pair in zip(l, r) for value in pair]
        archive += pack(f"<{2 * count}i", *target)
        frames += count

    candidate = run([probe, "44100", "beatmasher"], input=input_data, capture_output=True, check=True).stdout
    assert len(candidate) == len(archive)
    for suffix, signal in (("input", input_data), ("reference", archive), ("candidate", candidate)):
        (evidence / f"{name}.{suffix}").write_bytes(signal)

    differences = [abs(reference / scale - output) for (reference,), (output,)
                   in zip(iter_unpack("<i", archive), iter_unpack("<f", candidate))]
    if block < 256:
        # The archive abandons its release after the first callback. GenErik completes the fade.
        measured = differences[:2 * (lift + block)] + differences[2 * (lift + 256):]
        tail = list(iter_unpack("<ff", candidate[8 * lift:8 * (lift + 257)]))
        assert max(abs(a[0] - b[0]) for a, b in zip(tail, tail[1:])) < 0.001
        skipped = max(differences[2 * (lift + block):2 * (lift + 256)])
        print(f"{name}: full-range peak {max(differences):.8f}, dry fade difference {skipped:.8f}")
        fault = max(measured)
    elif lead_correction:
        begin, end = lead_correction
        fault = max(differences[:2 * begin] + differences[2 * end:])
        reference = list(iter_unpack("<ii", archive[8 * begin:8 * end]))
        adjusted = list(iter_unpack("<ff", candidate[8 * begin:8 * end]))
        quiet = next(index for index, (l, r) in enumerate(reference) if l == 0 and r == 0)
        assert abs(adjusted[quiet][0]) > 0.01
        print(f"{name}: kept live audio at frame {begin + quiet} during the archive's silent pre-roll")
    else:
        fault = max(differences)
    location = differences.index(fault) // 2
    print(f"{name}: {frames} frames, peak comparison error {fault:.8f} at frame {location}")
    return fault, frames


if __name__ == "__main__":
    probe = str(Path(argv[2]).resolve())
    evidence = Path(argv[3])
    evidence.mkdir(parents=True, exist_ok=True)
    fx = NativeBeatmasher()
    cases = [("early-30", 1024, 4352, 6656, {"y": 0.3}),
             ("early-50", 1024, 4352, 6656, {"y": 0.5}),
             ("early-100", 1024, 4352, 6656, {}),
             ("late", 7000, 19288, 22400, {}),
             ("early-next-cell", 13000, 20024, 23400, {}),
             ("offset-anchor", 1024, 5632, 8000, {"anchor": 100}),
             ("four-beats", 1024, 100096, 103000, {"x": 0}),
             ("two-beats", 1024, 99136, 101600, {"x": 0.2}),
             ("one-beat", 1024, 48960, 51456, {"x": 0.4}),
             ("half-beat", 3500, 34500, 36900, {"x": 0.6}),
             ("slower-while-held", 1024, 12288, 14500, {"move": (4352, 0.7)}),
             ("short-release", 1024, 4352, 6656, {"block": 64}),
             ("long-pre-roll", 7000, 19288, 22400, {"block": 512, "lead_correction": (10584, 11025)})]
    results = [compare(fx, probe, evidence, name, press, lift, length, **options)
               for name, press, lift, length, options in cases]
    print(f"{len(results)} paired cases and {sum(frames for _, frames in results)} frames.")
    assert max(fault for fault, _ in results) < 0.00001
