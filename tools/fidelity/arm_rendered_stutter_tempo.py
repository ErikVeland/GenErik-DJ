"""Render captured Stutter tempo-edit commands with explicit old-voice admission."""

from itertools import groupby, product
import json
from pathlib import Path
from struct import unpack_from
from subprocess import check_output
import sys

from arm_rendered_stutter import StutterMixer
from compare_key_lock import ArchiveStretch


def silent_runs(pcm, origin, start, end):
    assert origin <= start < end <= origin + len(pcm)
    runs = []
    position = start
    for silent, group in groupby(pcm[start - origin:end - origin], lambda sample: sample == (0, 0)):
        count = sum(1 for _ in group)
        if silent:
            runs.append((position - start, count))
        position += count
    return runs


def deadline(descriptor):
    return unpack_from("<q", descriptor, 0x14)[0]


def measure(mixer, plan, block):
    before, after = [[bytes.fromhex(descriptor) for _, descriptor in plan[part]] for part in ("before", "after")]
    edit = plan["edit_frame"]
    first_new = deadline(after[0])
    end = min(deadline(before[-1]), deadline(after[-1]))
    assert deadline(before[0]) < edit < first_new + block < end

    def render(descriptors, limit):
        origin, edges, pcm = mixer.mix(descriptors, block)
        assert len(edges) == len(descriptors)
        return silent_runs(pcm, origin, edit, limit)

    variants = {"old_clock": before}
    for label, cutoff in (("old_deadlines_through_edit", edit), ("old_deadlines_before_new_cut", first_new)):
        retained = [descriptor for descriptor in before if deadline(descriptor) < cutoff]
        variants[label] = sorted(retained + after, key=deadline)
    runs = {label: render(descriptors, end) for label, descriptors in variants.items()}
    assert not runs["old_clock"]
    return dict(first_replacement=first_new - edit, next_refresh_frame=plan["next_refresh"] - edit,
                measured_frames=end - edit, silent_runs=runs, direct_requests=len(plan["direct"]),
                direct_voice_poll=plan["direct_voice_poll"])


def main():
    planner = Path(__file__).with_name("arm_live_stutter_tempo.py")
    command = [sys.executable, str(planner), sys.argv[1], "--voices"]
    archive = ArchiveStretch(b"")
    try:
        mixer = StutterMixer(archive)
        for (old, new), divisor, columns, step, elapsed in product(
                ((90, 150), (150, 90), (120, 150), (120, 90)), (2, 3), (2, 5), (256, 512), (100,)):
            plan = json.loads(check_output([*command, *map(str, (old, new, divisor, columns, step, elapsed))]))
            for block in (64, 128):
                result = measure(mixer, plan, block)
                print(json.dumps(dict(old_bpm=old, new_bpm=new, divisor=divisor, columns=columns,
                                      step=step, elapsed_ticks=elapsed, block=block, **result)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
