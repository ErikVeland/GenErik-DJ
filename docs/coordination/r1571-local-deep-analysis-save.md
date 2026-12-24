# R1571 · Keep local deep-analysis saves off the Music registration queue

The normal library pass saved each local deep-analysis result as a full workspace. The same library actor also registers newly selected Music recordings.

Recovered waveforms already use the background save worker and track journal. [R1570](r1570-recovered-waveform-save.md)

The idle deep pass now uses that track save path with the playback work gate. The worker prepares the track update and any staged registrations. The library actor checks the current revision and work gate before committing. If a registration or edit advances the revision, the save reapplies the verified evidence to the current track. A full journal uses the existing background full-save path.

The app still validates full rhythm coverage and the audio identity. The save applies the existing grid and key rules. The app keeps loaded tracks protected. The work gate pauses optional saves when playback takes priority.

## Private library replay

The Mac probe used disposable copies of the 6,036-track R1456 library. It removed one saved deep result from each copy and retained the exact result for the save. The result covered 9,695,232 frames. The probe kept the waveform, marked the existing grid as manual and retained the current key as a correction. It opened the authorised R1235 peer before measuring the new Music registration and the deep save.

The registration request followed the save request by about 25 ms. One baseline ran between the two revised runs. The journal had room for the new result. All five runs reopened the complete rhythm result, all 21,985 waveform bins and the grid and key corrections. They also kept the new registration and its load event.

| Measure | Baseline | Revised |
| --- | ---: | ---: |
| Music registration | 2,069 to 2,180 ms | 18.65 to 22.18 ms |
| Deep-analysis save | 2,076 to 2,187 ms | 26.22 to 28.75 ms |

The deep save completed before the registration returned in all five runs. A separate held-save test accepted a registration, grid edit and load event before the prepared deep result could commit. The retry kept those changes. When playback took priority, the actor discarded the pending save and retained the load event. A retry after playback saved the exact result.

## Verification

Four Mac Release core tests passed across ten cases. The library matching test passed through battery and power changes. The iOS SDK parsed both changed Swift files.

The broader library-reopen test reported the same two failures on the frozen baseline and revised build. Its log check expects the older summary without the resume count. It also reports one preparation request after loading the reopened track, whose test expects zero. The earlier reopen check in the same test passed.

The network-denied waveform and arrangement checks passed. Eight mounted R1235 loads each restored 388,443 bins, 168 sections and eight cues. The playing deck matched 2,131,968 stereo frames with zero stream faults. All eight cues exceeded the 16.67 ms limit.

`TestBuilds/r1571` retains the source patch, binary digests, timed probes and both library-reopen logs. The original library and all 167 waveform files matched their digests after the tests. The reported freeze, physical A10X response and eight-hour set remain open.
