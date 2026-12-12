"""Compare saved-loop onset, cue parking and Flux lift near frame zero."""

import json
from os import environ
from pathlib import Path
from struct import iter_unpack
from subprocess import run
from sys import argv

from compare_saved_loop_release import sample_rate
from saved_loop_host import expected_peer_sample, host_release


def compare_preview(probe, archive):
    speed, synced = archive["rate"], archive["sync"]
    wait, block, lift = archive["wait"], archive["block"], archive["lift"]
    clock_period = sample_rate / (2 * (speed if synced else 1))
    press = round(clock_period * (2 if synced else 1)) - wait
    expected_peer = expected_peer_sample(archive["key_lock"])
    renders = []
    for streamed in (False, True):
        args = (4 if archive["flux"] else 3, 1, int(synced), press, 2 * sample_rate, int(streamed), lift)
        env = {**environ, "GENERIK_FIDELITY_CALLBACK_FRAMES": str(block),
               "GENERIK_FIDELITY_LOOP_START": str(archive["loop_start"]),
               "GENERIK_FIDELITY_PROMOTED_RATE": str(speed)}
        if archive["key_lock"]:
            env["GENERIK_FIDELITY_PROMOTED_KEYLOCK"] = "1"
        capture = run([probe, *map(str, args), "constant"], env=env, capture_output=True, check=True)
        audio, peer = zip(*iter_unpack("<ff", capture.stdout))
        assert all(sample == expected_peer for sample in peer)
        assert len(audio) == lift
        parked, low, high, deadline, misses = map(float, capture.stderr.split())
        assert parked == 2 * sample_rate and misses == 0
        assert low == archive["loop_start"] and high - low == sample_rate // 2
        renders.append((audio, int(deadline - press)))
    assert renders[0] == renders[1]
    audio, deadline = renders[0]
    onset = next(index for index, sample in enumerate(audio) if sample)
    return {"first_audible": onset, "wait": deadline, "parked_cue": parked, "loop_bounds": [low, high]}


def main():
    probe = argv[2]
    rows = []
    for archived in json.loads(Path(argv[3]).read_text()):
        preview = compare_preview(probe, archived)
        audio, release = host_release(probe, archived["flux"], archived["wait"], 2 * sample_rate, archived["lift"],
                                      True, archived["block"], rate=archived["rate"], key_lock=archived["key_lock"],
                                      loop_start=archived["loop_start"])
        rows.append({"archive": archived, "preview": preview, "release": release, "release_minimum_pcm": min(audio)})
    print(json.dumps(rows, indent=2))


if __name__ == "__main__":
    main()
