# R1350 Read the saved waveform for a highlighted mix

In the immediate first-load replays, the decoder had the opening ready while the main actor still processed selection. The first pending draw showed either an empty overview or a short opening. This trial prepares the exact stored waveform while the DJ has the track highlighted. [First waveform draws](r1348-waveform-canvas-handoff.md)

## Trial

After 150 ms on one downloaded mix, read its saved waveform on the existing background queue. The read validates the saved source and waveform. The normal load path still handles missing or corrupt files. Hold at most one speculative waveform for the highlighted item.

Changing the highlight or closing the browser without loading cancels the speculative read. A matching load takes the completed preview or the read already in progress. The load still opens the audio independently. A replacement selection keeps its current metadata and accepts only waveform bins that match the prepared track.

The Mac replay uses the private 64-minute mix, the same catalogue walk and the four-second peer loop. Both paths use the same highlight interval and cue deadline. The recorded draw distinguishes a short opening from the full-length index.

## First loads

The expanded-browser pairs ran immediate and 100 ms held Music replies in both orders. The trial used the saved preview in all four first loads. The repeats used the existing deck cache. The closed-browser pair used the regular load path in both modes.

| Expanded-browser pair | Full overview (ms) | First callback (ms) | First changed headphone buffer (ms) |
| --- | ---: | ---: | ---: |
| Immediate, trial first | 71.85 to 23.67 | 25.38 to 31.94 | 28.51 to 35.18 |
| Immediate, control first | 69.44 to 22.79 | 24.29 to 30.63 | 24.42 to 28.01 |
| Held, control first | 43.52 to 19.37 | 26.69 to 26.78 | 24.62 to 25.53 |
| Held, trial first | 45.82 to 21.41 | 28.26 to 29.41 | 31.47 to 27.98 |

The table gives control to trial times. The full overview drew earlier in all four pairs. It drew before the first queue callback in each trial. The callback took longer in all four pairs. The two immediate trial callbacks took 6.34 and 6.56 ms longer. The first headphone buffer took longer in three pairs.

## Decision

Set aside immediate publication. The prepared waveform allows an earlier draw. Keep the read and publication timings separate in a later comparison that moves the draw outside the first queue interval.

All 40 loads exceeded the 16.67 ms headphone deadline. All preserved the exact opening, 388,443 bins, 168 sections and eight cues. The stereo master matched 9,706,496 peer frames. The stream reported zero read misses, missing frames and I/O errors.

Three focused tests passed across seven cases. They checked preview reuse with the source held, highlight replacement, load cancellation and waveform ownership. The iOS SDK syntax check passed. The reported freeze, physical A10X response and eight-hour set remain open.

`TestBuilds/r1350` holds the trial patches, executable and fixture digests, timing logs and replay checks. The repository check reported the same ten historical broken links.
