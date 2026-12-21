# R1264 · Keep detail waveform cursors on their own deck

The [overview marker change](r1263-stripe-observation.md) gives each deck its own playback markers. The stationary detail waveform and the iPad's parked and queued detail paths still read the shared playback snapshot and viewport dictionary. The focused Mac test observes those old reads beside the new detail cursor. It moves the peer viewport and advances the peer clock while the first deck stays parked.

The trial used the per-deck viewport and playhead in the detail waveform. Each deck published its queued lead-in separately from the overview markers. The detail cursor ignored peer changes. The queued lead-in updated the detail while the overview marker stayed still. Playback cleared the lead-in. All nine focused tests passed, including Freeze, stale touch rejection and loading at the file start on all four decks.

## Retained mix and render checks

The paired Mac replays used the private 64-minute recording, saved library and four-second peer loop. Each process made one first load and seven repeats. Both versions ran first once with the browser closed and once with it expanded. The immediate source schedule requested a cue at 4 ms. Held replies delayed the source by 100 ms. Their cues fell due at 106, 109, 112 or 115 ms after selection.

| Measure | Immediate control | Immediate trial | Held control | Held trial |
| --- | ---: | ---: | ---: | ---: |
| Worst first gap ending after transport commit | 20.65 ms | 21.66 ms | 20.94 ms | 22.30 ms |
| Worst repeat gap through saved writes | 16.97 ms | 21.42 ms | 19.77 ms | 21.94 ms |
| Repeat gaps over 16.67 ms through saved writes | 2 of 28 | 12 of 28 | 6 of 28 | 19 of 28 |
| Worst simulated cue response | 16.99 ms | 18.74 ms | 20.39 ms | 16.15 ms |
| Cue responses over 16.67 ms | 1 of 32 | 3 of 32 | 2 of 32 | 0 of 32 |

On held repeats, median elapsed time to the first queue callback rose from 14.47 to 17.39 ms. The corresponding main-thread CPU median rose from 14.30 to 17.17 ms. The median inside measured host layout calls rose from 3.97 to 4.44 ms. Seventeen trial repeats and two control repeats had a gap over 16.67 ms before the provider replied. The callback and layout samples locate the extra work around selection. They cannot attribute the remaining CPU time to a view.

All 128 loads kept the full waveform, 168 sections, eight cues and the peer loop. The offline renderer recorded zero read misses, missing frames and I/O errors. All 24 decoded renders matched, including both decks in normal, effects and Freeze views.

## Keep the current detail path

The repeat queue gaps grew in both source conditions. The app keeps the current detail cursor and retains the separate overview marker observation from R1263. Four focused checks passed on the restored control binary.

`TestBuilds/r1264` holds the trial patches, binary digests, render comparisons and timing logs. The replay uses an offscreen Mac window and simulated cues. The reported 13-second freeze, physical response and eight-hour A10X acceptance remain open. The iPad hold continues.
