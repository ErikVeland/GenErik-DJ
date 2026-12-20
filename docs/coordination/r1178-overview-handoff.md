# R1178 · Keep the waveform visible at playback handoff

The overview used two views for the preview and the playable track. SwiftUI discarded the first view at the handoff. It also replaced the whole overview for each load. Both actions could redraw the same waveform and discard its prepared index.

One view now draws the waveform. A change to the audio, decoded range or section colours still updates it. Each load gets separate touch controls and markers. A held contact cannot move the next track.

## Compare the same prepared mix

The Mac loaded [the prepared 64-minute mix](r1177-prepared-mix.md) while the other deck played a four-second loop. Each run used the same saved library and local playback file. The test scheduled a headphone cue on the other deck at 4, 12, 20 or 28 ms after selection.

Each column covers 32 loads. The second pair ran in reverse order. The saved ID route used the Music row for its first load. The first highlighted control already had the full waveform at commit. The other three first loads showed 50 opening bins. All repeats showed 388,443 bins.

| Milliseconds | Highlighted before | Highlighted after | Saved before | Saved after |
| --- | ---: | ---: | ---: | ---: |
| Worst pending mount | 8 | 8 | 7 | 7 |
| Worst opening return | 17 | 17 | 15 | 14 |
| Median selection to transport request | 32 | 25 | 30.5 | 23 |
| Median commit | 53.51 | 42.38 | 50.15 | 38.08 |
| Worst commit | 58.52 | 44.82 | 57.90 | 42.98 |
| Worst main queue gap through writes | 21.14 | 17.83 | 21.36 | 17.07 |
| Worst cue to handler | 15.21 | 12.78 | 16.16 | 11.54 |
| Worst cue to SwiftUI | 23.19 | 18.38 | 21.89 | 18.31 |

The largest gain came at 20 ms. The worst SwiftUI response fell from 23.19 to 13.77 ms for the highlighted row. It fell from 21.83 to 12.23 ms for the saved ID.

Some waits increased. At 4 ms the worst saved response rose from 15.41 to 18.31 ms. At 12 ms the median saved response rose from 9.70 to 13.45 ms. The worst saved gap during the write check rose from 13.44 to 17.07 ms.

Separate 18-second profiles found 498 samples in waveform drawing among 8,284 main thread samples before the change. The second profile found 128 among 8,118. These counts include calls within the drawing function. The timing runs excluded the profiler.

## Repeat the load

Another 100 loads per route retained 168 sections and eight usable cues each. All 200 cue changes reached SwiftUI before commit. The worst cue response took 18.10 ms. The longest queue gap took 19.87 ms.

The slowest pending mount took 8 ms. The slowest opening returned in 17 ms. The slowest commit took 48.79 ms.

Two more runs used new registrations and repeated loads of two copies of the same recording. Of 64 cue changes, 60 reached SwiftUI before commit. The other four were due at 28 ms. Their responses took 8.45 to 11.55 ms. The longest queue gap took 18.51 ms.

Each opening matched. The other deck kept its loop. The offline renderer reported no missing frames, read misses or I/O errors. All runs released their stream buffers.

These are Mac queue and SwiftUI measurements. Check different recordings next. Verify physical touches, both displays and continuous audio on the A10X after the hold. The 13-second stall remains unexplained.

## Evidence

The controls used `66bc230b4`. The change used the same source with `TestBuilds/r1178/stable.patch`. Twelve focused tests passed. See `stable.log`, `comparison.txt`, `extended.txt` and `standard.txt`.

The separate profiles are in `profile.txt` and `newprofile.txt`. The second profile used `tabletDetailPhasesSample2.log`. The first run of the changed code finished before sampling.
