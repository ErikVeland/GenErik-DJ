# R1466 · Keep the mounted overview visible on repeat loads

The pending overview can blank after the shared cache evicts its drawing index. The mounted view can still hold that exact index. [R1463](r1463-ready-waveform-index.md) · [R1465](r1465-waveform-after-source-open.md)

The view now uses the retained bins and a matching ready index during the repeat load. The existing worker still prepares the shared index. A fresh view waits for the exact index before it draws the saved overview.

## Offscreen check with the private mix

The Mac loaded the R1235 mix and mounted its overview with all 388,443 bins. It took the deck to Ready, evicted the shared index and started a repeat load. The probe held the Music reply and stopped the index rebuild in the test copy.

The R1465 pending view went blank. The revised mounted view kept every pixel from the full pending overview. A fresh view drew the same empty overview as R1465. The shared index stayed absent, and waveform gestures still waited for the pending load.

The normal rebuild matched all 1,024 reference ranges. The accepted deck kept the saved waveform and timing at frame zero. The peer loop matched 786,432 stereo frames across the four checks.

Seven focused Mac tests passed across ten cases. The new render test checks an empty cache and a cache with an index for another recording. The fresh view draws when the exact index becomes available. The iOS SDK parsed the changed source.

## Timed browser loads

The comparison uses R1465 source (`64a38d5a`) as the control. Each process walked 448 catalogue steps. The mounted slider loaded the mix once and repeated the load three times with a four-second loop on the peer. The cue fell due 4 ms after selection. The replay kept the 512-frame buffer and the 16.67 ms limit.

Times are in milliseconds. Each cell shows the control followed by the trial. Display gaps overlap the interval from selection to transport commit.

| Browser and order | First display gap | Worst repeat display gap | First full waveform | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, control first | 47.54 → 48.12 | 41.98 → 52.31 | 100.86 → 98.47 | 54.72 → 52.18 | 45.39 → 54.47 |
| Partly open, trial first | 35.85 → 36.84 | 46.00 → 48.12 | 88.17 → 86.78 | 39.18 → 36.41 | 48.95 → 52.62 |
| Expanded, control first | 25.88 → 24.20 | 33.63 → 26.16 | 78.17 → 75.24 | 31.54 → 28.30 | 43.63 → 31.69 |
| Expanded, trial first | 26.14 → 33.00 | 31.14 → 32.15 | 84.20 → 80.65 | 35.32 → 27.61 | 32.68 → 41.42 |
| Partly open recheck, trial first | 47.21 → 45.71 | 43.38 → 43.83 | 98.93 → 96.04 | 54.12 → 52.56 | 43.35 → 45.11 |
| Expanded recheck, control first | 33.88 → 27.25 | 25.80 → 31.41 | 81.23 → 82.82 | 35.76 → 30.63 | 28.29 → 52.91 |

The first headphone buffer finished sooner in all six pairs. The worst partly open repeat took longer in all three pairs. The difference fell to 1.76 ms in the recheck.

In the expanded recheck, native acceptance for the slowest audible cue took 22.32 ms. The next render finished at 30.82 ms. The audible threshold occurred at the same output frame as the slow expanded repeat in R1465. Every cue reached the first available render block.

All 48 loads restored the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 12,537,344 stereo frames with zero streaming faults. All 48 early headphone buffers missed the limit.

Keep the mounted overview through cache eviction. Repeat display and cue timing, the reported freeze and physical A10X response remain open. Local evidence in `TestBuilds/r1466` includes the source patches, executable digests and replay logs.
