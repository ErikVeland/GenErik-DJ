# R1592 · Save Music relinks through the playback journal

[R1591](r1591-exact-export-source-owner.md) links a Music entry to the exact prepared recording when the old registration fails its source check. The app removes the entry from the old recording and adds it to the prepared recording. The original implementation saved the whole library for that transfer.

The playback journal already saves a list of track updates in one atomic write. The app now journals both changes together when they fit. The library revision advances once per track update so that later playback events reopen in order. The existing full save still handles a missing base file, an older format or a journal that has reached its size limit.

## Private replay

The control uses `db296d6f`. Both versions use the same Music entry, exact export and authorised 64-minute R1235 mix. The other deck plays a four-second loop. The probe checks the saved owner, both recordings' edits, the complete waveform, the load event and every rendered peer sample. It measures Ready from export release.

The first control reached Ready in 5.66 seconds. It wrote 34,775,121 bytes of library data and spent 2.17 seconds on the save.

| Run order | Control to Ready | Journal to Ready | Control save | Journal save |
| --- | ---: | ---: | ---: | ---: |
| Control first | 5.58 s | 3.45 s | 2,190 ms | 27 ms |
| Journal first | 5.65 s | 3.42 s | 2,159 ms | 26 ms |

The journal reduced time to Ready by 2.13 to 2.23 seconds. Each journal save wrote 16,799 bytes. Each control wrote about 34.8 MB. The full source checks still took 3.35 to 3.38 seconds in the revised runs.

All four paired loads reopened the exact 388,437 waveform bins, both recordings' edits and the load event. No run decoded the waveform again. The playing deck matched 1,100,288 stereo frames across the four loads.

## Verification

Six focused Mac Release tests passed across 14 cases. They check the transferred links and load events after reopening, full-journal fallback, rejection of a mismatched audio clock and preservation of staged registrations. The iOS SDK parsed the changed source.

Eight ordinary mounted loads with held and immediate Music replies restored 388,443 bins, 168 sections and eight cues. The playing deck matched 2,153,472 stereo frames with zero stream faults. The first changed headphone buffers took 41.62 to 55.88 ms. All eight exceeded 16.67 ms. The early cue deadline, reported freeze, physical A10X response and eight-hour set remain open.

`TestBuilds/r1592` retains the exact patch, executable digests and local replay logs.
