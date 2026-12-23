# R1462 · Keep clipped browser controls stable during dismissal

The mounted R1235 replay traced a partly open browser on R1461 source. On the first load, the main thread ran for 27.35 of 27.68 ms before its first host layout. SwiftUI graph work appeared in 24 of 28 running samples in that interval. The first host layout took 3.87 ms. The headphone handler started 36.24 ms after selection. The source had already resolved at 2.61 ms.

In the three repeats, the first host layout began 13.25 to 24.91 ms after selection. The headphone handler began 23.09 to 39.02 ms after selection. The trace attributes most of this interval to main-thread work. The profile kept the peer loop sample-exact and restored the full mix preparation on all four loads.

The browser already keeps the last song title and artwork while the panel clips its detail view. The trial uses that same song to keep the Load and prep controls visually stable. Both actions still require the current selection. A selection change still cancels the Load slider contact. The browser uses its existing hit-test and accessibility gates.

Three focused Mac tests passed across four cases. The iOS SDK parsed the changed view. An offscreen workspace check dismissed the browser during an armed drag. Deck A and the prep list stayed empty on release. A fresh drag loaded the track after reopening. Deck B kept its playback generation.

## Paired private mix replay

Each process walked 448 catalogue steps. It then loaded the mix once and repeated the load three times from the partly open browser. The mounted headphone cue was due 4 ms after selection. The replay used 512-frame software buffers and the 16.67 ms cue limit.

Each cell gives the baseline followed by the trial in milliseconds. Display intervals overlap the phase from selection to transport commit.

| Run order | First display gap | Worst repeat display gap | First full waveform | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Baseline first | 34.82 → 32.49 | 46.55 → 47.08 | 85.69 → 81.97 | 35.09 → 37.23 | 48.02 → 43.19 |
| Trial first | 42.09 → 34.50 | 41.03 → 49.60 | 88.78 → 85.31 | 40.47 → 38.55 | 46.26 → 54.31 |
| Recheck, trial first | 44.52 → 43.79 | 45.26 → 39.17 | 91.65 → 101.00 | 38.69 → 52.20 | 45.38 → 46.32 |
| Recheck, baseline first | 42.29 → 49.94 | 41.13 → 40.74 | 91.53 → 101.97 | 41.81 → 51.29 | 43.44 → 44.09 |

The first headphone buffer took longer in three pairs, by up to 13.51 ms. The worst repeat headphone buffer took longer in three pairs. The first display gap shortened in three pairs. Both waveform gains from the initial pairs reversed in the recheck. All 32 cues missed 16.67 ms.

All 32 loads restored the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer master matched 8,452,608 stereo frames with zero streaming faults.

Keep the current browser controls. The trace places the main wait in the graph update before layout. The cue deadline, the reported freeze and physical A10X response remain open. The local evidence in `TestBuilds/r1462` includes the trial patch, executable digests, trace, captures and replay logs.
