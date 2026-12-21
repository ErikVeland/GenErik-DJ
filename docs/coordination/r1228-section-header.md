# R1228 · Redraw a section header when its deck moves

The [empty header test](r1226-first-registration.md) showed that a stationary header followed the other deck. This Mac test repeated the check after loading the saved 64-minute mix with 168 sections.

## Separate the two positions

A section header uses the playback position to tint the background. It uses the waveform position to draw the section boundaries. A preview can move one position without moving the other.

The header read the shared playback snapshot and the dictionary of all waveform positions. The model now gives each deck its own observation keys for these two values. A header with no sections still observes the section data. It skips the position reads until sections arrive.

## Measure the drawing work

A temporary Mac probe counted calls to the drawing function in a hosted header on deck A. Each test made 120 updates and forced the view to lay out. The clock tests rendered 128 frames per update. CPU times include the model update and layout on the main thread.

| Update with 168 sections | Original draws | Revised draws | Original median in µs | Revised median in µs |
| --- | ---: | ---: | ---: | ---: |
| No change | 0 | 0 | 0.71 | 0.71 |
| Deck B clock | 120 | 0 | 316.79 | 250.33 |
| Deck B waveform | 120 | 0 | 79.79 | 4.50 |
| Deck B clock and waveform | 120 | 0 | 309.46 | 269.33 |
| Deck A waveform | 120 | 120 | 68.75 | 76.08 |

The active header still drew on all 120 changes to its own clock. Its own waveform updates took 7.33 µs longer at the median. The isolated test saves the most work on a stationary deck.

Before the sections arrived, the revised header skipped all 120 draws in each motion test. It drew once when the sections arrived. All ten PNG files matched byte for byte. They covered the empty header, arrival, movement, five waveform positions, playback and removal.

## Repeat the load in the workspace

The Mac loaded the saved 64-minute mix 192 times per version. The other deck played a four-second loop. The library contained 6,036 tracks, 7,208 Music entries and 69 playlists. Each version ran first once for each cue schedule. The cue fell due at 4 ms in one schedule. The other rotated through 4, 12, 20 and 28 ms.

| Mac measure in ms | Original median | Revised median | Original worst | Revised worst |
| --- | ---: | ---: | ---: | ---: |
| Pending view mounted | 6.00 | 6.00 | 16.00 | 14.00 |
| Audio opening returned | 13.00 | 12.00 | 24.00 | 20.00 |
| Simulated cue handler | 8.05 | 8.12 | 16.70 | 16.75 |
| Cue response in the observer | 9.66 | 9.68 | 18.36 | 18.37 |
| Transport commit | 40.64 | 40.38 | 63.00 | 62.16 |
| Longest main queue gap through writes | 13.94 | 13.93 | 24.33 | 31.66 |

The original had 16 loads with a gap over 16.67 ms. The revision had 11. The first comparison had six and three respectively. The repeat had ten and eight. The host load varied during the first comparison.

All 384 loads retained 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors.

The original missed one simulated cue deadline. The revision missed two. Each delay fell inside a gap that began at selection. The slowest revised cue reached the handler after 16.75 ms. The model observer responded after 18.37 ms. The app requested the load at 26.32 ms and transport at 34.81 ms.

### Keep both exceptions in the totals

The longest revised gap ran from 85.89 to 117.55 ms after selection. The main thread used 23.34 ms of CPU time. Transport had committed at 62.16 ms. The next playback update first reported an arrangement header.

This was the only load with a 50-bin preview at the check. The other 383 reported all 388,443 bins. Each run ended with a full waveform.

The comparison script rejected another pair. The cue fell due at 19.97 and 19.30 ms relative to selection. These rounded to different milliseconds. Both responses met the deadline.

The remaining 190 pairs matched on command, prior cue state, rounded delay and waveform size. Loads with a long gap fell from 15 to 10. The worst gap fell from 24.33 to 20.96 ms. The same three late cues remain in this group.

### Check the cost during playback

Each comparison had 351 pairs of refreshes with the header present throughout. The median extra CPU time for the update itself was 0.007 and 0.009 ms. In each comparison 336 pairs also had a later main queue callback. The median CPU time from return to that callback fell by 0.119 and 0.153 ms across the pairs. Other work can run in that interval.

Keep the change to remove unnecessary drawing. Neither the selection delay nor the first load after transport has passed. Check the work between the first layout and the next main queue callback.

## Evidence and limits

The private files in `TestBuilds/r1228` use dbc1f497f with the patch beside each log. The control used b225511f9 with the exact app and test changes through dbc1f497f. See `headerOld.log`, `localPosition.log` and `pixels.txt` for the temporary probe. The 14 focused tests passed in `header.log`. The new four-deck test and four repeat checks passed in `final.log`.

See `checks.txt`, `checks-repeated.txt`, `repeat-attempt.txt`, `retained.txt`, `ticks.txt`, `ticks-repeat.txt` and `host-load.txt`. The Mac uses simulated input and offline audio. Verify both displays, physical touches, first playable audio and audible output on the A10X after the hold. The reported 13-second freeze and eight-hour set remain open.
