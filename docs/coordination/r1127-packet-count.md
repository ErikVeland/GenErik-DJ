# R1127 · Stale MP3 duration

The first 200 recordings in the [Mac batch](r1125-local-recovery.md) included two failures. The first was A Cyber's World by Lufus. The MP3 header reported 7,093 packets and 185.29 seconds. Core Audio read 6,562 packets from the separate audio stream. After removal of 1,152 leading frames and 529 trailing frames, all 7,558,272 saved frames matched the preparation hash.

The Mac analyser now checks the packet copy if the original duration falls outside the four-packet tolerance. It still requires a valid priming count, a packet count within tolerance, matching channels, sample rate, frame count and the complete hash. The live player and public approval rules have no changes.

## Verification

All three focused tests passed. The 17 real files included the 64-minute mix. The original reader rejected the shorter Lufus track. The updated reader accepted it and rejected the wrong hash. The offline runner then produced a generation 14 result. The regression test also generates a two-second stereo MP3 and retains 70 audio packets with the original duration header.

The second failure was Best Day of My Life by American Authors. The decoder returned 529 fewer frames than the saved range requires. Removing the trailing metadata and setting a longer decode window did not recover those frames. The result remains unresolved.

The local replay through the first 200 candidates accepted 199 new recordings. With the previous results, 362 rhythm records matched 364 Music entries. Of the 1,574 registered entries originally missing deep results, 1,210 remained at this checkpoint. The 1,120 unregistered entries need separate checks. The 851 pages also supplied 1,728 arrangements with usable cue suggestions.

See `TestBuilds/r1127` for the tests and `TestBuilds/r1125/replay-snap03.log` for the app replay. The batch resumed with the updated reader at candidate 201. Its original log retains both failures. The successful recovery has a separate receipt in `jobs/r1127-analysis-checked.json`. These results remain private on the Mac.
