"""Check the recovered score terms against archived candidate scoring."""
import json
import random
from struct import pack, unpack

import arm_recommendation_catalogue as archive


def f32(number):
    return unpack('<f', pack('<f', number))[0]


def key_group(index):
    if index is None:
        return 1000
    relative = index if index < 12 else index - 12 + 3
    return (relative * 7) % 12 + 1


def score(seed, track, state):
    track_id = track['id']
    if track_id == seed['id'] or track_id in state['loaded']:
        return -1000.0
    age = state['recent'].get(str(track_id), 1800)
    total = 0.0 if age >= 1800 else f32(f32(f32(age / -1800) + 1) * -100)
    bpm = f32(state['tempo'])
    candidate = f32(track.get('bpm', 0))
    if bpm and candidate:
        penalty = f32(5 - abs(f32(bpm - candidate)))
        total = f32(total + (1.5 * penalty))
    elif bpm:
        total = f32(total - 200)
    elif candidate:
        total = f32(total + 20)
    if track.get('duration', 200) < 30:
        total = f32(total - 2)
    ref_key = seed.get('key')
    key = track.get('key')
    distance = abs(key_group(ref_key) - key_group(key))
    if distance == 0:
        total = f32(total + (6 if ref_key == key else 5))
    elif distance == 1:
        total = f32(total + (4 if (ref_key // 12) == (key // 12) else 3))
    else:
        total = f32(total - 2)
    if seed.get('artist') and track.get('artist') and seed['artist'] != track['artist']:
        total = f32(total + 1)
        if seed.get('album') and seed['album'] == track.get('album'):
            total = f32(total - 2)
    total = f32(total + track.get('rating', 0) * 0.2)
    return f32(total + 10) if state.get('partner') == track_id else total


random.seed(994)
count = 0
for reference in [None, *range(24)]:
    for tempo in (0, 118.5, 120, 126):
        seed = dict(id=1, bpm=120, artist='Reference', album='Same')
        if reference is not None:
            seed['key'] = reference
        candidates = []
        for index in range(20):
            track = dict(id=index + 2, bpm=random.choice((0, 60, 118.5, 120, 126.125, 240)),
                         duration=random.choice((0, 20, 29, 30, 200)), rating=random.randrange(6),
                         artist=random.choice(('', 'Reference', 'Different')),
                         album=random.choice(('', 'Same', 'Different')))
            key = random.choice([None, *range(24)])
            if key is not None:
                track['key'] = key
            candidates.append(track)
        state = dict(name='cross-check', tempo=tempo, partner=5, loaded=[8],
                     recent={str(track['id']): random.choice((0, 1, 899, 900, 1700, 1800, 1801)) for track in candidates})
        catalogue = dict(seed=seed, tracks=candidates)
        expected = [dict(id=track['id'], score=score(seed, track, state)) for track in [seed, *candidates]]
        expected.sort(key=lambda row: -row['score'])
        actual = archive.run(catalogue, state)
        assert actual == expected, (reference, tempo, actual, expected)
        count += len(actual)
print(json.dumps(dict(compared=count, order_matches=True, maximum_score_error=0), indent=2))
