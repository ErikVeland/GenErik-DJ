"""Replay the S2 MK2 controller lift into the already running file-start press."""

import argparse
import csv
from itertools import product
import json
from pathlib import Path
import subprocess

from arm_hotcue_controller_clock import ControllerClock
from arm_hotcue_launch import arm, deck, entries, get, message, pair, put, regs, voice
from arm_s2mk2_mixer_release import CACHE_READ
from arm_s2mk2_press_file_start import FileStartPress
from arm_s2mk2_release_voice import DECK_HANDLERS
from arm_s2mk2_release_gain import GAIN
from arm_s2mk2_scratch_press import PRESS
from arm_scratch_release_cache import CONTROLLER, REPLY, words
from compare_key_lock import ArchiveStretch, float_word


CONTACT_END = 0xB2
RESUME = 0x26


def controller_lifts(archive):
    controller = ControllerClock(archive)
    try:
        cases = []
        for side, rate in product(range(2), (0, -0.5, 0.5, -1.5, 1.5, -3, 3, -3.001, 3.001)):
            controller.reset()
            controller.contact(side, True)
            controller.capture(64)
            put(controller.provider + side * 24 + 0x40, float_word(rate))
            controller.contact(side, False)
            tail = get(controller.provider + 16)[0]
            packets = [get(controller.queue + i * 204)[0] for i in range(tail)]
            assert packets == [PRESS, CONTACT_END] + ([RESUME] if abs(rate) <= 3 else []), (side, rate, packets)
            cases.append(dict(side=side, rate=rate, packets=packets))
        return cases
    finally:
        controller.close()


