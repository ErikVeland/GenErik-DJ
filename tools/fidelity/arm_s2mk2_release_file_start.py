"""Replay the S2 MK2 controller lift into the already running file-start press."""

import argparse
import csv
from itertools import product
import json
from pathlib import Path
import subprocess

from arm_hotcue_controller_clock import ControllerClock
from arm_hotcue_launch import arm, deck, entries, get, message, pair, put, regs, voice
from arm_s2mk2_press_file_start import FileStartPress
from arm_s2mk2_release_voice import DECK_HANDLERS
from arm_s2mk2_release_gain import GAIN
from arm_s2mk2_scratch_press import PRESS
from arm_scratch_release_cache import CONTROLLER, REPLY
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

    def measure(self, report, block, rate, lift):
        first, plateau, press_entry = self.start_press(report, block)
        self.gains.clear()
        self.held, self.platter_rate = True, rate
        mixed = []
        for i in range(lift):
            _, pcm, _ = self.render(first + i * block, block)
            mixed.extend(pcm)
        frame = first + lift * block
        self.set_clock(frame)
        raw_at_lift = pair(*get(self.incoming + 0xC, 2))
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
        for i in range((640 + block - 1) // block):
            old, pcm, _ = self.render(frame + i * block, block)
            old_tail.extend(old)
            mixed.extend(pcm)
        assert not any(old_tail[max(0, 256 - lift * block):])
        return dict(report=report, block=block, rate=rate, lift=lift, plateau=plateau, press_entry=press_entry,
                    raw_at_lift=raw_at_lift, source_report=source_report, delay=boundary - frame, entry=entry,
                    first=first, old_tail=sum(value != 0 for value in old_tail), gain=self.gains, mixed=mixed)


def compare_native(case, binary, streamed):
    values = (case[k] for k in ("report", "block", "rate", "lift", "delay", "entry"))
    args = [str(binary), "--scratch-release-file-start", *map(str, values), str(int(streamed))]
    output = subprocess.check_output(args, text=True)
    gains = [float(row["gain"]) for row in csv.DictReader(output.splitlines())]
    expected = [value / case["plateau"] for value in case["mixed"]]
    assert len(gains) == len(expected)
    maximum_error = max(abs(a - b) for a, b in zip(gains, expected))
    return dict(streamed=streamed, frames=len(gains), audio_error=maximum_error)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--native", type=Path)
    parser.add_argument("--check-head-pairs", action="store_true")
    parser.add_argument("--block", action="append", type=int)
    parser.add_argument("--sample-tolerance", type=float)
    args = parser.parse_args()
    if (args.check_head_pairs or args.sample_tolerance is not None) and args.native is None:
        parser.error("Audio comparison requires --native")
    archive = ArchiveStretch(b"")
    controller = controller_lifts(archive)
    probe = FileStartRelease(archive)
    try:
        cases = []
        blocks = args.block or (64, 96, 128)
        for report, block, rate, lift in product((0, 10, 100, 254, 256), blocks, (-0.5, 0, 0.5, 1.5), (0, 1, 2)):
            if lift * block >= 256:
                continue
            record = probe.measure(report, block, rate, lift)
            if args.native:
                record["native"] = [compare_native(record, args.native, streamed) for streamed in (False, True)]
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
