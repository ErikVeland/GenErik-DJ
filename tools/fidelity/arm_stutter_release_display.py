"""Follow the archived display and voice scheduler after a Stutter lift."""

from itertools import product
import json
from pathlib import Path
from subprocess import check_output
import sys

from arm_direct_stutter_voice import DirectVoice
from arm_hotcue_launch import deck, get, put, voice
from arm_scratch_release_cache import CLOCK, words
from arm_stutter_tempo_release import render_release
from compare_key_lock import ArchiveStretch


def observe_release(mixer, plan, flux, initial_loop, *, clear_loop=False):
    destination = None
    display = []
    requests = []

    def poll(mixer, frame):
        nonlocal destination
        if destination is None:
            destination = mixer.archive.allocate(0x80)
        put(CLOCK + 0x24, *words(frame))
        mixer.archive.call(0x17F468, deck, CLOCK, destination)
        mixer.dispatch = []
        mixer.archive.call(0x176CD0, voice, CLOCK, 0, 0)
        requests.extend((frame, *command) for command in mixer.dispatch)
        mixer.dispatch = None
        display.append((frame, get(deck + 0xBC)[0] & 255, get(voice + 0x100)[0] & 255))

    rendered, bounds = render_release(mixer, plan, flux, True, 0 if clear_loop else None,
                                      observe_parent_wrap=not clear_loop, poll=poll)
    transitions = [value for index, value in enumerate(display)
                   if index == 0 or value[1:] != display[index - 1][1:]]
    reports = [position for _, position, direct, _ in rendered if direct]
    wraps = sum(after < before for before, after in zip(reports, reports[1:]))
    gesture_states = plan["gesture_loop_states"]
    assert [enabled for enabled, _, _ in gesture_states] == [initial_loop, 1, 1, 1]
    assert all(state[1:] == gesture_states[0][1:] for state in gesture_states)
    assert plan["gesture_loop_writes"] == ([] if initial_loop else [[0x182ADA, 1]])
    if clear_loop:
        assert transitions[-1][1:] == (0, 0) and wraps == 0, (transitions, wraps)
        assert bounds[2] == 0
    else:
        assert len(transitions) == 1 and transitions[0][1:] == (1, 1)
        assert bounds == (44100, 66150, 1) and wraps == 1
    assert not requests
    return dict(gesture_loop_states=gesture_states, gesture_loop_writes=plan["gesture_loop_writes"], clear_loop=clear_loop,
                bounds=bounds, transitions=transitions, wraps=wraps, scheduler_requests=len(requests),
                first_request=requests[0] if requests else None)


def main():
    planner = Path(__file__).with_name("arm_live_stutter_tempo.py")
    archive = ArchiveStretch(b"")
    try:
        mixer = DirectVoice(archive)
        for (old_bpm, new_bpm), initial_loop in product(((120, 150), (150, 90)), (0, 1)):
            mode = "--release-voices" if initial_loop else "--release-open-track-voices"
            plan = json.loads(check_output([sys.executable, str(planner), sys.argv[1], mode,
                                           *map(str, (old_bpm, new_bpm, 2, 5, 512, 100))]))
            for flux, clear_loop in product((0, 1), (False, True)):
                result = observe_release(mixer, plan, flux, initial_loop, clear_loop=clear_loop)
                print(json.dumps(dict(old_bpm=old_bpm, new_bpm=new_bpm, flux=flux, **result)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
