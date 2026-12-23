# R1467 · Compare dock scroll policy during browser dismissal

The partly open browser leaves 346 points for the control rail in the private replay. The rail needs 440 points for all buttons. Closing the browser increases the rail height to 692 points. The existing scroll setting changes when the controls fit.

The trial uses a size-based scroll bounce policy through the resize. It keeps the same control frames, scroll view and button actions. The fully expanded comparison starts with the taller rail already in place.

## Dock geometry

The offscreen Mac check put the compact viewport at its 94-point bottom offset. The trial and baseline showed the same pixels at the top and bottom. Both returned to zero after expansion and retained the same mounted scroll view. The full rail matched in standard and edge-aligned layouts.

The first synthetic wheel event moved neither compact viewport. The successful check positioned both AppKit clip views directly. This verifies the available scroll range, offset and pixels. Four focused Mac tests passed across nine cases. The iOS SDK parsed the changed source.

## Private mix comparison

The control uses R1466 source (`a36e3612`). Each run walked 448 catalogue steps. The mounted slider made one first load and three repeats while the peer played a four-second loop. The mounted headphone cue fell due 4 ms after selection. The replay kept the 512-frame buffer and 16.67 ms limit.

Times are in milliseconds. Each cell gives the control followed by the trial. Display gaps overlap selection to transport commit.

| Browser and order | First display gap | Worst repeat display gap | First full waveform | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, control first | 34.14 → 41.77 | 43.36 → 47.55 | 86.47 → 89.25 | 38.75 → 43.00 | 45.99 → 47.31 |
| Partly open, trial first | 40.58 → 43.83 | 46.86 → 49.57 | 92.73 → 91.98 | 41.32 → 41.74 | 48.54 → 48.03 |
| Expanded, control first | 20.57 → 29.46 | 31.90 → 27.65 | 70.97 → 81.17 | 27.56 → 30.92 | 34.34 → 29.37 |
| Expanded, trial first | 26.41 → 28.34 | 24.99 → 24.37 | 88.27 → 87.58 | 27.59 → 32.30 | 33.36 → 36.03 |
| Partly open recheck, control first | 41.52 → 50.54 | 49.11 → 43.72 | 93.27 → 95.44 | 46.52 → 50.88 | 54.11 → 47.87 |
| Partly open recheck, trial first | 30.55 → 43.23 | 46.81 → 44.91 | 81.76 → 94.59 | 31.35 → 41.45 | 51.92 → 48.78 |

The first display gap grew in all six pairs. The first headphone buffer took longer in all six pairs. In the partly open recheck, the first buffer took 4.36 and 10.11 ms longer. The slowest repeat buffer arrived sooner in both recheck pairs.

All 48 loads restored the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 12,593,152 stereo frames with zero streaming faults. Every cue reached the first available render block after native acceptance. All 48 early headphone buffers missed the deadline.

Keep the current dock scroll policy. The cue deadline, the reported freeze and physical A10X response remain open. Local evidence in `TestBuilds/r1467` includes the trial patch, executable digests, the viewport probes and replay logs.
