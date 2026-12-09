"""Replay a TDJ1 deck change between two native recording callbacks."""

from itertools import product
from struct import unpack

from arm_hotcue_launch import arm, get, put
from arm_key_lock_cache import CHUNK_FRAMES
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


def capture_across_chunks(output, frames, destination=None):
    prefix = CHUNK_FRAMES - frames
    record, channels = output.prepare_recording(prefix)
    chunks = [channels]
    for index in range(1, 4):
        channels = tuple(output.archive.allocate(CHUNK_FRAMES * 4) for _ in range(2))
        chunks.append(channels)
        address = record + index * 0x30
        put(address, 0, 7, *channels, index)
        put(address + 0x1C, 0, 0, 1)
    put(output.cache + 0x30B94, len(chunks))
    put(output.mixer_state + 0x6C18, output.recorder)

    expected_recording = [[], []]
    output_position = prefix
    replacements = 0
    while output_position < 3 * CHUNK_FRAMES + 1:
        for channel, samples in enumerate(expected_recording):
            tag = (1 if channel == 0 else -1) * (1 << 18 | output_position << 1)
            samples.extend([tag] * frames)
        levels = expected_recording[0][-1], expected_recording[1][-1], 0, 1 << 16
        actual = output.render_output(frames, levels=levels)
        assert actual == tuple((tag,) * frames for tag in (levels[0] // 2, levels[1] // 2, *levels[2:]))
        old_position = output_position
        output_position += frames
        assert get(output.recorder + 0x20, 2) == (output_position, 0)
        if destination is not None and old_position // CHUNK_FRAMES < output_position // CHUNK_FRAMES:
            assert replay(destination, False, False, False, False) == "replace+voice-stop+stop"
            assert get(output.recorder + 0x20, 2) == (output_position, 0)
            replacements += 1

    recorded = [[], []]
    for index, channels in enumerate(chunks):
        start = prefix if index == 0 else 0
        end = min(CHUNK_FRAMES, output_position - index * CHUNK_FRAMES)
        assert get(record + index * 0x30 + 0x1C, 2) == (end, 0)
        for samples, channel in zip(recorded, channels):
            count = end - start
            samples.extend(unpack(f"<{count}i", arm.mem_read(channel + start * 4, count * 4)))
    assert recorded == expected_recording and output.missing_blocks == 0
    assert replacements == (0 if destination is None else 3)
    return recorded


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
        for frames, destination in cases:
            assert capture_across_chunks(output, frames, destination) == capture_across_chunks(output, frames)
        print(f"{len(cases)} archived repeated deck replacement and capture rollover sequences passed.")
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
