# R1570 · Prepare recovered waveform saves off the Music registration queue

[R1567](r1567-waveform-export-recovery.md) recovered saved waveform bins from exact local Music exports. Its repair saved the full workspace on the library actor. That actor also registers newly selected Music recordings.

Recovery now uses the save path from [R1524](r1524-waveform-save-worker.md). A background worker prepares the exact waveform and the journal update. A full save uses the same worker when the journal cannot hold the update. The library actor checks the revision before it commits. A newer edit or registration triggers a retry with the latest track. An independent workspace or journal change rejects the stale save.

The repair still checks the saved audio identity, waveform configuration, full coverage and Music registration. The saved waveform data can be ready before the library commits its reference. It uses the same recording and waveform configuration as the existing file.

## Private library replay

The Mac probe copied the 6,036-track R1456 library and its waveform files. It rebuilt 21,985 bins from the authorised exact Music export and verified them against the saved waveform. It removed the copied waveform before starting recovery. The probe opened the authorised R1235 peer before it measured registration and recovery.

The registration request followed the save request by 22 to 26 ms. The copied library had room in the journal for the repair. The third baseline ran between the two candidate runs. All five runs reopened the repaired waveform, the new registration and the playback event. The saved grid, key, deep rhythm and track preparation matched the originals.

| Measure | Baseline | Revised |
| --- | ---: | ---: |
| Time to register the selected Music recording | 2,225 to 2,306 ms | 15.46 to 19.76 ms |
| Time to save the recovered waveform | 2,236 to 2,310 ms | 22.54 to 25.93 ms |

The actor completed the repair before it returned the registration in all five runs. The smaller save reduced the registration wait. A separate test holds the prepared repair before commit. The actor accepts a new registration, a grid edit and a playback event while the repair waits. The repaired waveform and all concurrent changes reopen together.

## Verification

Three Mac Release core tests passed across nine cases. They check concurrent writes, stale source rejection, new workspaces and the full-save path when the journal fills. The iOS SDK parsed the changed Swift source.

The network-denied library tests recovered the same 21,985 waveform bins, 17 sections and eight cues. The mounted R1235 replay made eight loads with immediate or held Music replies. It restored 388,443 bins, 168 sections and eight cues per load. The playing deck matched 2,146,304 stereo frames with zero stream faults. The mount replay still exceeded the 16.67 ms cue limit.

`TestBuilds/r1570` retains both application objects, executable digests, exact source changes, replay logs and the archive file digests. The original workspace and all 167 saved waveform files matched their digests after the probe. The reported A10X freeze, physical cue response and the eight-hour set remain open.
