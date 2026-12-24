# R1549 · Stream Music fallback during PCM cache writes

R1548 separated fallback file access from catalogue writes. Its offline playback controller built whole-file PCM caches. This test enables streaming in the offline controller to measure the path that live playback uses. [R1548](r1548-fallback-music-file-access.md)

A verified Music fallback stream shared the PCM cache writer. This change gives fallback stream opens a separate serial worker. The worker still checks that the source matches the saved analysis before it opens the stream.

## Private Mac replay

Deck B loops the authorised 64-minute R1235 mix. Deck A loads the shorter recording from a temporary Music export. An independent model supplies the reference for the looping deck.

One test holds the PCM writer for up to 1.5 seconds. The other lets it write a whole PCM cache for the shorter recording at the same time as the load. The probe admits the writer explicitly to test this overlap. Each version runs twice in each condition.

Times start when the Music provider releases its export. Each range shows two runs.

| PCM writer condition | Asset ready before | Asset ready after | Deck Ready before | Deck Ready after |
| --- | ---: | ---: | ---: | ---: |
| Held writer | 1,659–1,664 ms | 157–171 ms | 1,670–1,673 ms | 168–181 ms |
| Whole-file write | 309–359 ms | 171–172 ms | 314–370 ms | 178–180 ms |

The deck reached Ready with the writer still held in both patched runs. During both actual writes, the patched runs opened the stream before the write ended. The writes took 174–191 ms before the change and 196 ms after it.

All eight runs opened a streamed asset and removed the temporary export. The looping deck matched 2,097,152 stereo frames across eight loop wraps.

A follow-up sought 16 seconds into the loaded recording after export cleanup. The next 262,144 stereo frames matched playback from the original file with zero stream faults. The logs also retain two attempts that used an invalid crossfader value in the probe.

## Focused checks

Five Mac Release tests passed across eleven cases. They cover managed and verified stream opens, whole-file cache writes, channel order after seeks and source-mismatch rejection. They also check fallback loads with held Music workers. The changed Swift file parsed with the iOS SDK.

The mounted direct Music replay used its usual offline cache path. Eight loads of the 64-minute mix restored all 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 2,119,168 stereo frames with zero stream faults. All eight early cue signals took 40.33–55.06 ms, above the 16.67 ms limit.

`TestBuilds/r1549` holds the source patch, executable digests, queue probe and replay logs. The repository check found the same ten historical broken links. The reported freeze, physical A10X acceptance and eight-hour set remain open.
