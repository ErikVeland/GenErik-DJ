# R1464 · Draw the saved opening while the overview index rebuilds

The exact saved bins can stay in memory after their drawing index leaves the shared cache. R1457 waits for the full index before publishing those bins to the overview on a repeat Music load. The detail also read that empty overview preview while the index rebuilt. [R1457](r1457-repeat-music-overview.md)

The detail now reads the retained waveform for the same pending track. The cache checks the recording, sample rate, frame count, waveform reference and configuration. The detail uses the existing opening renderer and saved timing. The overview still waits for its complete index, and the incoming load still owns the waveform controls.

## Private mix after eviction

The Mac loaded the saved R1235 mix and retained its waveform in memory. The probe then removed the saved waveform file from its test copy and evicted the shared index. It held the next Music source reply for the repeat load. The pending detail drew the saved opening while the pending overview still had zero bins. Detail pixels matched exactly before and after the overview rebuilt.

The rebuilt overview used all 388,443 bins and matched all 1,024 reference ranges. The two offline renders around the rebuild matched 393,216 peer stereo frames. The mounted overview also kept its exact pixels after another eviction, and a fresh view rebuilt the full drawing.

Four focused Mac tests passed across five cases. They cover repeated loads, a replacement recording with the same Music revision, cancellation and waveform touch ownership. The iOS SDK parsed both changed source files.

## Mounted browser comparison

The comparison uses R1463 source (`a74adc81`). Each process walked 448 catalogue steps and loaded the private mix four times while the peer played its four-second loop. The cue fell due 4 ms after selection. The replay used 512-frame software buffers and the 16.67 ms limit.

Times are in milliseconds. Each cell gives baseline then trial. The display gap overlaps the interval from selection to transport commit. The full-waveform time ends when the loaded view mounts with all bins.

| Browser and order | First display gap | Worst repeat display gap | First full waveform | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, baseline first | 50.14 → 37.90 | 49.60 → 47.86 | 98.35 → 87.86 | 48.42 → 39.25 | 45.04 → 53.54 |
| Partly open, trial first | 41.89 → 40.64 | 35.16 → 43.35 | 92.58 → 89.93 | 48.74 → 49.48 | 32.62 → 44.45 |
| Partly open recheck, trial first | 49.07 → 42.18 | 41.71 → 45.52 | 95.38 → 92.92 | 51.58 → 46.45 | 41.30 → 42.75 |
| Partly open recheck, baseline first | 36.34 → 41.63 | 41.88 → 43.38 | 86.13 → 86.56 | 44.03 → 46.20 | 40.51 → 43.36 |
| Expanded, baseline first | 28.99 → 27.15 | 31.33 → 25.51 | 86.13 → 85.01 | 23.01 → 30.15 | 33.16 → 32.77 |
| Expanded, trial first | 25.22 → 29.81 | 28.51 → 33.11 | 77.35 → 82.06 | 32.41 → 26.72 | 27.84 → 33.13 |

The worst repeat headphone buffer took longer in all four partly open pairs. The increase fell to 1.45–2.85 ms in the recheck. The worst repeat native submission was 42.65 ms on baseline and 42.96 ms on trial. Each cue took effect by the first render block that started after native acceptance.

The expanded pairs gave mixed timing results. The slowest software render interval was 17.36 ms in one expanded baseline. The slowest trial interval was 13.31 ms. Each of the 48 loads kept the exact source, full waveform, 168 sections and eight cues. The peer matched 12,596,736 stereo frames with zero streaming faults. All 48 early headphone buffers missed the limit.

Keep the exact opening while the overview index rebuilds. Cue timing, the reported freeze and physical A10X response remain open. The local evidence in `TestBuilds/r1464` includes the source patch, executable digests, pixel comparison and timed replay logs.
