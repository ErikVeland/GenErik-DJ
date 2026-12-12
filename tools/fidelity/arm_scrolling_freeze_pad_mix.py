"""Mix the archived voices through a waveform drag and lift over a saved-loop pad."""

from hashlib import sha256
from itertools import product
from json import dumps, loads
from pathlib import Path
from struct import pack, unpack
import subprocess
import sys

from unicorn import UC_HOOK_CODE

from arm_grid_tap_write import CLOCK_RATE, ret
from arm_hotcue_launch import arm, beat, deck, get, message, pair, put, regs, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_scratch_release_cache import CLOCK, TAG
from arm_scratch_release_mix import ScratchMix
from arm_stored_loop_recall import clock, controller, replay, write_pair
from compare_key_lock import ArchiveStretch, RATE, float_word

OUTPUT_FRAME = 320_000
LIFT_FRAME = 321_024
PREROLL = 255
SAVED_FRAME = 132_300
SCRATCH_CLOCK_SCALE = 0x3FCE3175


def capture():
    from arm_native_stored_loop import create_restored_cue
    from arm_scrolling_freeze_pad import initialize_plot_runtime, make_pad_packet, read_plot_packets
    from arm_scrolling_freeze_pad_clock import SOURCE_TIME, PreviewClock
    from arm_superslicer_row_ownership import initialize_modes

    class MovedLift(PreviewClock):
        def __init__(self, report, movement, packets):
            super().__init__(False, False, False, 6 * beat, movement, (SAVED_FRAME, OUTPUT_FRAME), packets)
            self.source_report = report
            self.commands = {}

        def intercept(self, cpu, address):
            if address == 0x17F468:
                write_pair(cpu.reg_read(regs[2]), self.source_report)
                ret(cpu)
                return True
            if address == 0x17FEE0:
                self.commands[get(message)[0]] = get(cpu.reg_read(regs[1]) + 4, 8)
            return super().intercept(cpu, address)

        def check(self, mode, _events):
            assert mode == 7
            self.touch_event(0xA4)
            assert get(controller + 8)[0] == 2
            assert self.preview_requests[-1] == (clock, 6 * beat)
            self.touch_event(0x8E)
            self.touch_event(0x8B)
            anchor = pair(*get(controller + 0x20, 2))
            assert anchor == self.source_report
            for code in (0x8F, 0x92, 0x93):
                self.touch_event(code)
            assert pair(*get(controller + 0x20, 2)) == anchor
            assert set(self.commands) == {0x8B, 0x8F, 0x93}
            drag_start, move, lift = (self.commands[code] for code in (0x8B, 0x8F, 0x93))
            offset = -self.movement * 10_000
            assert pair(*drag_start[:2]) == drag_start[-1] == anchor
            assert pair(*move[:2]) == pair(*lift[:2]) == anchor + offset
            assert lift[-1] == offset & 0xFFFFFFFF
            assert len(self.projected_ticks) == 1
            descriptor = self.render_requests[-1]
            return dict(report=anchor, movement=self.movement, drag_start=drag_start, move=move, command=lift,
                        deadline=pair(*descriptor[5:7]), projected_source=pair(*descriptor[9:11]))

    initialize_plot_runtime()
    initialize_modes()
    cue, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    cases = []
    for report, movement in product((43_000_000, 50_000_000), (-200, 200)):
        packets = read_plot_packets(2, SOURCE_TIME, 41, movement)
        packets.update({code: make_pad_packet(code) for code in (0xA4, 0xA6)})
        arm.ctl_flush_tb()
        probe = MovedLift(report, movement, packets)
        cases.append(replay(6, False, False, False, False, probe.quantum, 0, seek, length, 0xA6,
                            restored_cue=cue, clock_probe=probe, press=0x8A))
    return cases


