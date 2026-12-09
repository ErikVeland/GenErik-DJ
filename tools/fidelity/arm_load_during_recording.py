"""Replay a TDJ1 deck change between two native recording callbacks."""

from itertools import product
from struct import unpack

from arm_hotcue_launch import arm, get, put
from arm_recording_backpressure import RecordingOutput
from arm_resolved_library_selection import replay
from compare_key_lock import ArchiveStretch


def capture(output, frames, destination=None):
    prefix = 64
    record, channels = output.prepare_recording(prefix)
    put(output.mixer_state + 0x6C18, output.recorder)
    levels = ((1 << 19, -(1 << 18), 0, 1 << 17), (-(1 << 18), 1 << 19, 1 << 16, 0))

    first = output.render_output(frames, levels=levels[0])
    assert get(output.recorder + 0x20, 2) == (prefix + frames, 0)
    if destination is not None:
        assert replay(destination, False, False, False, False) == "replace+voice-stop+stop"
        assert get(output.recorder + 0x20, 2) == (prefix + frames, 0)
    second = output.render_output(frames, levels=levels[1])

    length = 2 * frames
    assert get(output.recorder + 0x20, 2) == get(record + 0x1C, 2) == (prefix + length, 0)
    assert output.missing_blocks == 0
    recorded = tuple(unpack(f"<{length}i", arm.mem_read(channel + prefix * 4, length * 4)) for channel in channels)
    for channel in range(2):
        assert recorded[channel] == (levels[0][channel],) * frames + (levels[1][channel],) * frames
    for rendered, block in zip((first, second), levels):
        expected = (block[0] // 2, block[1] // 2, *block[2:])
        assert rendered == tuple((tag,) * frames for tag in expected)
    return first, second, recorded


def main():
    archive = ArchiveStretch(b"")
    try:
        # Reuse the replacement replay's prepared object allocation.
        archive.imports[0x5D01EC] = archive.runtime_noop
        output = RecordingOutput(archive)
        cases = list(product((64, 128, 512), range(2)))
        for frames, destination in cases:
            assert capture(output, frames, destination) == capture(output, frames)
        print(f"{len(cases)} archived deck replacement and recording sequences passed.")
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
