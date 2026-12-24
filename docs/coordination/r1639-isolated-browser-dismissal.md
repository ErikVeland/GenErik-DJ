# R1639 · Isolate browser dismissal from the deck load

The [repeated-load baseline](r1636-repeated-load-baseline.md) found late Cues before Music replied. This check measures Cue in the interval between browser close and the start of the incoming load.

## Mounted comparison

One Mac Release executable uses the application source from `87de4b7e`. Each process selects the same playlist occurrence and arms the mounted Load slider. The peer deck plays the same four-second loop. The replay sets a 4 ms Cue deadline just before slider release. It measures the first changed headphone buffer.

In the ordinary replay, the slider releases towards deck A and starts the load. In the dismissal replay, the slider releases at its centre. The test calls the same browser close action as Load. It checks the headphone signal before it starts the real load.

Deck A keeps its generation and phase with an empty load owner during that check. The clipped browser retains the playlist highlight. Music holds its reply for 100 ms on both paths.

The native playlist runs at both heights and in both orders, with four selections per process. Each row below covers eight selections. Cue times start at the scheduled deadline. Layout time starts just before the slider releases.

| Browser and action | First host layout | Cue handler | First changed headphone buffer | Buffers over 16.67 ms |
| --- | ---: | ---: | ---: | ---: |
| Partly open, dismiss | 15.32–27.41 ms | 23.36–38.99 ms | 29.89–54.45 ms | 8 of 8 |
| Partly open, load | 21.25–31.27 ms | 28.06–39.00 ms | 35.41–50.36 ms | 8 of 8 |
| Expanded, dismiss | 7.56–12.84 ms | 10.88–18.96 ms | 19.11–35.12 ms | 8 of 8 |
| Expanded, load | 9.68–23.03 ms | 11.05–32.90 ms | 24.61–43.53 ms | 8 of 8 |

From the partly open browser, dismissal alone brought the first buffer forward by 14.55–15.19 ms. The slowest repeat arrived 2.90–4.09 ms later. The first expanded result changed direction between orders. The slowest expanded repeat arrived 4.82–5.05 ms sooner with dismissal alone.

From the partly open browser, the first layout started 13.04–23.50 ms after close returned. The expanded browser took 5.10–8.97 ms. In all eight partly open dismissal cases, two host layouts finished before the Cue handler could run. Dismissal alone can exceed the touch budget before the incoming deck does any work.

The same executable repeated the isolated close with SwiftUI playlist rows. All four partly open checks exceeded 16.67 ms, with first changed buffers at 35.62–45.06 ms. Two of four expanded checks exceeded the limit, with first changed buffers at 13.16–26.32 ms. Both list implementations can reproduce the late Cue during dismissal. Keep the native list based on the [whole-load comparison](r1627-mounted-playlist-list-comparison.md).

## Verification

Two focused Mac tests passed. All 40 mounted replays restored 388,443 visible waveform bins, 168 sections and eight cues. The playing deck matched 10,638,848 stereo frames with zero stream faults. All 617 headphone buffers checked after the fade matched.

`TestBuilds/r1639` holds the temporary test patch, binary digest, fixture settings and timing logs. The reported freeze and physical A10X response remain open.
