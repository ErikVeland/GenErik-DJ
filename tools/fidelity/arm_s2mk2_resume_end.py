"""Trace the TDJ1 deck report and audio after a scratch release at EOF."""

import json
from itertools import product

from arm_hotcue_launch import arm, deck, get, pair, put, regs, voice
from arm_s2mk2_release_voice import ReleaseTiming
from arm_s2mk2_resume_edges import FileEdgeRelease
from arm_scratch_release_cache import CLOCK, words
from compare_key_lock import ArchiveStretch


class EndReport(FileEdgeRelease):
    def prepare(self, playing, key_lock, timing):
        outgoing, incoming = super().prepare(playing, key_lock, timing)
        self.report = self.archive.allocate(32)
        self.engine = get(voice + 0x1C8)[0]
        for obj in (self.media, self.sound):
            put(obj + 0x5C, *words(self.file_frames))
        put(voice + 0x34, *words(self.file_frames))
        duration_ticks = round(self.file_frames * 10_000_000 / 44100)
        self.archive.call(0x176C00, self.report, voice, *words(duration_ticks))
        put(voice + 0x50, *get(self.report, 2))
        return outgoing, incoming

    def poll(self, stamp, source, call):
        put(self.engine + 0x1C20, *words(source))
        put(self.engine + 0x3C20, *words(stamp))
        put(CLOCK + 0x24, *words(stamp))
        active_before = bool(arm.mem_read(voice + 0x4C, 1)[0])
        call(0x17F3FC, deck, CLOCK, self.report, self.report + 8)
        call(0x17F274, deck)
        return dict(source_report=source, stamp=stamp, beat=pair(*get(self.report + 8, 2)),
                    active_before=active_before, deck_playing=bool(arm.reg_read(regs[0])),
                    file_end=bool(arm.mem_read(voice + 0x174, 1)[0]))

    def render_at_end(self, length, timing, key_lock, block, poll_every=1):
        self.file_frames = length
        call = self.archive.call
        reports = []

        def observe(address, *args, stack_args=()):
            call(address, *args, stack_args=stack_args)
            if address == 0x194C40 and args[0] == self.incoming:
                context = args[1]
                report = pair(*get(get(context + 0x38)[0], 2))
                stamp = pair(*get(get(context + 0x3C)[0], 2))
                poll_due = (len(reports) + 1) % poll_every == 0
                reports.append(self.poll(stamp, report, call) if poll_due else None)

        self.archive.call = observe
        try:
            result = self.render_release(timing, key_lock, block, 0, callbacks=12)
        finally:
            self.archive.call = call
        duration_beat = pair(*get(voice + 0x50, 2))
        assert len(reports) == len(result["blocks"])
        for row in reports:
            if row is None or not row["active_before"]:
                continue
            assert row["deck_playing"] == (row["source_report"] <= length), row
            if not row["deck_playing"]:
                assert row["file_end"] and row["beat"] == duration_beat, row
        cache_length = length / (timing.rate if key_lock else 1)
        terminal = result["planned_cache_frame"] >= cache_length
        if terminal:
            assert any(row and row["file_end"] and not row["deck_playing"] for row in reports)
            assert all(row["first_incoming_sample"] is None for row in result["blocks"])
            assert any(row["outgoing_samples"] for row in result["blocks"][:3])
            assert result["blocks"][-1]["silent_samples"] == block
        result.update(file_frames=length, duration_beat=duration_beat, reports=reports, terminal=terminal)
        return result

    def check_threshold(self, offset, synced, key_lock):
        self.file_frames = 300_000
        timing = ReleaseTiming(source_frame=299_000, synced=synced, rate=1.25)
        self.prepare(True, key_lock, timing)
        self.dispatch(0x2A988, 1)
        row = self.poll(timing.command_frame, self.file_frames + offset, self.archive.call)
        assert row["active_before"]
        assert row["deck_playing"] == (offset <= 0), row
        if offset > 0:
            assert row["beat"] == pair(*get(voice + 0x50, 2)), row
        return row


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = EndReport(archive)
        renders = []
        for length, synced, lock, rate, distance, block in product(
            (300_000, 305_000), (False, True), (False, True), (1, 1.25), (500, 100), (64, 128, 256)
        ):
            timing = ReleaseTiming(source_frame=length - distance, rate=rate, synced=synced)
            renders.append(replay.render_at_end(length, timing, lock, block))
        thresholds = [replay.check_threshold(*args) for args in product((-1, 0, 1), (False, True), (False, True))]
        print(json.dumps(dict(renders=renders, thresholds=thresholds), indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
