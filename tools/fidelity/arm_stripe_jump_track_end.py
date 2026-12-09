"""Replay a scheduled TDJ1 stripe jump while the outgoing voice reaches EOF."""

import json
from itertools import product
from struct import unpack
from sys import argv

from arm_hotcue_launch import arm, beat, deck, get, pair, put
from arm_s2mk2_release_voice import ReleaseTiming
from arm_s2mk2_resume_end import EndReport
from arm_scratch_release_cache import CLOCK, words
from compare_key_lock import ArchiveStretch, float_word


def replay(probe, block, report_offset, report_clock_offset=None):
    archive = probe.archive
    probe.file_frames = 300_000
    timing = ReleaseTiming(source_frame=299_500, rate=1, command_frame=88_200, beat_tick=5 * beat)
    outgoing, incoming = probe.prepare(True, False, timing)
    put(CLOCK, *words(timing.command_frame), *words(timing.beat_tick), float_word(120))
    put(deck + 0x3C, *words(8 * beat), *words(40_000_000))
    # Supply the source-bar result and reference deadline to the native deck scheduler.
    probe.bridges[0x33164A] = lambda *_: 1
    archive.call(0x181338, deck, CLOCK, *words(8 * beat), stack_args=(0, 0, 0))
    boundary = pair(*get(incoming + 0x190, 2))
    assert get(incoming + 0x1C0)[0] == 18
    assert boundary == pair(*get(outgoing + 0x198, 2)) and boundary > timing.command_frame + 512
    entry = pair(*get(incoming + 0xC, 2))
    assert 0 < entry < timing.source_frame
    probe.prepare_incoming(entry, timing, False)

    # Inject the last rendered source report and run TDJ1's normal deck position query.
    report_frame = timing.command_frame + 512 if report_clock_offset is None else boundary + report_clock_offset
    report = probe.poll(report_frame, probe.file_frames + report_offset, archive.call)
    assert report["active_before"]
    assert report["file_end"] == (report_offset > 0)
    assert report["deck_playing"] == (report_offset <= 0)

    context = archive.allocate(0x200)
    left, right, scratch_left, scratch_right = (archive.allocate(4096 * 4) for _ in range(4))
    put(context, scratch_left, scratch_right, scratch_left, scratch_right)
    put(context + 0x10, 0x1000, 0, left, right)
    put(context + 0x20, block, 0)
    put(context + 0x30, left, right, probe.engine + 0x1C20, probe.engine + 0x3C20)
    put(context + 0x44, float_word(1), 1, float_word(1), float_word(1))

    first_nonzero = None
    for stamp in (boundary - block, boundary, boundary + block, boundary + 2 * block):
        put(context + 0x28, *words(stamp))
        for buffer in (left, right, scratch_left, scratch_right):
            arm.mem_write(buffer, bytes(block * 4))
        archive.call(0x194C40, incoming, context)
        samples = unpack(f"<{block}i", arm.mem_read(left, block * 4))
        if first_nonzero is None:
            first_nonzero = next((stamp + offset for offset, value in enumerate(samples) if value), None)
    if report_offset > 0:
        assert first_nonzero is None
    else:
        assert first_nonzero in (boundary, boundary + 1), (block, report_offset, first_nonzero)
    return dict(block=block, report_offset=report_offset, report=report, deadline=boundary,
                entry=entry, first_nonzero=first_nonzero)


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        probe = EndReport(archive)
        report_times = (-1, 0) if "--at-deadline" in argv[2:] else (None,)
        cases = product((64, 128, 256), (-1, 0, 1), report_times)
        print(json.dumps([replay(probe, *case) for case in cases], indent=2))
    finally:
        archive.accelerate.close()
