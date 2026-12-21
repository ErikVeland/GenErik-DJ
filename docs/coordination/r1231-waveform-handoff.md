# R1231 · Draw the pending opening once

The Mac loaded the same [64-minute mix](r1122-mp3-matching.md) on deck A with a four-second loop playing on B. The saved library had 6,036 tracks, 7,208 Music entries and 69 playlists. The hotcue pads were open.

## Trace the opening

The first trace used 12 loads. The test requires a multiple of 16 for this cue schedule. The next trace covered the 171,300,286 frames of the playback file. The saved analysis spans 171,303,025 frames. The corrected trace included both lengths.

The waveform view first drew up to 128 bins. It requested the complete index and drew the waveform again when the index arrived. On the first repeat, the drawings started at 9.62 and 15.55 ms. The complete index had 388,443 bins.

The pending view centres the playhead at frame zero. At the default zoom, 1.25 seconds of audio appear to the right of the playhead. That covers 125 bins at ten milliseconds each. One extra bin supplies the next sample for interpolation.

The pending view now skips the index request when the opening covers this interval with a bin to spare. A wider span or another centre position still requests the complete index. The overview, playback view, audio reader and cache budget retain their earlier behaviour.

## Check the drawings

The Mac trace counted drawings from selection until the transport request. All 16 original loads drew the pending detail twice. All 16 revised loads drew it once. On the 15 repeats, median drawing CPU time fell from 2.16 to 1.04 ms. The first load began with a 50-bin opening. The overview still requested the complete index when the saved waveform arrived.

All 11 focused tests passed. The new test compared the peak, body and core of every column at four widths. The short and full indexes gave identical columns at 0.5, 2.5 and 2.54 seconds. At 2.56 seconds the columns differed and the view requested the full index. The test also checked a shifted centre and the regular playback view.

## Evidence and limits

The Mac used 7f56e100f and the source patch beside each log in `TestBuilds/r1231`. The first rejected run is in `runfallbackCycle3early17.log`. The playback-only filter is in `runFirstCycle3early17.log`. See `lengths.txt`, `narrow.txt` and `before.txt` for the corrected drawing traces. Both 16-load tests completed with the peer loop intact.

The focused checks used the source without tracing. See `base.log`, `final.log` and the binary hashes. The Mac became busy during compilation. The 11 tests passed in 497.70 seconds. That elapsed time cannot establish UI performance.

The first timing window expired before the untraced comparison could start. The Mac load stayed high throughout the 15-minute check. See `host-recovery.txt` and `load-window.txt`. Compare the two saved versions with the same cue schedule and load order when the Mac settles. Check the first layout, cue response, worst queue gap and waveform handoff.

The change removes one drawing before transport. The registration delay and the reported 13-second freeze remain open. Verify the pending display, touch response, playback and wider zoom on the A10X after the hold.
