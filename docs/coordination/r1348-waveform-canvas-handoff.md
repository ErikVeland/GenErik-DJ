# R1348 Measure the first waveform Canvas draws

Earlier checks recorded when the loaded waveform receives data and which index a draw uses. This replay puts both on the same clock. [View markers](r1343-waveform-handoff.md) and [index checks](r1325-waveform-index-handoff.md)

## Mac verification

The temporary probe records the start and end of each Canvas draw for the loading deck. It includes the load owner, surface, input bin count and index bin count. The probe also records whether the draw uses band data. It records draws from an earlier load separately.

The Mac walks 448 catalogue steps before it loads the 64-minute mix. Each process runs one first load and three repeats. The peer deck plays its four-second loop throughout. The expanded browser uses a highlighted song. With the browser closed, the replay uses a direct Music command. Music replies immediately or waits 100 ms.

The timestamps use the Mac process uptime clock. They end when the Canvas drawing closure returns. Physical display presentation requires a separate device measurement.

## First loads

Each time starts at selection. The table records the first non-empty pending detail and the first draw with the full-length index.

| Route and Music reply | Pending detail | Full-index overview | Full-index detail | Transport commit |
| --- | ---: | ---: | ---: | ---: |
| Expanded, immediate | 32.05 to 32.61 ms | 73.31 to 74.21 ms | 72.99 to 73.88 ms | 79.49 to 87.06 ms |
| Closed, immediate | 29.79 ms | 79.54 ms | 79.21 ms | 87.84 ms |
| Expanded, held | 37.64 ms | 42.16 ms | 133.93 ms | 148.29 ms |
| Closed, held | 38.25 ms | 43.56 ms | 143.18 ms | 157.42 ms |

With immediate replies, the worker finished the opening preview about 2 to 7 ms after selection. The main actor accepted it about 26 to 28 ms after selection. In all five measured first loads, the first pending detail drew 2.44 to 11.56 ms after the first queue callback. Both held-reply runs drew the full pending overview at least 57 ms before Music replied.

The three immediate first loaded detail draws used 50 or 128 bins. Both held-reply first detail draws used the full-length index. The first full-index detail drew 0.64 to 6.04 ms after the full bins reached the view. Both surfaces drew the full index before transport commit in every measured first load.

## Repeats and audio

All 15 measured repeat loads used the full index on the first loaded detail draw. The probe recorded no new overview draw during those repeats. All 229 recorded draws ran on the main thread. The longest drawing closure took 0.91 ms. That timing covers the closure and excludes later graphics work.

Two comparisons ran the same executable with and without the probe. They used the expanded browser and immediate reply, with the run order reversed. The probe runs had first callbacks 1.23 and 1.72 ms later. The first changed headphone buffer exceeded 16.67 ms in all 28 loads.

All 28 loads kept the exact opening, 388,443 bins, 168 sections and eight cues. The stereo master matched 6,855,680 peer frames. The stream reported zero read misses, missing frames and I/O errors. Three focused Mac tests passed across seven cases. The iOS SDK syntax check passed. The repository check reported the same ten historical broken links.

The first-load delay starts before the first non-empty pending draw. The worker can have the opening ready while the main actor still processes the selection. Keep that interval in the next comparison. The reported freeze, physical touch and display response and eight-hour A10X acceptance remain open.

`TestBuilds/r1348` holds the temporary probe patches, executable and fixture digests, timing logs and replay checks. This change records the measurements. Restore the probe from the saved patches to repeat the capture.
