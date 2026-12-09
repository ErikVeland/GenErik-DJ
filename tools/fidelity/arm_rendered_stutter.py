"""Render consecutive fractional Stutter voices with tagged source samples."""

from itertools import product
import json
from pathlib import Path
from struct import iter_unpack, pack, unpack
from subprocess import check_output
import sys
from unicorn.arm_const import UC_ARM_REG_LR

from arm_cold_waveform_slice_render import SliceMixer
from arm_hotcue_launch import arm, beat, get, pair, put, regs, voice
from arm_key_lock_cache import CHUNK_FRAMES, OVERLAP_FRAMES
from arm_scratch_release_cache import TAG, words
from compare_key_lock import ArchiveStretch, float_word, word_float


def capture(divisor, columns, step, speed):
    from arm_stutter_sequence import StutterSequence, create_restored_cue, initialize_modes, replay
    from arm_stored_loop_recall import call
    from arm_hotcue_launch import stack

    class Descriptors(StutterSequence):
        def intercept(self, cpu, address):
            if address == 0x51290 and not self.begun:
                handled = super().intercept(cpu, address)
                put(voice + 0x124, float_word(speed))
                cpu.mem_write(voice + 0x168, bytes((speed != 1,)))
                put(self.master, 320000, 0, 0, 0, float_word(120 * speed))
                return handled
            if address == 0x173830 and (self.dispatching or cpu.reg_read(regs[0]) == self.master):
                # Use the same clock for deadline conversion and the interval it clips.
                put(cpu.reg_read(regs[0]) + 0x10, float_word(120 * speed))
                return True
            if address == 0x173748 and self.dispatching and cpu.reg_read(UC_ARM_REG_LR) == 0x17B58F:
                clock = cpu.reg_read(regs[0])
                put(clock, 320000, 0, 0, 0, float_word(120 * speed))
            if address == 0x18F24A and self.dispatching:
                descriptor = cpu.reg_read(regs[1])
                self.captured.append(bytes(cpu.mem_read(descriptor, 0x84)).hex())
            return super().intercept(cpu, address)

        def check(self, mode, events):
            first, last = self.touch_index, self.second_column
            self.touch(0xC2, 42, last)
            put(voice + 0xFC, float_word(1))
            if speed == 1:
                self.check_dispatch(first, last)
                return
            launch = pair(*get(voice + 0x84, 2))
            period = pair(*get(voice + 0x5C, 2))
            assert period > 0 and launch > 0
            self.dispatching = True
            put(stack, 0)
            call(0x17B118, voice, self.timing, launch + 3 * period, 0)
            assert self.deadline is None

    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    probe = Descriptors(divisor, (1, columns), step, False, True, False)
    probe.captured = []
    replay(9, True, True, False, True, beat, 0, seek, length, 0xA6,
           restored_cue=record, clock_probe=probe, press=0xC2)
    return probe.captured


