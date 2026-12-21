# R1253 · Isolate the loading ring animation

The Mac host still made hundreds of layout calls after its first callback with either sizing setting. Three samples from the earlier held-source profile included SwiftUI repeat animation during host layout. The dock uses repeat animation to rotate its loading ring. See the [sizing comparison](r1252-replay-host-sizing.md) and the [held-source profile](r1251-held-source-profile.md).

The temporary trial holds the ring at its starting angle in one mode. Both modes retain the ring, Play button, size, colour and hit targets. They use the same binary, default AppKit sizing and a 100 ms provider delay. The replay measures the initial queue gap and the later host layout calls separately.

## Retained mix results

Each mode ran first once in each browser state. Each process made one first load and seven repeats. The layout counts and CPU below cover the interval after the first callback and before the source reply.

| Measure | Rotating ring | Static ring |
| --- | ---: | ---: |
| Median layout calls on repeats | 569 | 3 |
| Median layout CPU on repeats | 56.39 ms | 1.72 ms |
| Worst repeat queue gap before source reply | 19.95 ms | 19.56 ms |
| Worst first-load queue gap through writes | 23.73 ms | 25.11 ms |

Holding the ring reduced the later layout count in all four comparisons. Repeats with a gap over 16.67 ms before the source reply fell from 17 to 14 of 28. Simulated cue responses over 16.67 ms fell from six to two of 32 loads. The worst first-load gap through writes increased.

All three focused checks passed in both modes. The dock render showed the ring around Play on the preparing deck. Queued Play still worked during registration. All 64 mix loads kept the peer loop, the full waveform, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors.

The app keeps the rotating ring. The trial locates the source of the repeated layout work in the Mac host. Test an animation that keeps rotation and limits the layout work. The 13-second freeze and physical A10X acceptance remain open.

`TestBuilds/r1253` holds the trial patch, binary digest, focused logs, matched settings and `comparison.txt`.
