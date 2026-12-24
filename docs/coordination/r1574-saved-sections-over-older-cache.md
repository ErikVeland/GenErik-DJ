# R1574 · Recover saved sections over an older cache

[R1557](r1557-offline-deck-arrangement-recovery.md) can open a verified saved section reply during a mix. An older disk cache for the same recording stopped the reader from reaching that reply. Older sections in memory could also block the verified sections after the read returned.

The private baseline staged those two conditions on 33 recordings each. Both groups missed every verified reply. All 33 recordings in the cold control reopened their saved sections. The four-second peer loop matched 203,264 stereo frames across one wrap.

The deck reader now tries the verified reply when the disk cache lacks current sections for the recording and preparation. It retains corrections from older sections on disk and in memory. The load and preparation checks run again before publication. A current cache still takes priority.

This read uses the saved reply directly. The normal idle save owns durable adoption. Manual cue slots keep the existing allocation rules.

## Private replay

The revised reader reopened all 99 verified replies with the same peer loop. It restored 1,131 sections and 737 actionable cues. The manual cue and landmarks remained in place.

The read opened no target audio. The original replies, older section files, library and catalogue cursor kept their saved bytes. The peer matched 203,264 stereo frames across one loop wrap.

## Focused checks

Seven Mac Release tests passed across 21 cases. They cover current and version 6 replies, manual edits, playback on the other deck and waveforms that restart a pending read. The iOS SDK parsed the changed Swift source.

Eight mounted R1235 loads restored 388,443 waveform bins, 168 sections and eight cues per load. The playing deck matched 2,135,040 stereo frames with zero stream faults. All eight first changed headphone buffers exceeded 16.67 ms. They arrived in 23.31 to 46.24 ms.

One immediate repeat reached the reference threshold at 135.74 ms, on the same reference frame as the [R1573 threshold readings](r1573-preparation-track-journal.md). Its first changed buffer arrived at 39.16 ms.

`TestBuilds/r1574` retains the source patch, binary digests and network-denied replay logs. Both fixture sets matched their checksums after replay. The reported freeze, physical A10X response and eight-hour set remain open.