class StutterMixer(SliceMixer):
    stereo_pcm = True

    def cache_block(self, index, chunk, rate, tag):
        super().cache_block(index, chunk, rate, tag)
        cache = self.caches[index]
        left, right = get(cache + 0x25000 + (get(cache + 0x30B94)[0] - 1) * 0x30 + 8, 2)
        first = chunk * CHUNK_FRAMES
        length = CHUNK_FRAMES if rate == 1 else CHUNK_FRAMES + OVERLAP_FRAMES
        arm.mem_write(left, pack(f"<{length}i", *(16 * frame for frame in range(first, first + length))))
        arm.mem_write(right, pack("<i", 1 << 20) * length)

    def mix(self, descriptors, block, speed=1):
        arm.mem_write(self.heap_start, bytes(self.archive.cursor - self.heap_start))
        self.archive.cursor = self.heap_start
        self.install(speed, speed != 1)
        allocate = self.archive.allocate
        engine = get(voice + 0x1C8)[0]
        clock = get(voice + 0x1C4)[0]
        renderers = [self.renderer] + [allocate(0x500) for _ in descriptors[1:]]
        put(engine, clock)
        put(engine + 0x18, *renderers)
        put(engine + 0x418, self.media)
        put(engine + 0xC18, self.media)
        put(engine + 0x6C34, 17)
        put(self.media + 0x54, 0, 0, 300000, 0)

        edges = []
        command = allocate(0x84)
        for descriptor, renderer in zip(descriptors, renderers):
            self.archive.call(0x194030, renderer, 2)
            for offset in (0x134, 0x160):
                put(renderer + offset, 1 << 24)
            arm.mem_write(command, descriptor)
            self.archive.call(0x18F24A, engine, command)
            deadline, stop, source = (pair(*get(command + offset, 2)) for offset in (0x14, 0x1C, 0x24))
            start = pair(*get(renderer + 0x190, 2))
            cursor = pair(*get(renderer + 0xC, 2))
            assert word_float(get(command + 0x7C)[0]) == speed
            assert descriptor[0x45:0x47] == bytes((speed == 1, speed != 1))
            assert deadline - start == 255
            assert source - cursor == int(255 / speed)
            edges.append((start, deadline, stop, source, cursor))
        self.requests.clear()
        first = min(edge[4] for edge in edges)
        last = max(edge[4] + edge[2] - edge[0] + 512 for edge in edges)
        for chunk in range(first // CHUNK_FRAMES, last // CHUNK_FRAMES + 1):
            self.cache_block(int(speed != 1), chunk, speed, TAG)

        context = allocate(0x200)
        channels = [allocate(4096 * 4) for _ in range(6)]
        left, right, *work = channels
        put(context, *work)
        put(context + 0x10, 0x1000, 0, left, right)
        put(context + 0x20, block, 0)
        put(context + 0x30, left, right, engine + 0x1C20, engine + 0x3C20)
        put(context + 0x44, float_word(1), 1, float_word(1), float_word(1))
        output, origin = [], edges[0][0]
        for frame in range(origin, edges[-1][2], block):
            put(clock + 0x24, *words(frame))
            put(context + 0x28, *words(frame))
            for channel in channels:
                arm.mem_write(channel, bytes(block * 4))
            for renderer, (start, _, stop, _, _) in zip(renderers, edges):
                if frame < stop + block and frame + block > start:
                    self.archive.call(0x194C40, renderer, context)
            block_output = [unpack(f"<{block}i", arm.mem_read(pointer, block * 4)) for pointer in (left, right)]
            output.extend(zip(*block_output))
        return origin, edges, output


def maximum_level_change(window, steady):
    assert steady > 0
    return max(abs(right / steady - 1) for _, right, *_ in window)


def audit_changed_tempos(probe, command):
    for speed, divisor, columns, step in product((0.75, 1.25), (2, 3), (2, 5), (256, 512)):
        descriptors = list(map(bytes.fromhex, json.loads(check_output(
            [*command, *map(str, (divisor, columns, step, speed))]))))
        assert len(descriptors) == columns * 3
        frames_per_tick = 22050 / (4096 * speed)
        cadence = step / divisor
        period = int(columns * cadence)
        while cadence * frames_per_tick < 650:
            cadence *= 2
        while period * frames_per_tick < 650 * columns:
            period *= 2
        for block in (64, 128):
            origin, edges, pcm = probe.mix(descriptors, block, speed)
            boundaries = []
            for index, (start, deadline, stop, source, cursor) in enumerate(edges):
                cycle, column = divmod(index, columns)
                tick = cycle * period + int(column * cadence)
                assert abs(deadline - edges[0][1] - tick * frames_per_tick) <= 1, (speed, tick, edges)
                source_tick = 2 * 4096 + (column + 1) * step
                source_frame = source_tick * 22050 // 4096
                assert abs(source - source_frame / speed) <= 1, (speed, index, source)
                if not index:
                    continue
                left, right = pcm[deadline + 128 - origin]
                window = pcm[deadline - origin - 255:deadline - origin + 128]
                assert len(window) == 383
                expected_read = cursor + deadline + 128 - start
                assert right > 0 and abs(65536 * left / right - expected_read) < 2
                silent = sum(left == right == 0 for left, right in window)
                assert silent == 0, (speed, tick, stop, silent)
                boundaries.append(dict(tick=tick, output_frame=deadline - edges[0][1], source_cache_frame=source,
                                       duration=stop - deadline, silent_frames=silent,
                                       level_change=maximum_level_change(window, right)))
            print(json.dumps(dict(speed=speed, divisor=divisor, columns=columns, step=step, block=block,
                                  boundaries=boundaries)), flush=True)


def main():
    if sys.argv[2:3] == ["--capture"]:
        print(json.dumps(capture(*map(int, sys.argv[3:6]), float(sys.argv[6]))))
        return
    archive = ArchiveStretch(b"")
    try:
        probe = StutterMixer(archive)
        command = [sys.executable, str(Path(__file__).resolve()), sys.argv[1], "--capture"]
        if sys.argv[2:3] == ["--changed-tempos"]:
            audit_changed_tempos(probe, command)
            return
        for divisor, columns, step in product((2, 3), (2, 5), (256, 512)):
            descriptors = list(map(bytes.fromhex, json.loads(check_output(
                [*command, str(divisor), str(columns), str(step), "1"]))))
            assert len(descriptors) == columns * 3
            for block in (64, 128):
                origin, edges, pcm = probe.mix(descriptors, block)
                native = None
                if len(sys.argv) > 2:
                    frames = edges[-1][1] - edges[0][1] + 129
                    native = tuple(iter_unpack("<4f", check_output(
                        [sys.argv[2], *map(str, (divisor, columns, step, block, frames))])))
                    assert len(native) == frames
                    assert all(left == 0 and abs(right - 0.125 * 0.85) < 1e-7 for _, _, left, right in native)
                boundaries = []
                for index, (_, deadline, stop, source, _) in enumerate(edges):
                    middle = deadline + 128
                    left, right = pcm[middle - origin]
                    assert right > 0 and abs(65536 * left / right - source - 128) < 0.5, (
                        divisor, columns, step, block, index, source, left, right, edges)
                    if index:
                        window = pcm[deadline - origin - 255:deadline - origin + 128]
                        assert len(window) == 383
                        offset = deadline - edges[0][1]
                        row = dict(output_frame=offset, source=source,
                                   archive_silent_frames=sum(l == r == 0 for l, r in window),
                                   archive_level_change=maximum_level_change(window, right))
                        if native is not None:
                            sample = native[offset + 128]
                            window = native[max(0, offset - 255):offset + 128]
                            row.update(native_source_error=65536 * sample[0] / sample[1] - source - 128,
                                       native_silent_frames=sum(l == r == 0 for l, r, _, _ in window),
                                       native_level_change=maximum_level_change(window, sample[1]))
                            assert abs(row["native_source_error"]) <= 1, row
                            assert row["native_silent_frames"] == row["archive_silent_frames"] == 0, row
                        boundaries.append(row)
                print(json.dumps(dict(divisor=divisor, columns=columns, step=step, block=block,
                                      boundaries=boundaries)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
