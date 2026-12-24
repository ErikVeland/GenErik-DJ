# R1637 · Compare a single native load publication

The native load publishes the preparing flag and selected Music item through separate per-deck values. The [R1628 profile](r1628-pre-dismissal-graph.md) captured a synchronous SwiftUI graph flush during the preparing notification, before dismissal starts.

The candidate publishes the item and native load protection through one per-deck value. A load with an unresolved Music item still protects its deck. Playback preparation retains its own protection through transport handoff.

## Mounted R1235 comparison

The control executable uses `9ccf8b05`. Its application and replay source match `adeb5129`. Each Mac Release run loads the authorised 64-minute mix four times while the peer plays its four-second loop. The partly open and expanded playlists run in both orders. Music holds each reply for 100 ms. The mounted gesture, scheduled Cue and 512-frame render match the [R1636 baseline](r1636-repeated-load-baseline.md).

The table gives the candidate minus the control in milliseconds. Each pair of values shows the first load and the slowest repeat for that measure.

| Browser and order | Dismissal start | Main CPU to pending mount | First changed Cue buffer | Longest display gap | Full waveform | Transport commit |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Partly open, control first | −0.07 / −0.13 | −2.04 / +1.74 | −5.69 / +4.60 | −2.52 / +8.55 | −1.46 / +1.10 | +2.87 / +2.06 |
| Partly open, candidate first | −1.12 / +0.16 | −11.25 / −0.42 | −15.63 / −2.50 | −15.66 / +5.59 | −1.39 / −0.60 | −2.14 / +8.57 |
| Expanded, control first | +0.82 / +0.01 | +3.64 / −1.23 | +7.77 / −5.55 | +7.27 / −0.13 | +11.17 / +1.70 | +10.91 / +11.12 |
| Expanded, candidate first | −1.10 / +0.27 | −5.03 / +4.53 | −13.67 / +13.71 | −4.30 / +10.75 | −0.10 / +0.70 | +1.28 / +2.11 |

The first partly open Cue changed 5.69–15.63 ms sooner. The longest display gap on partly open repeats grew by 5.59–8.55 ms. The slowest repeat transport commit arrived 2.06–11.12 ms later in all four comparisons. The first partly open gain came mostly after dismissal started. Moving to one publication changed the first dismissal start by at most 1.12 ms.

Archive the candidate. The repeat display and transport results outweigh the first partly open gain. Keep the measurements before and after dismissal when assessing the next change. The [scheduled transaction](r1636-repeated-load-baseline.md#which-transaction-runs-before-layout) still needs attribution to work that can be removed.

## Verification

Forty-eight focused Mac tests passed. They cover deck protection, pending selections, queued Play, cancellation and load ownership. Both loading-ring render checks passed. The iOS SDK parsed the changed application files.

All 32 mounted loads recovered 388,443 visible waveform bins, 168 sections and eight cues. The peer matched 8,498,688 stereo frames with zero stream faults. All 769 headphone buffers checked after the fade matched. The first changed Cue buffer took 23.08–56.69 ms against the 16.67 ms limit.

Two separate queued Play loads reached the headphone bus. The independent peer matched another 54,784 master frames. These loads check playback behaviour with the candidate.

`TestBuilds/r1637` holds the patch, binary digests, settings and logs. The reported freeze, physical A10X response and eight-hour set remain open.
