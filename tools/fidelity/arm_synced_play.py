"""Compare normal Synced Play with the archived deck start scheduler."""

from ctypes import c_double
from itertools import product

from arm_stripe import Entry, beat, load_host_transport, schedule_deck


def compare_synced_play():
    plan = load_host_transport().tdj_synced_play_plan
    plan.argtypes = [c_double, c_double]
    plan.restype = Entry
    offsets = (-1, 0, 1, beat // 2 - 1, beat // 2, beat // 2 + 1)
    positions = sorted({start * beat + offset for start, offset in product((0, 1, 2, 3, 4, 8, 33), offsets)
                        if start * beat + offset >= 0})
    pickups = [-4 * beat, -beat - 1, -beat, -beat // 2, -1]
    references = [32 * beat + phase for phase in positions if phase < 8 * beat]
    before_downbeat = [-8 * beat, -4 * beat - 1, -4 * beat, -4 * beat + 1, -beat, -1, 0, 1, beat // 2, beat]
    vectors = list(product(positions + pickups, references))
    vectors += list(product([-4 * beat, -1, 0, 1, beat // 2, beat, beat + 1, 4 * beat], before_downbeat))
    # Match the offset-grid host fixtures at the reference's fixed-point beat resolution.
    vectors.extend((round((cue - 500) / 3750 * beat - beat), round(reference * beat))
                   for cue, reference in ((0, -0.25), (345.25, 1.5)))
    differences = []
    for source, reference in vectors:
        original = schedule_deck(source, reference, True)
        replica = plan(source / beat, reference / beat)
        expected = (round(replica.source_beat * beat), round(replica.reference_beat * beat))
        if original != expected:
            differences.append((source / beat, reference / beat, original, expected))
    print(f"{len(vectors) - len(differences)} ordinary Synced Play scheduler comparisons matched.")
    if differences:
        print(f"First differences (cue, clock, original, GenErik): {differences[:6]}")
        raise SystemExit(3)


if __name__ == "__main__":
    compare_synced_play()
