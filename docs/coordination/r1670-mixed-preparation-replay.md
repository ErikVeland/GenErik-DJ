# R1670 · Switch between two prepared recordings during Load

The [192-load baseline](r1647-sustained-mounted-playlist.md) reloads the same recording. This replay also switches between recordings. It checks the case where the previous deck's cached strips must give way to a different waveform and grid.

## Private fixture

The copied library uses 7,208 Music entries. The test appends a second recording from the authorised transfer to the 208-entry playlist that contains the 64-minute R1235 mix. The second file has 7,813,344 frames and an exact saved audio digest, sample rate and channel count. Its saved grid, waveform and arrangement come from the [R1456 workspace](r1456-consolidated-rhythm.md). The app's Music export and opening reader verified the local audio and supplied its playback revision.

Both recordings use the mounted playlist row and Load slider. Deck B plays the same four-second peer loop. Each process loads each recording once and alternates between them three more times. The partly open and expanded settings use immediate Music replies, 512-frame blocks and the existing 16.67 ms early Cue limit.

The replay checks the selected recording, registration reuse, corrected grid and key, full rhythm coverage, waveform bins and saved arrangement. The old single-recording fixture still uses its existing source order and checks.

The first run stopped after the mix loaded. The old test helper expected the next row at the top of the viewport. The alternate is the last row, so the scroll view clamps its position. The alternating replay uses the row's actual rectangle and taps its artwork. The single-recording replay still checks its recalled scroll position.

## Results

All 16 alternating loads reused their registered source and displayed the saved bins for that recording. The mix had 388,443 bins, 168 sections and eight actionable cues. The second recording had 17,718 bins, nine sections and seven actionable cues. The cue count excludes grid markers.

| Browser and recording | Changed Cue buffer, first / slowest return | Full waveform, first / slowest return |
| --- | ---: | ---: |
| Partly open, mix | 34.80 / 55.25 ms | 61.06 / 69.67 ms |
| Partly open, second recording | 55.51 / 52.33 ms | 73.92 / 66.43 ms |
| Expanded, mix | 43.59 / 45.77 ms | 75.56 / 55.11 ms |
| Expanded, second recording | 27.11 / 32.79 ms | 58.43 / 46.33 ms |

Cue time starts at its scheduled deadline. Waveform time starts at selection. Both recordings missed the early Cue limit on every load. The shorter recording also reached 55.51 ms. Keep both recordings in the handoff check. These runs establish an alternating-source baseline for the Mac.

The peer matched 2,617,856 stereo frames across the alternating runs with zero stream faults. All 412 checked headphone buffers matched after the fade. The original single-mix fixture also passed all four loads with 1,064,960 matching peer stereo frames. The physical TDJ1 comparison, reported 13-second freeze and eight-hour set remain open.

`TestBuilds/r1670` holds the private fixture digests, preparation checks, build, failed row selection attempt and replay logs.
