"""Replay repeated Freeze drag moves and lift on a bounded TDJ1 source."""

from hashlib import sha256
from itertools import product
from json import dumps, loads
from math import ceil
from struct import pack
from subprocess import check_output
import sys

from arm_grid_tap_write import CLOCK_RATE, ret
from arm_hotcue_launch import arm, beat, deck, get, message, pair, put, regs, voice
from arm_key_lock_cache import CHUNK_FRAMES, OVERLAP_FRAMES
from arm_scrolling_freeze_pad_mix import CLOCK, MovedLiftMixer, OUTPUT_FRAME, PREROLL
from arm_scratch_release_cache import TAG
from arm_stored_loop_recall import replay, write_pair
from compare_key_lock import ArchiveStretch, RATE, float_word, word_float


class BoundedDragMixer(MovedLiftMixer):
    def install(self, speed, key_lock):
        super().install(speed, key_lock)
        for source in (self.media, self.sound):
            put(source + 0x5C, self.file_frames, 0)
        put(voice + 0x34, self.file_frames, 0)

    def poll(self, report):
        engine = get(voice + 0x1C8)[0]
        source = pair(*get(engine + 0x1C20, 2))
        self.archive.call(0x17F3FC, deck, CLOCK, report, report + 8)
        file_end = bool(arm.mem_read(voice + 0x174, 1)[0])
        return source, file_end

    def seed(self, frame, left, right, following_frames=4096, *, stretched=False):
        index = int(stretched)
        speed = self.playback_rate if stretched else 1
        record_frames = CHUNK_FRAMES + (OVERLAP_FRAMES if stretched else 0)
        first = max(0, (frame - PREROLL) // CHUNK_FRAMES)
        limit = ceil(self.file_frames / speed)
        last = min((limit - 1) // CHUNK_FRAMES, (frame + following_frames) // CHUNK_FRAMES)
        for chunk in range(first, last + 1):
            cache = self.caches[index]
            slot = get(cache + 0x30B94)[0]
            self.cache_block(index, chunk, speed, 0)
            left_address, right_address = get(cache + 0x25000 + slot * 0x30 + 8, 2)
            available = min(record_frames, limit - chunk * CHUNK_FRAMES)
            for address, tag in ((left_address, left), (right_address, right)):
                arm.mem_write(address, pack("<i", tag) * available + bytes((record_frames - available) * 4))

    def measure(self, commands, cue_tick, block, *, poll=False, tail_frames=1024):
        _, renderers, render = self.prepare_preview(block, source_beat=cue_tick)
        first = OUTPUT_FRAME + 128
        command_frames = [first, *[first + i * 128 for i in range(len(commands) - 1)]]
        lift = command_frames[-1]
        for frame in range(OUTPUT_FRAME - 256, first, block):
            render(frame)
        arm.mem_write(deck + 0xC1, b"\0\1")
        report, packet = self.archive.allocate(0x80), self.archive.allocate(0x30)
        duration = round(self.file_frames * CLOCK_RATE / RATE)
        self.archive.call(0x176C00, report, voice, duration, duration >> 32)
        write_pair(voice + 0x50, pair(*get(report, 2)))
        put(CLOCK + 0x24, first, 0)
        self.archive.call(0x17F468, deck, CLOCK, report)
        anchor = pair(*get(report, 2))
        template_anchor = pair(*commands[0][1][:2])
        requests = []
        scratch = []
        scratch_contributes = []

        def cursor(renderer):
            return pair(*get(renderer + 0xC, 2))

        for position, (code, fields) in enumerate(commands):
            frame = command_frames[position]
            if code == 0x93:
                at_lift = cursor(renderers[1])
            source = anchor + pair(*fields[:2]) - template_anchor
            put(CLOCK + 0x24, frame, 0)
            tick = self.base_tick + (frame - OUTPUT_FRAME) * beat * 2 // RATE
            tail = (*fields[2:-1], anchor) if code == 0x8B else fields[2:]
            put(packet, CLOCK, source, source >> 32, tail[0], tick, *tail[2:])
            self.requests.clear()
            self.archive.call(0x17FEE0, deck, packet)
            requests.append((code, *self.requests))
            if code == 0x8B:
                first_read = cursor(renderers[1])
            if code != 0x93:
                for begin in range(frame, command_frames[position + 1], block):
                    pad, through_scratch, full = render(begin)
                    scratch_contributes.extend(previous != current for previous, current in zip(pad, through_scratch))
                    scratch.extend(full)
        replacement = cursor(renderers[2])
        start = pair(*get(renderers[2] + 0x190, 2))
        if self.key_lock:
            self.seed(replacement, TAG * 2, TAG // 2, stretched=True)
        pcm = scratch.copy()
        scratch_output, replacement_output, reports = [], [], []
        for begin in range(lift, lift + tail_frames, block):
            pad, through_scratch, full = render(begin)
            pcm.extend(full)
            scratch_output.extend(previous != current for previous, current in zip(pad, through_scratch))
            replacement_output.extend(previous != current for previous, current in zip(through_scratch, full))
            if poll:
                reports.append((begin - lift, *self.poll(report)))

        def audible_bounds(lane):
            audible = [index for index, present in enumerate(lane) if present]
            return [audible[0], audible[-1], len(audible)] if audible else None

        first_scratch_sample = next((index for index, present in enumerate(scratch_contributes) if present), None)
        return dict(file_frames=self.file_frames, anchor=round(anchor * RATE / CLOCK_RATE), first_read=first_read,
                    first_scratch_sample=first_scratch_sample, at_lift=at_lift,
                    replacement=replacement, start=start, requests=requests,
                    scratch_output=audible_bounds(scratch_output), replacement_output=audible_bounds(replacement_output),
                    reports=reports,
                    silent_frames=sum(not any(sample) for sample in pcm),
                    last_audible=next((i for i in range(len(pcm) - 1, -1, -1) if any(pcm[i])), None),
                    digest=sha256(b"".join(pack("<ii", *sample) for sample in pcm)).hexdigest())


def capture():
    from arm_freeze_pad_ui_release import read_pad_packets
    from arm_native_stored_loop import create_restored_cue
    from arm_scrolling_freeze_pad import initialize_plot_runtime, read_plot_sequence
    from arm_scrolling_freeze_pad_clock import SOURCE_TIME, PreviewClock
    from arm_superslicer_row_ownership import initialize_modes

    class RepeatedDrag(PreviewClock):
        def __init__(self, sequence, pads):
            super().__init__(False, False, False, 6 * beat, 0, (132_300, OUTPUT_FRAME),
                             {**dict(sequence), **pads})
            self.sequence = sequence
            self.report_time = 30_000_000
            self.commands = []

        def intercept(self, cpu, address):
            if address == 0x17F468:
                write_pair(cpu.reg_read(regs[2]), self.report_time)
                ret(cpu)
                return True
            if address == 0x17FEE0:
                command = cpu.reg_read(regs[1])
                self.commands.append((get(message)[0], get(command + 4, 8)))
            return super().intercept(cpu, address)

        def check(self, mode, _events):
            assert mode == 7
            self.touch_event(0xA4)
            for code, packet in self.sequence[1:]:
                self.packets[code] = packet
                self.touch_event(code)
            return self.commands


    def capture_moves(movements, pads, cue):
        sequence = read_plot_sequence(2, SOURCE_TIME, 41, movements)
        arm.ctl_flush_tb()
        probe = RepeatedDrag(sequence, pads)
        record, seek, duration = cue
        commands = replay(6, False, False, False, False, probe.quantum, 0, seek, duration, 0xA6,
                          restored_cue=record, clock_probe=probe, press=0x8A)
        assert [code for code, _ in commands] == [0x8B, *([0x8F] * len(movements)), 0x93]
        assert [pair(*fields[:2]) - probe.report_time for _, fields in commands] == [
            0, *[-move * 10_000 for move in movements], -movements[-1] * 10_000]
        return commands

    initialize_plot_runtime()
    initialize_modes()
    pads = read_pad_packets(0)
    cue = create_restored_cue(0, 6 * beat, 7 * beat)
    return [capture_moves(moves, pads, cue) for moves in ((50, -200, 200, -100), (-50, 200, -200, 100))]


def compare(*, ends=False):
    commands = loads(check_output([sys.executable, __file__, sys.argv[1], "--capture"], text=True))
    archive = ArchiveStretch(b"")
    try:
        mixer = BoundedDragMixer(archive)
        locations = {"head": (30, 300_000), "interior": (6 * beat, 300_000), "end": (6 * beat, 132_650)}
        playback_modes = ((1, False), (0.8, False), (1.25, False), (0.8, True), (1.25, True))
        if ends:
            lengths = (132_650, 132_725, 132_775, 132_850, 133_150)
            cases = ((block, "end", mode, 6 * beat, frames, poll)
                     for block, mode, frames, poll in product((64, 128), playback_modes, lengths, (False, True)))
        else:
            cases = ((block, location, mode, *locations[location], False)
                     for block, location, mode in product((64, 128), locations, playback_modes))
        for block, location, (speed, key_lock), cue_tick, mixer.file_frames, poll in cases:
            mixer.playback_rate = word_float(float_word(speed))
            mixer.key_lock = key_lock
            first, second = [mixer.measure(sequence, cue_tick, block, poll=poll) for sequence in commands]
            assert first["digest"] == second["digest"], (block, location, speed, key_lock, first, second)
            for record in (first, second):
                assert record["first_read"] == record["anchor"] - PREROLL
                moves = [request for code, request in record["requests"][1:-1] if code == 0x8F]
                assert len(moves) == 4 and all(rate == float_word(1) and kind == 5 for _, _, rate, kind in moves)
                if location == "head":
                    assert any(frame < 0 for _, frame, _, _ in moves)
                    if speed == 0.8:
                        assert record["first_read"] == (-40 if key_lock else -104)
                        assert record["first_scratch_sample"] == (block if key_lock else 128)
                if location == "end" and not ends:
                    assert any(frame >= record["file_frames"] for _, frame, _, _ in moves)
                if location != "end":
                    assert record["silent_frames"] == 0
            if ends and not poll:
                unpolled = first
            elif poll:
                check_end_poll(unpolled, first, speed, key_lock)
            print(dumps(dict(block=block, location=location, speed=speed, key_lock=key_lock, polled=poll, **first)),
                  flush=True)
    finally:
        archive.accelerate.close()


def check_end_poll(unpolled, polled, speed, key_lock):
    frames = polled["file_frames"]
    assert polled["replacement"] == unpolled["replacement"]
    first_end = next((source for _, source, ended in polled["reports"] if ended), None)
    if first_end is None:
        assert polled["digest"] == unpolled["digest"]
    else:
        assert first_end > frames
    if speed == 0.8 and frames == 132_650 and key_lock:
        assert not polled["replacement_output"] and not unpolled["replacement_output"]
    if speed == 0.8 and ((not key_lock and frames <= 132_775) or (key_lock and 132_725 <= frames <= 132_850)):
        assert polled["scratch_output"] == [0, 511, 512]
        assert polled["replacement_output"] == [252, 260, 9]
        assert unpolled["replacement_output"][0] == 252 and unpolled["replacement_output"][2] > 9
    if speed == 1 and frames <= 132_850:
        assert not polled["replacement_output"] and not unpolled["replacement_output"]


if __name__ == "__main__":
    if "--capture" in sys.argv:
        print(dumps(capture()))
    else:
        compare(ends="--ends" in sys.argv)
