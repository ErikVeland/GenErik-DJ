# R1672 · Keep a completed arrangement read through a waveform restart

A waveform update can cancel the deck view task while its saved-arrangement file read is running. The previous code removed the read from the deck as soon as the cancelled task received the result. When the replacement view task started after that point, it read the arrangement again.

The candidate retains the completed local result when it matches the same load, audio identity and arrangement context. The replacement task consumes it through the existing restore path. Misses can retry. The load and context checks still prevent reuse after a replacement track or grid change. Shutdown clears the retained reads.

## Focused regression

The test cancels the first view task while the background file worker is held. It releases the worker and waits for that task to finish before it starts the replacement. The original source recorded two reads. The same test checks that the cancelled task leaves the manual cue in place and waits for the replacement task to restore the sections.

All six restart cases passed with the fix. The completed read case used one read. The miss, replacement load and changed grid cases each read again. The saved-cue check also passed with the library queue held. Both changed app files passed the iOS syntax check.

The [long-hold replay](r1671-alternating-pending-waveforms.md) had previously found a gap between transport commit and arrangement restore. This regression reproduces duplicate work in the restore path under a controlled task restart.

## Mounted Load checks

The comparison uses the same two prepared recordings and a sample-exact four-second loop on the peer deck. It runs the partly open browser with an immediate Music reply and the expanded browser with a 100 ms hold. Each condition runs both build orders. Each run makes one first load and three returns to each recording. Cue uses the same 4 ms offset and 16.67 ms response limit with 512-frame blocks.

The Mac Release control matches `a946f1cc`. The comparison uses the same mounted playlist, load slider and exact preparation checks for both builds.

All 64 ordinary loads restored the selected recording's waveform, grid, sections and cues. The peer matched 10,481,664 stereo frames with zero stream faults. All 1,650 checked headphone buffers matched after the fade. All 64 early Cue responses exceeded the limit. The 32 held loads showed the complete pending waveform before the source reply.

The table gives the candidate time minus the control time in milliseconds. Each cell shows the slower first load and the slowest repeat across the two recordings.

| Browser and order | Cue | Full waveform | Transport commit | Longest main-queue gap through commit | Longest main-queue gap from commit through writes |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, control first | +3.81 / −4.69 | −0.11 / −9.29 | −0.41 / −9.62 | +7.57 / −6.80 | +0.26 / −1.51 |
| Partly open, candidate first | −3.12 / +1.04 | −6.55 / −8.17 | −11.72 / −11.99 | −3.16 / −4.97 | −4.19 / +2.90 |
| Expanded, control first | +15.08 / −3.38 | +1.08 / +0.66 | +2.63 / +4.06 | +6.06 / −5.90 | −3.63 / +1.07 |
| Expanded, candidate first | +2.49 / −3.40 | −5.35 / −103.81 | −17.70 / −162.08 | −2.63 / −52.35 | −1.93 / −36.23 |

A single expanded control return took 225.75 ms to show the full waveform and 303.74 ms to commit. It accounts for the large worst-repeat differences in that pair. For both recordings, the first expanded Cue took longer in both orders. In the held runs Cue changed before the Music reply, earlier than the arrangement restore. The comparisons leave the cause of the Cue difference unverified.

Keep the current Load path. The candidate removes the duplicate read in the focused restart test. It leaves the early Cue gate open and the mounted comparison gives mixed timings. Retain the patch and regression for a measured handoff change.

## Long Music hold

The candidate's two 13.25-second holds matched both pending waveforms and found the saved sections and cues at the first Ready check. The peer matched 2,206,208 stereo frames with zero stream faults. With Cue scheduled at 500 ms, both responses met 16.67 ms. The cause of the two earlier late restores in [R1671](r1671-alternating-pending-waveforms.md) remains open. The reported device freeze still needs a matching trace.

`TestBuilds/r1672` retains the focused baseline failure, candidate patch, build and replay receipts, timing report and digests. These are Mac checks with private local files. Physical touch, frame pacing and the eight-hour set remain open.