class MovedLiftMixer(ScratchMix):
    stereo_pcm = True

    def __init__(self, archive):
        super().__init__(archive)
        self.heap_start = archive.cursor
        self.archive.imports[0x5D027C] = lambda *_: 0
        arm.hook_add(UC_HOOK_CODE, lambda cpu, *_: ret(cpu), begin=0x42EE18, end=0x42EE18)

    def seed(self, frame, left, right, following_frames=4096):
        first = (frame - PREROLL) // CHUNK_FRAMES
        last = (frame + following_frames) // CHUNK_FRAMES
        for chunk in range(first, last + 1):
            cache = self.caches[0]
            slot = get(cache + 0x30B94)[0]
            self.cache_block(0, chunk, 1, left)
            channel = get(cache + 0x25000 + slot * 0x30 + 0xC)[0]
            arm.mem_write(channel, pack("<i", right) * CHUNK_FRAMES)

    def prepare_preview(self, block, following_frames=4096):
        arm.mem_write(self.heap_start, bytes(self.archive.cursor - self.heap_start))
        self.archive.cursor = self.heap_start
        self.install(1, 0)
        allocate = self.archive.allocate
        engine = get(voice + 0x1C8)[0]
        renderers = (self.renderer, allocate(0x500), allocate(0x500))
        empty = allocate(0x500)
        put(engine + 0x18, *renderers, *([empty] * 253))
        put(engine, CLOCK)
        put(engine + 0x6C34, 17)
        put(CLOCK, OUTPUT_FRAME, 0, clock, 0, float_word(120))
        arm.mem_write(voice + 0x100, b"\0")
        for renderer in renderers:
            self.archive.call(0x194030, renderer, 2)
            put(renderer + 0x134, 1 << 24)
            put(renderer + 0x160, 1 << 24)

        self.seed(SAVED_FRAME, TAG, TAG // 4, following_frames)
        context = allocate(0x200)
        left, right, *work = (allocate(4096 * 4) for _ in range(6))
        put(context, *work)
        put(context + 0x10, 0x1000, 0, left, right)
        put(context + 0x20, block, 0)
        put(context + 0x30, left, right, engine + 0x1C20, engine + 0x3C20)
        put(context + 0x44, float_word(1), 1, SCRATCH_CLOCK_SCALE, SCRATCH_CLOCK_SCALE)

        def render(frame):
            put(context + 0x28, frame, 0)
            put(CLOCK + 0x24, frame, 0)
            for buffer in (left, right, *work):
                arm.mem_write(buffer, bytes(block * 4))
            stereo = []
            for renderer in renderers:
                self.archive.call(0x194C40, renderer, context)
                channels = (unpack(f"<{block}i", arm.mem_read(channel, block * 4)) for channel in (left, right))
                stereo.append(tuple(zip(*channels)))
            return stereo

        self.archive.call(0x1791E0, voice, CLOCK, clock, 0, stack_args=(6 * beat, 0, 0))
        assert pair(*get(renderers[0] + 0x190, 2)) == OUTPUT_FRAME - PREROLL
        assert pair(*get(renderers[0] + 0xC, 2)) == SAVED_FRAME - PREROLL
        return engine, renderers, render

    def isolated_lift(self, case, block, seek_ready):
        engine, renderers, render = self.prepare_preview(block)
        seek = pair(*case["command"][:2]) * RATE // CLOCK_RATE
        if seek_ready:
            self.seed(seek, TAG // 2, TAG)
        for frame in range(LIFT_FRAME - 1536, LIFT_FRAME, block):
            before = render(frame)[-1]
        assert all(l > 0.99 * TAG and 0.24 * TAG < r < 0.26 * TAG for l, r in before)
        reported_source = pair(*get(engine + 0x1C20, 2))
        assert abs(reported_source - (SAVED_FRAME + LIFT_FRAME - OUTPUT_FRAME)) <= 1, reported_source
        assert pair(*get(engine + 0x3C20, 2)) == LIFT_FRAME
        put(CLOCK + 0x24, LIFT_FRAME, 0)
        arm.mem_write(deck + 0xC1, b"\0\1")
        command = self.archive.allocate(0x30)
        put(command, CLOCK, *case["command"])
        self.requests.clear()
        self.archive.call(0x17FEE0, deck, command)
        start = case["deadline"] - PREROLL
        source = case["projected_source"] - PREROLL
        assert pair(*get(renderers[1] + 0x198, 2)) == start
        assert pair(*get(renderers[2] + 0x190, 2)) == start
        assert pair(*get(renderers[2] + 0xC, 2)) == source, (block, source, get(renderers[2] + 0xC, 2))
        assert self.requests == [(7, seek - PREROLL, float_word(1), 3), (7, seek, float_word(1), 5),
                                 (7, source, float_word(1), 3)]

        audible = [[], [], []]
        silent = []
        seek_samples = []
        for frame in range(LIFT_FRAME, LIFT_FRAME + 1536, block):
            old, through_seek, mixed = render(frame)
            for index, (pad, seek_mix, output) in enumerate(zip(old, through_seek, mixed)):
                contributions = pad, tuple(b - a for a, b in zip(pad, seek_mix)), tuple(
                    b - a for a, b in zip(seek_mix, output))
                for active, contribution in zip(audible, contributions):
                    if all(value > 0 for value in contribution):
                        active.append(frame + index)
                if output == (0, 0):
                    silent.append(frame + index)
                if LIFT_FRAME + PREROLL <= frame + index < start:
                    seek_samples.append(output)
        assert audible[0][0] == LIFT_FRAME
        assert audible[2][0] == start + 1
        assert audible[0][-1] < start
        if seek_ready:
            assert not silent
            assert audible[1][0] in (LIFT_FRAME + 1, LIFT_FRAME + 2)
            assert start < audible[1][-1] <= case["deadline"] + 11
            assert seek_samples and max(r for _, r in seek_samples) > max(l for l, _ in seek_samples) * 1.9
        else:
            assert not audible[1]
            assert silent == list(range(audible[0][-1] + 1, audible[2][0]))
        assert all(l > 0.99 * TAG and 0.24 * TAG < r < 0.26 * TAG for l, r in mixed)
        return dict(block=block, report=case["report"], movement=case["movement"], seek=seek,
                    continuation=case["projected_source"], deadline=case["deadline"],
                    preroll=start, seek_ready=seek_ready, silent_frames=len(silent),
                    audible_ranges=[(frames[0], frames[-1]) if frames else None for frames in audible])

    def drag_then_lift(self, case, block, duration, seek_ready):
        _, renderers, render = self.prepare_preview(block, following_frames=duration + 2048)
        first_move = OUTPUT_FRAME + 512
        drag = first_move + duration // 2
        lift = first_move + duration
        put(voice + 0x50, 300_000 * CLOCK_RATE // RATE, 0)
        for frame in range(LIFT_FRAME - 1536, first_move, block):
            render(frame)
        arm.mem_write(deck + 0xC1, b"\0\1")
        report = self.archive.allocate(0x80)
        put(CLOCK + 0x24, first_move, 0)
        self.archive.call(0x17F468, deck, CLOCK, report)
        anchor = pair(*get(report, 2))
        anchor_frame = anchor * RATE // CLOCK_RATE
        assert anchor_frame == 132_811

        # Rebase the captured position and clock fields to the live mixer.
        offset = pair(*case["command"][:2]) - case["report"]
        seek_time = anchor + offset
        seek = seek_time * RATE // CLOCK_RATE
        if seek_ready:
            self.seed(seek, TAG // 2, TAG)
        packet = self.archive.allocate(0x30)

        def send(frame, position, words):
            put(CLOCK + 0x24, frame, 0)
            tick = clock + (frame - OUTPUT_FRAME) * beat * 2 // RATE
            put(packet, CLOCK, position, position >> 32, words[0], tick, *words[2:])
            self.requests.clear()
            self.archive.call(0x17FEE0, deck, packet)

        def cursor(renderer):
            return pair(*get(renderer + 0xC, 2))

        def mix(start, stop):
            return [sample for frame in range(start, stop, block) for sample in render(frame)[-1]]

        unity = float_word(1)
        send(first_move, anchor, (*case["drag_start"][2:-1], anchor))
        assert self.requests == [(7, anchor_frame - PREROLL, unity, 3), (7, anchor_frame, unity, 5)]
        assert cursor(renderers[1]) == anchor_frame - PREROLL
        samples = mix(first_move, drag)
        send(drag, seek_time, case["move"][2:])
        assert self.requests == [(7, seek, unity, 5)]
        samples.extend(mix(drag, lift))
        outgoing_cursor = cursor(renderers[1])
        assert outgoing_cursor == anchor_frame - PREROLL + duration
        assert cursor(renderers[2]) == 0
        send(lift, seek_time, case["command"][2:])
        replacement = cursor(renderers[2])
        start = pair(*get(renderers[2] + 0x190, 2))
        assert self.requests == [(7, seek, unity, 5), (7, replacement, unity, 3)]
        ahead = 512 * beat * 2 // RATE
        tick = (lift - OUTPUT_FRAME) * beat * 2 // RATE
        deadline = OUTPUT_FRAME + (tick + ahead) * RATE // (2 * beat)
        assert pair(*get(renderers[1] + 0x198, 2)) == start == deadline - PREROLL
        projected = outgoing_cursor + deadline - lift
        assert abs(replacement + PREROLL - projected) <= 4
        samples.extend(mix(lift, lift + 1024))
        minimum_left = min(l for l, _ in samples)
        maximum_left = max(l for l, _ in samples)
        stereo_error = max(abs(r - l / 4) for l, r in samples)
        assert minimum_left > 0 and stereo_error <= 8, (minimum_left, maximum_left, stereo_error)
        pcm = pack(f"<{2 * len(samples)}i", *(value for stereo in samples for value in stereo))
        return dict(block=block, duration=duration, movement=case["movement"], seek_ready=seek_ready, anchor=anchor,
                    anchor_frame=anchor_frame, seek=seek, outgoing_at_lift=outgoing_cursor,
                    replacement_source=replacement, replacement_output=start,
                    continuation=replacement + PREROLL, deadline=start + PREROLL,
                    minimum_left=minimum_left, maximum_left=maximum_left, stereo_error=stereo_error,
                    pcm_digest=sha256(pcm).hexdigest())


if __name__ == "__main__":
    if "--capture" in sys.argv:
        print(dumps(capture()))
    else:
        command = [sys.executable, str(Path(__file__)), sys.argv[1], "--capture"]
        records = loads(subprocess.check_output(command, text=True))
        arm.ctl_flush_tb()
        archive = ArchiveStretch(b"")
        try:
            mixer = MovedLiftMixer(archive)
            cases = tuple(product(records, (64, 128, 256), (True, False)))
            for case in cases:
                print(dumps(mixer.isolated_lift(*case)))
            print(f"{len(cases)} isolated archived Freeze lift cases passed")
            # The full path replaces the supplied controller report with a live one.
            templates = [record for record in records if record["report"] == records[0]["report"]]
            full_cases = tuple(product(templates, (64, 128, 256), (512, 3584)))
            for case, block, duration in full_cases:
                warm = mixer.drag_then_lift(case, block, duration, True)
                cold = mixer.drag_then_lift(case, block, duration, False)
                assert warm["pcm_digest"] == cold["pcm_digest"]
                print(dumps(warm))
                print(dumps(cold))
            print(f"{len(full_cases) * 2} archived Freeze drag and lift cases passed")
        finally:
            archive.accelerate.close()