class FileStartRelease(FileStartPress):
    def mixer_bridge(self, cpu, address, size, data):
        super().mixer_bridge(cpu, address, size, data)
        if address == CACHE_READ and self.renderer == self.resumed and self.first_resume_read is None:
            source = pair(cpu.reg_read(regs[1]), cpu.reg_read(regs[2]))
            if source >= 0:
                self.first_resume_read = dict(source=source, segment=pair(*get(self.context + 0x28, 2)))

    def gain(self, cpu, address, size, data):
        if address == GAIN and self.renderer in (self.outgoing, self.incoming, self.resumed):
            state, _, _, count = (cpu.reg_read(reg) for reg in regs)
            mode, packed, delay = get(state, 3)
            roles = {self.outgoing: "playback", self.incoming: "scratch", self.resumed: "resume"}
            self.gains.append(dict(voice=roles[self.renderer], frame=pair(*get(self.context + 0x28, 2)),
                                   mode=mode, gain=packed >> 16, target=packed & 0xFF80, delay=delay, count=count))

    def prepare_mixer(self, *args):
        super().prepare_mixer(*args)
        self.resumed = self.archive.allocate(0x500)
        self.archive.call(0x194030, self.resumed, 2)
        put(self.resumed + 0x134, 1 << 24)
        put(self.resumed + 0x160, 1 << 24)
        put(self.mixer + 0x20, self.resumed)
        queue = self.archive.allocate(64)
        put(CONTROLLER + 0x18, queue, queue + 64)
        arm.mem_write(deck + 0xC1, b"\1\0\1")
        put(deck + 0x190, float_word(1))
        self.reads = []
        self.gains = []
        self.first_resume_read = None

    def measure(self, report, block, rate, lift, forced_report=None):
        first, plateau, press_entry = self.start_press(report, block)
        self.gains.clear()
        self.held, self.platter_rate = True, rate
        mixed = []
        position, travelled = press_entry, 0
        reports = []
        for i in range(lift):
            _, pcm, _ = self.render(first + i * block, block)
            mixed.extend(pcm)
            raw = pair(*get(self.incoming + 0xC, 2))
            travelled += abs(raw - position)
            position = raw
            reported = pair(*get(self.mixer + 0x1C20, 2))
            assert reported == raw + max(0, 255 - travelled), (report, block, rate, i, raw, reported, travelled)
            reports.append(dict(raw=raw, reported=reported, travelled=travelled))
        frame = first + lift * block
        self.set_clock(frame)
        raw_at_lift = pair(*get(self.incoming + 0xC, 2))
        if forced_report is not None:
            put(self.mixer + 0x1C20, *words(forced_report))
            put(self.mixer + 0x3C20, *words(frame))
        source_report = pair(*get(self.mixer + 0x1C20, 2))
        self.requests.clear()
        put(message, CONTACT_END)
        self.archive.call(DECK_HANDLERS[0], CONTROLLER, message, entries, REPLY)
        assert not self.requests and get(self.resumed + 0x1C0)[0] == 0
        self.dispatch(DECK_HANDLERS[0], 1)
        assert get(self.resumed + 0x1C0)[0] == 19
        assert arm.mem_read(voice + 0x100, 2) == bytes(2)
        entry = pair(*get(self.resumed + 0xC, 2))
        boundary = pair(*get(self.resumed + 0x190, 2))
        assert boundary == pair(*get(self.incoming + 0x198, 2))
        assert 253 <= boundary - frame <= 259 and self.requests[1][1] == entry
        self.held = False
        old_tail = []
        window = max(640, 640 - entry) if forced_report is not None else 640
        for i in range((window + block - 1) // block):
            old, pcm, _ = self.render(frame + i * block, block)
            old_tail.extend(old)
            mixed.extend(pcm)
        assert not any(old_tail[max(0, 256 - lift * block):])
        resume_read = self.first_resume_read
        assert resume_read is not None and resume_read["source"] >= 0, (report, block, rate, lift, entry, resume_read)
        if entry < 0:
            first_read = boundary
            while entry + first_read - boundary < 0:
                offset = (first_read - first) % block
                first_read += min(block - offset, 128 - offset % 128)
            assert resume_read == dict(source=entry + first_read - boundary, segment=first_read)
        return dict(report=report, block=block, rate=rate, lift=lift, plateau=plateau, press_entry=press_entry,
                    raw_at_lift=raw_at_lift, source_report=source_report, delay=boundary - frame, entry=entry,
                    first=first, old_tail=sum(value != 0 for value in old_tail), gain=self.gains, mixed=mixed,
                    window=window, resume_read=resume_read, pre_lift_reports=reports)


def compare_native(case, binary, streamed, project=False):
    values = (case[k] for k in ("report", "block", "rate", "lift", "delay", "entry"))
    mode = "--scratch-release-using-report" if project else "--scratch-release-file-start"
    args = [str(binary), mode, *map(str, values), str(int(streamed)), str(case["window"])]
    output = subprocess.check_output(args, text=True)
    rows = list(csv.DictReader(output.splitlines()))
    gains = [float(row["gain"]) for row in rows]
    expected = [value / case["plateau"] for value in case["mixed"]]
    assert len(gains) == len(expected)
    maximum_error = max(abs(a - b) for a, b in zip(gains, expected))
    comparison = dict(streamed=streamed, frames=len(gains), audio_error=maximum_error)
    if project:
        reports = [float(rows[i * case["block"]]["report"]) for i in range(case["lift"])]
        reported_entry = float(rows[case["lift"] * case["block"]]["entry"])
        assert reports == [item["reported"] for item in case["pre_lift_reports"]], (case["pre_lift_reports"], reports)
        assert reported_entry == case["entry"], (case["source_report"], reported_entry, case["entry"])
        comparison.update(reports=reports, projected_entry=reported_entry)
    return comparison


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--native", type=Path)
    parser.add_argument("--check-head-pairs", action="store_true")
    parser.add_argument("--block", action="append", type=int)
    parser.add_argument("--sample-tolerance", type=float)
    parser.add_argument("--signed-entries", action="store_true")
    parser.add_argument("--controller-report", action="store_true")
    args = parser.parse_args()
    if (args.check_head_pairs or args.sample_tolerance is not None) and args.native is None:
        parser.error("Audio comparison requires --native")
    if args.controller_report and (args.signed_entries or args.native is None):
        parser.error("The native report comparison requires --native and natural report inputs")
    archive = ArchiveStretch(b"")
    controller = controller_lifts(archive)
    probe = FileStartRelease(archive)
    try:
        cases = []
        blocks = args.block or (64, 96, 128)
        if args.signed_entries:
            inputs = product((800,), blocks, (-0.5, 0.5), (0, 2, 4), (-270, -390, -640))
        else:
            inputs = (case for case in product((0, 10, 100, 254, 256), blocks, (-0.5, 0, 0.5, 1.5), (0, 1, 2))
                      if case[1] * case[3] < 256)
        for inputs_for_case in inputs:
            report, block, rate, lift = inputs_for_case[:4]
            record = probe.measure(*inputs_for_case)
            if args.native:
                record["native"] = [compare_native(record, args.native, streamed, args.controller_report)
                                    for streamed in (False, True)]
                tolerance = args.sample_tolerance
                if tolerance is None and args.check_head_pairs and rate <= 0:
                    tolerance = 0.00004
                if tolerance is not None:
                    assert all(row["audio_error"] <= tolerance for row in record["native"]), (report, block, rate, lift)
            cases.append(record)
        print(json.dumps(dict(controller=controller, cases=cases), indent=2))
    finally:
        probe.close()
        archive.accelerate.close()


if __name__ == "__main__":
    main()
