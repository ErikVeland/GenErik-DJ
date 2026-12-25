# R1673 · 64-minute mix on the A10X

## Status at handover

Development is paused. The iPad and delivery holds remain in effect. The verified Load path is on GitHub `main` at `68211a68`. The latest recorded signed iPad install is build 433 from `2d884f25`. Record the build on the iPad before the test. For a new candidate, follow the signed build loop after Erik releases the device hold. [Build 433](../testing/builds/433.json) · [iPad test loop](../testing/README.md)

The 192-load real-audio Mac replay kept the playing deck sample-exact. Every early Cue exceeded 16.67 ms. The Mac trace locates a wait after browser dismissal and before the first layout. The reported 13-second device freeze still needs a matching trace. [Sustained replay](r1647-sustained-mounted-playlist.md) · [Dismissal trace](r1669-immediate-dismissal-trace.md)

The R1672 candidate reduced a duplicate arrangement read. First expanded Cue took longer in both comparison orders. The current Load path and the archived comparison are the starting point. [Verified Load path](r1600-verified-load-work.md) · [R1672](r1672-arrangement-read-restart.md)

## Booth checklist

1. Use the 2017 A10X iPad Pro, original Z1 and headphones. Record iPadOS and both app versions, including the GenErik DJ build in **Settings → About**. Set GenErik DJ output to **Z1 · Auto**. Check independent master and headphone output in both apps.
2. Use the same downloaded R1235 mix and *Calling Africa* in both apps. Match orientation, start bars, tempo, Sync and Z1 settings. Play the four-second emergency loop of *Calling Africa* on Deck B. Keep Deck B on the master. Use the same loop position for each Load.
3. Load the 64-minute mix to Deck A from the playlist. Use the partly open and expanded browser in GenErik DJ. Use the closest browser view in TDJ1 1.6.8.67. For each setup, record the first load after launch and a warm repeat.
4. Tap Deck B Cue during Load. Check master continuity, the headphone response, browser dismissal and waveform motion. Check that Deck A shows the selected waveform and grid. Cue Deck A, start it with Sync, then blend it into the master.
5. Note when you release Load, when the browser closes and when the preview and full waveform appear. Note each Cue press and its first audible response. Record the longest visible stall and any late or missed touch. Export **Settings → About → Share performance report** after the GenErik DJ run.

Any crackle, dropout, unintended pause, visible stutter or late or missed touch blocks acceptance. This paired run checks Load. The sustained A10X set, vendor round trips and final 2.0 approval are separate gates. [A10X gates](release-gates.md) · [2.0 gates](handover-2.0-rc6.md#public-release-gates)

## If it freezes

1. Leave the app in the foreground if possible. Film the screen and controls with a second device. Note which controls still respond. Listen to the master and headphones separately.
2. Record the local time, app version or build, action and affected deck. Record the track, bar, loop state, browser height and first load or repeat. Note which waveform was visible and whether each audio output continued. Record when it recovered or iPadOS closed it.
3. If GenErik DJ responds again, export **Share performance report** before a restart. If iPadOS closes the app, keep any matching `.ips` report. Keep the video and notes with the same run.
4. If the freeze repeats, start Instruments Time Profiler before Load on a separate run. Save the original `.trace` and its start time. Keep the matching app build and debug symbols. Save the error if capture or export fails.

Keep source audio from **GenErik DJ Private R1235**, captures and raw logs in private storage. The local `TestBuilds/r1672` archive contains the Mac comparison and digests. Record the physical result against its signed build in [the build history](../testing/builds/). Use the first repeatable fault to choose the next change.
