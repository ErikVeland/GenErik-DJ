# R1596 · Release completed arrangement writers

A section edit kept a file writer for the recording until the app quit. Every edit to a different recording added another idle writer and its dispatch queue. The preference flush visited those idle writers again.

The writer now leaves the list when its queue drains. The active writer still combines pending edits and writes the latest snapshot atomically. A later edit starts a new writer for the same file. The same rule covers edits to a retained recording after Music replaces the library entry.

## Replay

The offline Mac replay uses 99 saved arrangements from the private crate. It edits one section in each recording and saves a second edit to the first recording. While it saves, the other deck plays an authorised four-second loop. The baseline retained all 99 writers after reopening all 100 edits.

The revised replay used one writer at a time and kept zero after the flush. Both runs reopened identical arrangement data for all 100 edits. They kept the manual cue and saved preparation. The playing deck matched 203,776 stereo frames across one loop wrap in each run.

## Verification

Four focused Mac Release tests passed across five cases. The writer saves the latest queued edit and reports a failed write. The queue drains even if a waiter cancels. The original recording keeps its edits after Music replaces the library entry. The iOS SDK parsed both changed source files. The repository check reported the same ten broken historical links.

Eight mounted R1235 loads restored all 388,443 waveform bins, 168 sections and eight cues per load. The playing deck matched 2,139,648 stereo frames with zero stream faults. Early headphone cue responses took 33.98 to 53.12 ms. All eight exceeded the 16.67 ms limit.

`TestBuilds/r1596` retains the source patch, executable digests and both network-denied replay logs.

Physical A10X testing, the reported load freeze and the eight-hour set remain open.
