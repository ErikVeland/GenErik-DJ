"""Render consecutive fractional Stutter voices with tagged source samples."""

from itertools import product
import json
from pathlib import Path
from struct import iter_unpack, pack, unpack
from subprocess import check_output, run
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

    def mix(self, descriptors, block, peer=()):
        arm.mem_write(self.heap_start, bytes(self.archive.cursor - self.heap_start))
        self.archive.cursor = self.heap_start
        self.install(1, False)
        allocate = self.archive.allocate
        engine = get(voice + 0x1C8)[0]
        clock = get(voice + 0x1C4)[0]
        voices = [(0, descriptor) for descriptor in descriptors]
        voices.extend((1, descriptor) for descriptor in peer)
        renderers = [self.renderer] + [allocate(0x500) for _ in voices[1:]]
        put(engine, clock)
        put(engine + 0x18, *renderers)
        put(engine + 0x418, self.media, self.media)
        put(engine + 0xC18, self.media, self.media)
        put(engine + 0x6C34, 17)
        put(self.media + 0x54, 0, 0, 300000, 0)

        edges = []
        cache_chunks = set()
        command = allocate(0x84)
        for (group, descriptor), renderer in zip(voices, renderers):
            self.archive.call(0x194030, renderer, 2)
            for offset in (0x134, 0x160):
                put(renderer + offset, 1 << 24)
            arm.mem_write(command, descriptor)
            if peer:
                put(command, group)
            self.archive.call(0x18F24A, engine, command)
            deadline, stop, source = (pair(*get(command + offset, 2)) for offset in (0x14, 0x1C, 0x24))
            start = pair(*get(renderer + 0x190, 2))
            cursor = pair(*get(renderer + 0xC, 2))
            speed = unpack("<f", descriptor[0x7C:0x80])[0]
            assert word_float(get(command + 0x7C)[0]) == speed
            direct, stretched = descriptor[0x45:0x47]
            assert direct + stretched == 1
            cache_rate = speed if stretched else 1
            assert deadline - start == 255
            assert source - cursor == int(255 / speed), (speed, direct, source, cursor)
            edges.append((start, deadline, stop, source, cursor))
            first = cursor // CHUNK_FRAMES
            travel = int((stop - start) * (speed if direct else 1))
            last = (cursor + travel + 512) // CHUNK_FRAMES
            cache_chunks.update((cache_rate, chunk) for chunk in range(first, last + 1))
        self.requests.clear()
        for rate, chunk in sorted(cache_chunks):
            self.cache_block(int(rate != 1), chunk, rate, TAG)

        context = allocate(0x200)
        channels = [allocate(4096 * 4) for _ in range(6)]
        left, right, *work = channels
        put(context, *work)
        put(context + 0x10, 0x1000, 0, left, right)
        put(context + 0x20, block, 0)
        put(context + 0x30, left, right, engine + 0x1C20, engine + 0x3C20)
        put(context + 0x44, float_word(1), 1, float_word(1), float_word(1))
        output, origin = [], min(edge[0] for edge in edges)
        for frame in range(origin, max(edge[2] for edge in edges), block):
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
            origin, edges, pcm = probe.mix(descriptors, block)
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


def audit_two_decks(probe, command, native_probe):
    for speed, divisor, step in product((0.75, 1.25), (2, 3), (256, 512)):
        banks = [list(map(bytes.fromhex, json.loads(check_output(
            [*command, *map(str, (divisor, columns, step, speed))])))) for columns in (2, 5)]
        for block in (64, 128):
            origin, edges, combined = probe.mix(banks[0], block, banks[1])
            solo = [probe.mix(bank, block) for bank in banks]
            assert all(start == origin for start, _, _ in solo)
            assert edges == solo[0][1] + solo[1][1]
            for index, (left, right) in enumerate(combined):
                separate = [pcm[index] for _, _, pcm in solo if index < len(pcm)]
                assert (left, right) == tuple(map(sum, zip(*separate))), (index, separate, left, right)

            first_cut = edges[0][1]
            frames = min(deck_edges[-1][2] for _, deck_edges, _ in solo) - first_cut - 128
            arguments = [native_probe, *map(str, (divisor, 2, step, block, frames, speed))]
            actual = run([*arguments, "5", "1"], check=True, capture_output=True)
            native = tuple(iter_unpack("<4f", actual.stdout))
            control = tuple(iter_unpack("<4f", check_output([*arguments, "0", "1"])))
            reversed_lead = run([*arguments, "5", "-1"], check=True, capture_output=True)
            isolated = tuple(iter_unpack("<4f", reversed_lead.stdout))
            assert len(native) == len(control) == len(isolated) == frames
            assert all(sample[:2] == reference[:2] for sample, reference in zip(native, control))
            assert all(sample[2:] == reference[2:] and sample[1] * reference[1] < 0
                       for sample, reference in zip(native, isolated))
            assert all(right > 0 and cue_right > 0 for _, right, _, cue_right in native)

            position_errors = []
            for line in actual.stderr.splitlines():
                offset, *positions = map(float, line.split())
                frame = first_cut + offset
                for position, (_, deck_edges, _) in zip(positions, solo):
                    for _, deadline, stop, source, _ in reversed(deck_edges):
                        if deadline + 3 <= frame <= stop - 3:
                            position_errors.append(abs(position - (source + frame - deadline) * speed))
                            break
            assert position_errors and max(position_errors) <= 1 + speed, position_errors

            transitions = []
            for deck, (_, deck_edges, pcm) in enumerate(solo):
                for _, deadline, _, _, _ in deck_edges[1:]:
                    offset = deadline - first_cut
                    if offset + 128 >= frames:
                        break
                    window = pcm[deadline - origin - 255:deadline - origin + 128]
                    archive_level = maximum_level_change(window, pcm[deadline - origin + 128][1])
                    bus = [sample[deck * 2:deck * 2 + 2] for sample in native[offset - 255:offset + 128]]
                    native_level = maximum_level_change(bus, native[offset + 128][deck * 2 + 1])
                    assert all(right > 0 for _, right in window)
                    transitions.append(dict(deck=deck, offset=offset, archive_level=archive_level,
                                            native_level=native_level))
            print(json.dumps(dict(speed=speed, divisor=divisor, step=step, block=block, frames=frames,
                                  archive_mix_frames=len(combined), master_exact=True, cue_exact=True,
                                  paired_positions=len(position_errors), max_source_error=max(position_errors),
                                  transitions=transitions)), flush=True)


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
        if sys.argv[2:3] == ["--two-decks"]:
            audit_two_decks(probe, command, sys.argv[3])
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
