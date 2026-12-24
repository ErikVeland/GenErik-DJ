# R1607 · Keep the visible loop return in the waveform cache

[R1603](r1603-loop-return-waveform-strips.md) fits more exact waveform strips in the previous-height cache. The cache could still keep lookahead strips ahead of the strips needed where the loop returns. That forced the renderer to draw a temporary preview when the DJ closed the browser around the return.

The cache keeps its current order when the strips fit. If it reaches the limit, it checks whether the visible strips for the current playhead and loop return both fit. If they do, it keeps those strips first. If either view is incomplete, it keeps the original selection. The 8 MiB limit and the order of raster preparation stay the same.

## Private waveform replay

The probe uses the saved waveforms from 99 authorised recordings. It tests four positions per recording with a four-second loop and a 2.5-second viewport. The closed waveform is 1,004 × 259 points at 2× scale. Each case starts with the strips for both positions already drawn.

The original cache could reuse the exact closed-height view at both positions in 129 of 396 cases. The revised cache could do so in 179 cases. It preserved the original selection where the two views could not fit. All cases stayed within 8 MiB.

The restored views reused the same bitmap objects. In two of the newly covered cases, the Mac compositor compared the tail and return at three scroll offsets each. Every pixel matched across all 12 viewport captures.

Ten focused Mac Release tests passed, including the exact-fit and fallback cases. The iOS SDK parsed both changed application files.

## Mounted load timing

The mounted Load slider selects the authorised 64-minute R1235 mix with a four-second loop on the other deck. The partly open browser runs both orders with 100 ms held replies and immediate replies. The immediate condition runs twice in each order. The expanded browser runs once per reply mode in opposite orders.

The table shows the range of changes from the control. Negative values show an earlier event or a shorter gap. All values are milliseconds. The display interval covers selection through transport commit.

| Browser and Music reply | First changed Cue buffer | Slowest repeat changed Cue buffer | Longest repeat display interval | Slowest repeat full waveform |
| --- | ---: | ---: | ---: | ---: |
| Partly open, held | −25.90 to +3.03 | −7.25 to −4.79 | −9.56 to +3.35 | −1.05 to +5.90 |
| Partly open, immediate | −8.71 to +2.42 | −11.33 to +5.69 | −11.70 to +7.24 | −6.41 to +5.34 |
| Expanded, held | +3.75 | +0.87 | +2.81 | −2.31 |
| Expanded, immediate | −2.64 | +0.16 | +5.46 | +2.81 |

The first two immediate pairs delayed the slowest repeat Cue by 3.92 and 5.69 ms. In the rechecks it arrived 0.30 and 11.33 ms sooner. The worst partly open immediate Cue rose from 58.61 to 59.43 ms across all four pairs. Retain the exact waveform improvement. Cue timings remain mixed.

All 64 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 17,071,616 stereo frames with zero stream faults. All 1,537 checked headphone buffers matched after the fade. Every early Cue exceeded 16.67 ms.

`TestBuilds/r1607` holds the baseline and revised cache probes, source patches, binary digests, replay settings and logs. The reported freeze, physical A10X response and the eight-hour set remain open.
