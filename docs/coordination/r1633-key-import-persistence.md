# R1633 · Keep Music registration responsive during a key import

An approved key manifest rewrote the workspace on the same library queue that accepts Music registrations. The control replay reproduced a 2.35-second registration wait during a one-track import. The [reviewed external preparation save](r1626-reviewed-preparation-save.md) already uses a background worker for this type of write.

The approved import now checks the reviewed tracks on the worker. It saves small updates to the existing track journal and stages large replacements on the worker. The library queue checks the library revision and stored files before commit.

An unrelated registration can complete while the save prepares. The import retries when the original reviewed tracks still match. A newer edit to any reviewed track stops the import. The app uses the existing deck assignment check to protect loaded tracks at commit. If the deck assignment changes, the app asks for a new review.

## Private Mac comparison

Each run copies the 6,037-track workspace and its playback journal. It applies one controlled key result and requests an unrelated Music registration six milliseconds after starting the import. The authorised R1235 peer plays its four-second loop. The probe compares each 512-frame master and headphone buffer with an independent reference.

| Order | Control registration | Revised registration | Control key import | Revised key import |
| --- | ---: | ---: | ---: | ---: |
| Control first | 2,246.45 ms | 21.54 ms | 2,237.80 ms | 56.21 ms |
| Revised first | 2,181.81 ms | 21.94 ms | 2,166.28 ms | 55.01 ms |

Both revised runs registered the Music entry before the key save finished. Every run reopened the exact grid, imported key evidence, Music link and load event. The four loops matched all 882,688 stereo frames across four wraps.

## Verification

Eighteen focused Mac tests passed. They include a registration during a held save, a newer edit on the reviewed track and deck protection after staging. The iOS SDK parsed all three changed application files.

The two mounted R1235 replays covered eight loads with immediate and held Music replies. Every load restored 388,443 bins, 168 sections and eight cues. The peer matched all 2,125,824 stereo frames with zero stream faults. All 198 checked headphone buffers matched after the Cue fade. Early Cue took 21.57–52.16 ms against the 16.67 ms limit.

`TestBuilds/r1633` holds the fixture and binary digests, paired results, focused tests and mounted replay logs. The reported freeze, physical A10X response and eight-hour set remain open.
