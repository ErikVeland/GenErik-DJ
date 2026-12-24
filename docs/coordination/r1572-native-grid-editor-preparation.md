# R1572 · Prepare missing Music grid events when the editor opens

A library reopen reused the saved beatgrid and key without reading the audio. A manual deck load then made a second request for the audio. The deck already had the source for playback. Magnetic grid preparation requested it again for transient events before the user opened the grid editor. Both [R1571 reopen runs](r1571-local-deep-analysis-save.md) recorded this extra request.

Manual loads and deck analysis now use the same rule as [Music recall](r1444-native-recall-grid-preparation.md). The deck can read saved events as soon as it loads. On a cache miss, the worker opens the source when the grid editor is open. The worker checks source identity and uses the playback work gate. Grid edits can use the existing guide while the events prepare.

The reopen test now waits for grid preparation before checking the number of source requests. It also checks that opening the editor prepares the events and that the next load reuses them. The Pass 1 log check includes the existing resume count.

## Verification

Two focused Mac Release tests passed across three cases. The iOS SDK parsed all three changed app files.

In the network-denied R1235 replay, both the manual load and recall opened the exact 64-minute mix with one playback source request. Each made zero cold grid preparation requests. The deck reached Ready with the saved grid, key and all 388,443 waveform bins.

Eight mounted loads restored the same waveform, 168 sections and eight cues. The playing deck matched 2,131,968 stereo frames with zero stream faults. All eight early headphone cues exceeded the 16.67 ms limit. The changed output buffers arrived in 30.80 to 55.10 ms.

`TestBuilds/r1572` retains the source patch, executable digest, settings and test logs. All eight source and fixture checksums matched after the replay. The reported freeze, physical A10X response and eight-hour set remain open.

## Browser evidence

The synchronous browser close took at most 0.158 ms across 32 mounted loads. The cue handler still entered late after the first host layout. [R1569 timing](r1569-mounted-streaming-replay.md)

Hiding the table delayed the first cue with held Music replies. Moving bitmap release delayed it with immediate replies. Keep those trials archived. Revisit either change when a trace identifies that work in the delayed interval. Check both first and repeat loads against the existing cue limit. [Table visibility](r1566-clipped-native-catalogue.md) · [Bitmap release](r1565-waveform-bitmap-retirement.md)
