# R1391 Keep the waveform that is already ready

A deck can receive a track with saved waveform bins already in memory and a reference to the same waveform on disk. The load started a preparation task for this track. The storage call returned the bins it already had. The deck then received another track update.

The load now keeps the ready bins in the shared waveform cache during the handoff. Decks that can use the cache still receive their update. A deck that already has at least as many bins keeps its current drawing. A track with no bins still uses the existing saved-waveform read and preparation state.

## Regression and private waveform check

The focused test holds the transport task while a deck loads a track with ready bins. The original source set the waveform preparation state, left the cache empty until the task ran and notified the track observer again. The test records those events separately from transport and verifies the waveform and the playing deck after release.

The private check uses the saved R1235 mix with 388,443 verified bins and holds transport. It runs once with the bins already in the track and once with a compact track that needs the saved file. It checks every waveform bin at the end of each load.

| Observation while transport waits | Ready bins, control | Ready bins, revised | Saved file, both builds |
| --- | ---: | ---: | ---: |
| Waveform bins available at the deck request | 388,443 | 388,443 | 0 |
| Bins available in the cache at the deck request | 0 | 388,443 | 0 |
| Waveform preparation observer notified | Yes | No | Yes |
| Track observer notified after the request | Yes | No | Yes |
| Final matching bins | 388,443 | 388,443 | 388,443 |

Twelve focused cases passed. They cover the ready waveform, the saved preview and a changed recording, including a replacement that keeps its Music revision. The iOS SDK parsed the changed file.

## Private mix replay

Each Release Mac process walks 448 catalogue steps, then runs the private 64-minute mix once and repeats the load three times. The other deck plays its four-second loop. The browser starts closed or partly open. Both versions run first once in each comparison.

The replay schedules a headphone cue 5 ms after the deck request or 18 ms after transport commit. The 512-frame audio buffer and 16.67 ms cue deadline apply.

The table gives the control followed by the revised load. Cue times run from the deadline to the end of the first buffer that meets the headphone threshold. Each time is the worst across both run orders.

| Browser and cue schedule | First cue | Worst repeat cue | Late cues |
| --- | ---: | ---: | ---: |
| Closed, 5 ms after deck request | 30.07 → 25.18 ms | 21.71 → 25.35 ms | 5/8 → 6/8 |
| Partly open, 5 ms after deck request | 18.97 → 25.79 ms | 16.16 → 15.48 ms | 2/8 → 2/8 |
| Closed, 18 ms after commit | 24.59 → 17.97 ms | 13.50 → 10.43 ms | 2/8 → 1/8 |
| Partly open, 18 ms after commit | 21.89 → 22.01 ms | 6.17 → 8.93 ms | 2/8 → 2/8 |

Both builds recorded 11 late cues in 32 loads. In the partly open commit-anchored runs, the slowest first full waveform took 80.61 ms from selection, up from 76.33 ms. The replay still shows waits during the deck handoff.

All 64 loads kept the exact source opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 15,323,136 stereo frames. The stream recorded zero read misses, missing frames and I/O errors.

## Decision

Keep the ready waveform path. It removes the false preparation state and redundant track notification when the bins are already visible. The Mac timings varied by browser position and cue schedule. The reported freeze, A10X touch and display response, and eight-hour set remain open.

`TestBuilds/r1391` holds the failing control regression, tested patches, executable and fixture digests, and replay results.
