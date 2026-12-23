# R1434 · Reuse the track availability read in deck layout

The [R1433 profile](r1433-selection-phase-profile.md) found eight sampled stacks where a side-panel handle read the deck's track during selection. The trial reuses one availability read for the initial deck geometry and both side handles. Each handle uses that value for presentation identity, opacity, hit testing and accessibility. The waveform and loaded track keep their existing observation sources.

## Replay

Each Mac process walks 448 catalogue steps before loading the private 64-minute R1235 mix. It runs one first load and three repeats beside the four-second peer loop. The Music reply is immediate. The headphone cue falls due 4 ms after selection. The existing 512-frame buffer and 16.67 ms headphone limit apply.

Five baseline and trial pairs alternate run order within each browser state. The table lists the slowest result in each group. Callback and full waveform times start at selection. Headphone buffer times start at the cue deadline.

| Browser | First callback | Repeat callback | First full waveform | First headphone buffer | Repeat headphone buffer | Late buffers |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Partly open | 40.70 → 41.48 ms | 47.92 → 45.26 ms | 81.30 → 82.09 ms | 39.91 → 45.55 ms | 55.09 → 48.74 ms | 12/12 → 12/12 |
| Closed | 30.55 → 28.14 ms | 27.99 → 28.35 ms | 79.33 → 75.58 ms | 31.40 → 30.38 ms | 27.94 → 29.51 ms | 8/8 → 8/8 |

The first partly open pair reached layout 5.06 ms sooner. The next two pairs took 2.31 ms longer and 0.33 ms less. The headphone buffer finished later in both of those pairs. In the second closed pair, the first full waveform took 7.52 ms longer and the first headphone buffer took 6.53 ms longer.

All 40 loads kept the exact file opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 9,596,928 stereo frames. Streaming reported zero read misses, missing frames and I/O errors. The longest software render gap was 13.31 ms on the baseline and 16.27 ms on the trial.

## Render checks

Eleven trial cases passed for empty deck geometry, pending hotcue height and browser resize during a Music load. Seven render cases passed on each build. They cover browser dismissal, empty and loaded decks, pending headers and compact controls. Of 30 render pairs, 25 matched byte for byte. Five hosted captures differed by at most two 8-bit channel steps.

Vision failed in the initial trial check. Local space ran out in the first paired render attempt. The successful retry used T5 scratch space after four archived R1352 traces moved to the T5. Their original workspace paths link to the verified copies. The iOS SDK parsed the trial Swift file. The repository check reported the same ten historical broken links.

## Decision

Keep the current track reads. The trial shortened the slowest partly open repeats. It lengthened the first headphone response in three of five pairs and missed the same cue deadlines. Measure the graph updates by deck to locate the remaining cost before host layout. The reported freeze, physical touch and audible playback on the A10X remain open.

`TestBuilds/r1434` holds the patch against `13408189`, source and binary references, fixture digests, settings, render captures and raw logs.
