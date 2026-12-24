# R1546 · Verify Music loading while a cancelled provider waits

The regression test pressed Play before it opened the Music library. The performance guard prevented analysis from starting. The test waited for a provider callback before it started its watchdog. The same wait occurred on both [R1545 builds](r1545-cancel-native-analysis-preparation.md).

The test now prepares the first deck, starts analysis and waits for the provider to hold its request. Then it presses Play and checks that playback cancels the analysis owner. It requires the off-air deck to reach Ready while the provider still waits. It compares the rendered output against a second deck that plays the same source.

The startup watchdog closes the wait if analysis fails to start. The original three-second load watchdog still checks that the load completes before the provider releases its request.

## Private mix replay

The offline Mac probe used both authorised R1235 recordings. It started the four-second loop on Deck B while an analysis provider held a request. Play cancelled that analysis task. Deck A opened the 64-minute mix through the usual direct Music path.

The probe keeps the provider waiting through the load, waveform check and a full peer loop. It checks source identity, the saved grid and key, 388,443 waveform bins, 168 sections and eight cues. A second model renders the same loop for a sample-by-sample comparison.

In all three Release runs, Deck A reached Ready before the provider released its request. Deck B matched 786,432 stereo frames across the runs, with one loop wrap per run. All three loads retained the saved preparation.

## Focused checks

The corrected regression passed in the focused suite and in three separate repeats. The suite also passed queue cancellation and fallback loading while the analysis worker was busy.

`TestBuilds/r1546` holds the test patch, executable digests, private replay probe and logs. The repository check found the same ten historical broken links. The reported freeze, physical A10X acceptance and eight-hour set remain open.
