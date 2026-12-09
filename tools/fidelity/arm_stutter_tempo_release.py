"""Compare TDJ1's Stutter release with a held renderer on the same clock."""

from itertools import product
import json
from pathlib import Path
from subprocess import check_output
import sys

from arm_direct_stutter_voice import DirectVoice
from arm_hotcue_launch import arm, deck, get, pair, put, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_scratch_release_cache import CLOCK, TAG, words
from compare_key_lock import ArchiveStretch


def render_release(mixer, plan, flux, release, parent_loop, *, observe_parent_wrap=False, poll=None):
    block = 64
    frame = plan["launch_frame"]
    descriptor = bytes.fromhex(plan["direct"][-1])
    engine, renderer_id, loop_start, loop_end = mixer.install_preview(descriptor, frame, block)
    for address, data in plan["controller_state"]:
        arm.mem_write(address, bytes.fromhex(data))
    put(voice + 0x30, 300000 // 22050)
    arm.mem_write(deck + 0xBC, b"\1")
    arm.mem_write(deck + 0x16, bytes((flux,)))
    if parent_loop is None:
        parent_loop = get(deck + 0x14)[0] >> 8 & 255
    else:
        arm.mem_write(deck + 0x15, bytes((parent_loop,)))
    mixer.report = mixer.archive.allocate(8)
    release_frame = plan["edit_frame"] + 256
    parent_start = 44100
    cache_start = min(parent_start, loop_start) if parent_loop else loop_start
    for chunk in range(cache_start // CHUNK_FRAMES, (loop_end + 22000) // CHUNK_FRAMES + 1):
        mixer.cache_block(0, chunk, 1, TAG)
    rendered = []
    end_frame = release_frame + (24000 if observe_parent_wrap else loop_end - loop_start + block)
    geometry = None
    while frame < end_frame:
        if frame == plan["edit_frame"]:
            mixer.change_tempo(plan)
        if frame == release_frame and release:
            tick = mixer.archive.allocate(8)
            put(CLOCK + 0x24, *words(frame))
            mixer.archive.call(0x1737C8, tick, CLOCK, *words(frame))
            mixer.archive.call(0x183AFA, deck, CLOCK, *get(tick, 2))
            assert not get(voice + 0x144)[0] & 255
        if frame == release_frame:
            start, end = (pair(*get(mixer.renderer + offset, 2)) for offset in (0x1C, 0x24))
            geometry = (start, end, get(mixer.renderer + 0x1BC)[0] & 255)
        boundary = min(end for end in (plan["edit_frame"], release_frame, end_frame) if end > frame)
        count = min(block, boundary - frame)
        put(mixer.context + 0x20, count)
        pcm = mixer.render((mixer.renderer,), frame, count)
        report = mixer.cursor_report(engine)
        if poll is None:
            mixer.archive.call(0x17AF2A, voice)
        else:
            poll(mixer, frame + count)
        if frame >= release_frame:
            rendered.append((pcm, report, get(voice + 0x100)[0] & 255,
                             get(mixer.renderer + 0x1C0)[0] == renderer_id))
        frame += count
    if observe_parent_wrap:
        assert len(rendered) * block == 24000
        assert all(row[2:] == (1, True) for row in rendered)
        assert all(sample != (0, 0) for pcm, *_ in rendered for sample in pcm)
    return rendered, geometry


def main():
    planner = Path(__file__).with_name("arm_live_stutter_tempo.py")
    archive = ArchiveStretch(b"")
    try:
        mixer = DirectVoice(archive)
        for old_bpm, new_bpm in ((120, 150), (150, 90)):
            for columns, step in product((2, 5), (256, 512)):
                plan = json.loads(check_output([sys.executable, str(planner), sys.argv[1], "--release-voices",
                                               *map(str, (old_bpm, new_bpm, 2, columns, step, 100))]))
                for flux, parent_loop in product((0, 1), repeat=2):
                    control, held_loop = render_release(mixer, plan, flux, False, parent_loop)
                    released, release_loop = render_release(mixer, plan, flux, True, parent_loop)
                    equal_prefix = next((i for i, (a, b) in enumerate(zip(control, released)) if a != b), len(control))
                    assert 0 < equal_prefix < len(control)
                    assert released[0][2:] == (1, True)
                    assert released[-1][2:] == (parent_loop, True)
                    assert control[-1][1] < held_loop[1] < released[-1][1]
                    if parent_loop:
                        assert release_loop[0] < held_loop[0] < held_loop[1] < release_loop[1]
                        assert release_loop[2] == 1
                        assert all(sample != (0, 0) for block, *_ in released for sample in block)
                    else:
                        assert release_loop == (*held_loop[:2], 0)
                    print(json.dumps(dict(old_bpm=old_bpm, new_bpm=new_bpm, columns=columns, step=step, flux=flux,
                                          parent_loop=parent_loop, held_loop=held_loop, release_loop=release_loop,
                                          equal_prefix_blocks=equal_prefix, compared_blocks=len(control),
                                          release_first=released[0][1:], release_last=released[-1][1:],
                                          hold_last=control[-1][1:])), flush=True)
                    if parent_loop and (columns, step) == (5, 512):
                        blocks, bounds = render_release(mixer, plan, flux, True, True, observe_parent_wrap=True)
                        reports = [row[1] for row in blocks]
                        wraps = [(before, after) for before, after in zip(reports, reports[1:]) if after < before]
                        assert bounds == (44100, 66150, 1)
                        assert len(wraps) == 1
                        previous, next_position = wraps[0]
                        assert abs(previous - bounds[1]) < 64
                        assert next_position - bounds[0] == previous - bounds[1] + 64
                        print(json.dumps(dict(old_bpm=old_bpm, new_bpm=new_bpm, flux=flux,
                                              parent_wrap=wraps[0], blocks=len(blocks))), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
