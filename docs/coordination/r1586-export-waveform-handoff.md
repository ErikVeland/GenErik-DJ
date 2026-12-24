# R1586 · Archive two saved waveform handoff trials

[R1585](r1585-exact-export-waveform-reuse.md) reads the complete saved waveform as part of an exact Music export match. The load linked the recording to the new Music entry and left the deck to read the same waveform again. In the first mounted control, the full waveform mounted 41.63 ms after deck presentation and 8.57 ms after transport commit.

Both trials carried the saved waveform from the export worker into the deck. The deck checked the track ID, audio identity and waveform revision before it used the bins.

## Presentation trial

The first trial admitted the saved bins when the deck appeared. Both run orders and both rechecks used a new Music entry for the same authorised 64-minute mix.

| Run order | Time to full waveform | Time to transport commit |
| --- | ---: | ---: |
| Control first | 20.88 ms sooner | 6.54 ms later |
| Trial first | 23.40 ms sooner | 3.77 ms later |
| Control first, recheck | 21.92 ms sooner | 5.59 ms later |
| Trial first, recheck | 31.25 ms sooner | 1.34 ms later |

These times start at deck presentation. The earlier waveform mounted before transport accepted the source in every trial. We archived this trial because it delayed transport commit in all four comparisons.

## Handoff after transport acceptance

The second trial kept the verified bins in memory while transport opened. The deck used the bins after transport accepted the load and the app submitted any queued Play command. It read the saved file when the load had no matching bins in memory.

| Run order | Time to full waveform | Time to transport commit | Commit to full waveform |
| --- | ---: | ---: | ---: |
| Control first | 0.60 ms later | 2.13 ms later | 1.53 ms sooner |
| Trial first | 9.20 ms sooner | 1.06 ms sooner | 8.15 ms sooner |
| Control first, recheck | 15.60 ms later | 17.02 ms later | 1.43 ms sooner |
| Trial first, recheck | 3.27 ms sooner | 1.61 ms later | 4.87 ms sooner |

The waveform arrived sooner after transport commit in all four pairs. From deck presentation, the full waveform arrived later in two pairs and transport committed later in three. We archived this trial and kept the R1585 handoff on `main`.

The unmatched export took 3.45 seconds from export release to Ready on the control and 3.48 seconds on the trial. Across the ten export runs, all 388,437 saved bins matched the R1585 recording and the playing deck matched 2,621,440 stereo frames.

## Verification

Six Mac Release tests passed across 12 cases. They cover a normal load, cancellation after transport accepts the load and rejection of an inexact waveform match. If the deck still presents the accepted recording after cancellation, it keeps the matching waveform. The iOS SDK parsed the changed source. The first build of this revision stopped before testing so the cancellation case could be added.

Eight separate mounted loads restored all 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 2,149,888 stereo frames. The first changed headphone buffers took 24.41 to 60.07 ms. All eight missed the 16.67 ms limit.

## What to carry forward

- Keep the browser dismissal and layout as the baseline. The synchronous close took at most 0.126 ms. The next SwiftUI graph update took most of the time before layout. Identify the work that triggers that update before changing the view hierarchy or animation again. [Cue wait profile](r1581-cue-before-source.md)
- Judge the first load separately from repeats. Hiding the clipped catalogue improved repeat cues and delayed the first held-reply cue in every pair. Returning the knob with a scoped spring increased layout work in every pair. [Catalogue trial](r1566-clipped-native-catalogue.md), [Load spring trial](r1580-scoped-load-knob-spring.md)
- Reuse work that the app has already verified. Keep transport commit and the first audible cue in the comparison when a change moves waveform work between stages. Check that the waveform and playing deck stay exact. [Saved waveform reuse](r1585-exact-export-waveform-reuse.md)

The local evidence stays in `TestBuilds/r1586`. The original freeze, physical A10X response and eight-hour set remain open.
