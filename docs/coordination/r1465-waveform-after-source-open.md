# R1465 · Keep the saved waveform when Music opens the source

[R1464](r1464-retained-opening-waveform.md) lets the detail use the saved bins while the full overview index rebuilds. If Music opens the same recording during that wait, the decoder can publish its short preview. This discards the saved detail and fills the pending overview with the short preview.

When the opened recording matches, keep the saved detail if its bins are available. The overview still waits for the full index. A missing saved waveform can still use the decoder preview. A different recording still discards the earlier preview.

## Reproduce the handoff

The Mac loaded the private R1235 mix and evicted its drawing index. It retained the saved waveform in memory and held the Music reply. The probe applied the actual decoder opening before the overview worker could publish. The baseline switched from 388,443 saved bins to 50 decoded bins. The detail pixels changed and the overview received the 50 opening bins.

The fix kept the exact detail pixels and zero overview bins at that point. Waveform input still waited for the incoming load. Seven focused Mac tests passed across 17 cases. They cover the missing-file fallback, source replacement, browser resize and touch ownership. The iOS SDK parsed the changed file.

After the rebuild, the overview matched all 1,024 reference ranges. The mix reached the ready state at frame zero with the saved timing and waveform. The final offscreen replay matched 589,824 peer stereo frames across source opening, index rebuild and transport acceptance.

An earlier offscreen trial differed by one stereo frame at a loop boundary. The archived R1464 probe also failed its peer comparison on this Mac. The cause remains open. One repeated capture of the original waveform inputs varied by one colour step in 385 channels. The rebuilt waveform matched that repeat capture exactly.

## Mounted Load slider comparison

The comparison uses R1464 source (`85107001`) as the control. Each process walked 448 catalogue steps, then loaded the mix once and repeated the load three times. The mounted headphone cue fell due 4 ms after selection. The replay kept the 512-frame buffer and the 16.67 ms limit.

Times are in milliseconds. Each cell gives the control followed by the trial. The display gaps overlap the interval from selection to transport commit.

| Browser and order | First display gap | Worst repeat display gap | First full waveform | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, control first | 40.52 → 27.85 | 43.50 → 54.66 | 94.21 → 77.07 | 50.27 → 33.87 | 49.08 → 53.12 |
| Partly open, trial first | 39.94 → 34.30 | 43.39 → 52.28 | 87.39 → 84.71 | 41.87 → 36.34 | 50.10 → 46.37 |
| Partly open recheck, control first | 41.70 → 39.04 | 46.24 → 47.83 | 85.32 → 85.13 | 33.42 → 37.07 | 47.84 → 51.62 |
| Partly open recheck, trial first | 40.55 → 40.39 | 46.76 → 39.89 | 90.24 → 90.98 | 39.83 → 42.83 | 49.28 → 41.87 |
| Expanded, control first | 28.83 → 25.39 | 26.73 → 30.24 | 92.38 → 82.09 | 29.86 → 23.05 | 33.41 → 49.01 |
| Expanded, trial first | 30.36 → 24.95 | 30.75 → 29.18 | 84.81 → 72.55 | 30.26 → 28.07 | 32.09 → 34.27 |

The first display gap shortened in all six pairs. The worst partly open repeat gap grew by 8.89 and 11.16 ms in the first pairs. In the recheck, it grew 1.59 ms in one pair and shortened 6.87 ms in the other. The expanded control-first trial reached native cue acceptance at 22.84 ms on its slowest audible repeat. Its first changed headphone buffer completed at 49.01 ms.

All 48 mounted loads restored the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 12,583,424 stereo frames with zero streaming faults. Every cue applied by the first render block that started after native acceptance. All 48 early headphone buffers missed the limit.

## Combine with the updated browser handoff

GitHub main advanced to `99c3fe6d` during the comparison. Its browser update keeps the pending deck visible until the transport task starts. The first run failed two cases that expected the loaded deck to appear before that task.

The test now holds the waveform read. It still checks the opening, source identity and cache state at the decoded transport checkpoint. All eight focused tests passed across 19 cases after the update. They include the expanded-browser load with held transport.

The combined offscreen replay repeated the exact source-opening result and the 589,824-frame peer comparison. All eight mounted loads from both browser heights restored the full preparation. The peer audio matched 2,091,008 stereo frames with zero streaming faults. All eight early headphone buffers missed 16.67 ms.

Keep the matching saved waveform through source opening. Early cue timing, repeat display gaps, the reported freeze and physical A10X response remain open. Local evidence in `TestBuilds/r1465` includes source patches, executable digests, the failed probes and the timed replay logs.
