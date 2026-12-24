# R1557 · Reopen saved section replies on a loaded deck

The shared catalogue can retain an original section reply before it writes the deck cache. A load can interrupt that write. The idle library pass can recover the reply, but the loaded deck used only the finished cache and its recovery copy. That left saved sections unavailable during a mix. [Idle library recovery](r1335-library-arrangement-recovery.md)

With Global Analysis on, the deck reader checks for the saved original when it finds no matching arrangement cache. It uses the existing full audio identity and section checks. Current replies take priority over supported version 6 replies. The arrangement file worker aligns the sections to the current track preparation.

The normal and retained deck caches take priority. Before the app shows a saved reply, it checks the live load and current arrangement context again. The existing cue allocator fills available slots and keeps manual cues. The original reply stays on disk for the normal idle save path. This deck read opens no target audio, sends no catalogue request and makes no arrangement cache write.

## Verification scope

Eight Mac Release tests passed across 22 cases. They cover current and version 6 replies, a mismatched recording, disabled recovery, an existing edited cache and playback on the other deck. They also cover a deck change while the file reader waits. The iOS SDK parsed both changed application files.

The Mac readback uses the 99 saved priority-crate registrations from the authorised R1235 transfer. It stages the verified original replies and waveforms in a disposable workspace without finished arrangement caches. It uses the normal deck reader with networking disabled. The peer uses a four-second loop from the authorised recording. A second transport renders the same loop for the sample comparison. [Saved crate registrations](r1426-priority-crate-replay.md)

## Private readback

The deck reopened sections from exact current replies for all 99 recordings. It showed 1,131 sections and 737 generated actionable cues. One pre-existing manual cue remained in its slot. No original reply, library record or catalogue cursor changed. No target audio opened. The peer matched 203,264 stereo frames, including a loop wrap.

| Preparation check | Recordings |
| --- | ---: |
| Complete current rhythm | 99 |
| Saved beat grid | 98 |
| Grid without automatic bar analysis pending | 90 |
| Selected key | 88 |
| Complete waveform | 99 |
| Recovered arrangement | 99 |
| Generated actionable cues | 99 |

| Priority crate | Saved registrations recovered | Listed entries |
| --- | ---: | ---: |
| H&D 00 Floor Run | 47 | 59 |
| FNAF 00 Floor Run | 52 | 68 |
| FNAF Priority Requests | 10 | 25 |

Some recordings appear in more than one crate. This checks deck preparation after a local interrupted save. It leaves live pool coverage, target audio availability and A10X adoption open.

## Mounted load check

The usual partly open browser replay loaded the authorised 64-minute R1235 mix four times with immediate Music replies and four times with 100 ms held replies. Each load restored the saved waveform, 168 sections and eight cues. The peer matched 2,120,704 stereo frames with zero stream faults. All eight early cues still exceeded 16.67 ms.

`TestBuilds/r1557` holds the source patch, build digests, verified fixture inputs and replay logs. The repository check found the same ten historical broken links. The reported freeze, physical A10X acceptance and eight-hour set remain open.

## Recheck with the build 433 browser source

The Mac Release recheck used `f278cb914ce276336800c42fa9ba3171053974ca`. It includes the browser source recorded for build 433. Eight focused recovery tests and three browser tests passed. The private readback reproduced all 99 recordings, 1,131 sections, 737 generated cues and 203,264 exact peer frames.

The mounted playlist replay stopped before the first load. It set the selected ID directly. The new browser opens playlist detail when the user selects a song, so the Load slider was absent. The first alternate configuration also failed because the test requires the gesture route for playlist loading and mounted headphone input. The mounted playlist replay still needs to select the song through the browser.

The replay then used the Songs command route and scheduled the headphone cue through the model. Four immediate and four held loads restored the exact mix, 388,443 bins, 168 sections and eight cues. The peer matched 2,049,536 stereo frames with zero stream faults. All eight early cue changes exceeded 16.67 ms. These results cover the command route. The merged readback, both failed replay attempts and the two passing command runs are in `TestBuilds/r1557/merged`.
