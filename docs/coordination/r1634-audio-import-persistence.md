# R1634 · Keep Music registration responsive during an audio import

Copying Music audio into the local library could rewrite the workspace on the queue that accepts new deck registrations. The control reproduced a 2.48-second registration wait while a 16-second excerpt was imported into a copy of the 6,037-track workspace.

The import now uses the existing track journal and background full-save path. The commit checks the current library revision and saved files. An interactive import can retry the save after a concurrent registration. A gated library refresh keeps its cancellation rule. Reanalysis uses the same staged save and checks the source identity and sample clock before it applies the result.

## Private Mac comparison

The probe imports a 16-second excerpt of the authorised R1235 peer and supplies fixture artwork. It requests registration for the 64-minute mix when the artwork file appears, just before the import writes the library. The four-second peer loop plays on the independent audio transport throughout. The probe checks the copied audio, artwork, complete waveform, both Music entries and load history after reopening.

| Order | Control registration | Revised registration | Control import | Revised import |
| --- | ---: | ---: | ---: | ---: |
| Control first | 2,494.40 ms | 26.64 ms | 3,990.78 ms | 1,714.04 ms |
| Revised first | 2,592.75 ms | 31.02 ms | 4,108.35 ms | 1,710.81 ms |

The two revised runs registered the mix before the import finished. Each retried its save once against the current library. Persistence took 63.68–69.26 ms across both attempts, down from 2.46–2.56 seconds in the controls. All four reopened with the same 1,600 waveform bins. The peer matched all 1,413,120 stereo frames across eight loop wraps.

## Verification

Nine focused Mac tests passed, including simultaneous imports of the same recording, source ownership and playback protection. The reanalysis probe honoured playback protection and reopened the exact audio and waveform with the locked manual grid and key. The iOS SDK parsed the changed Swift source.

Eight mounted R1235 loads restored 388,443 bins, 168 sections and eight cues. The peer matched 2,124,288 stereo frames with zero stream faults. All 195 checked headphone buffers matched after the Cue fade. Early Cue took 23.90–47.75 ms against the 16.67 ms limit.

The first standalone probe lacked the local analysis resource bundle. The paired probes use the bundle. The first focused check also found two old relink assertions. The frozen baseline confirmed the existing journal behaviour. A relink keeps the base file and advances one revision for each of the two changed track records. The corrected check still verifies both source owners and the concurrent registration.

`TestBuilds/r1634` holds the paired results, test logs, source patch and binary digests. The reported freeze, physical A10X response and eight-hour set remain open.
