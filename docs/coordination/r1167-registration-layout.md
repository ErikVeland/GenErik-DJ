# R1167 · Browser work during the first track load

## Where the playback task waited

The [previous replay](r1165-panel-layout.md) recorded its longest main queue intervals during registration. A private Mac trace followed the first two registrations and four repeats in each run. The other deck played a four-second loop. The test used the tablet panel layout and the iPad recommendation history logic.

In the first trace, registration returned at 31.36 ms. The model adopted the record at 31.44 ms. It queued the playback task at 31.66 ms. That task started at 49.78 ms. Waiting for the previous load then took 0.02 ms.

During the 18.12 ms wait, SwiftUI evaluated the closed browser twice. The first evaluation observed the changed song request. Starting the request set the search progress flag, which triggered the second evaluation. The browser only displays progress in an empty list.

## Isolated changes

The diagnostic control held the song request constant. This prevented refresh and reduced the wait. The first change moved the request into a separate SwiftUI modifier. The second also left the progress flag alone when songs were already visible.

| First registrations | Loads | Browser evaluations before the task | List requests | Median / worst wait in ms |
| --- | ---: | ---: | ---: | ---: |
| Original | 4 | 2 per load | 1 per load | 18.21 / 19.65 |
| Constant request, diagnostic only | 4 | 0 | 0 | 13.24 / 15.20 |
| Separate modifier | 6 | 1 per load | 1 per load | 16.74 / 18.42 |
| Modifier and progress change | 6 | 0 | 1 per load | 13.51 / 14.99 |

The app still refreshes the song list. It checks cancellation and the current request before starting work and before accepting results. The test window replaced a request after a track edit. The earlier task cancelled and the parent view retained its original evaluation count.

## Regular Mac checks

All 19 focused checks passed. They covered the new request, playlist position, search, deck layout, overlapping loads and the main queue timer. The replay used two identical 64-minute Mac audio files, 6,036 tracks, 7,210 Music entries and 69 playlists. The regular build used the normal Mac history logic with the tablet panel layout.

Each route had two new registrations and 118 repeats. A scheduled cue on the playing deck fell due 4 ms after selection. All 240 cues reached SwiftUI before transport commit.

Every opening matched. The playing deck retained its generation and loop. The offline renderer reported zero missing frames, read misses or I/O errors. Both runs released their stream buffers.

| Worst time in ms | Highlighted row R1165 | Highlighted row R1167 | Saved ID R1165 | Saved ID R1167 |
| --- | ---: | ---: | ---: | ---: |
| First layout | 17.85 | 20.41 | 15.95 | 17.73 |
| Pending view mount | 14 | 15 | 13 | 13 |
| Cue to handler | 17.25 | 19.57 | 15.64 | 16.95 |
| Cue to SwiftUI | 26.94 | 27.54 | 25.02 | 25.22 |
| Main queue gap on first registrations | 25.85 | 18.56 | 26.48 | 22.11 |
| Main queue gap on repeats | 21.51 | 23.77 | 19.01 | 20.46 |
| Interval ending after commit | 14.10 | 16.46 | 16.65 | 18.84 |
| First transport commit | 70.50 | 64.99 | 61.36 | 60.23 |
| Repeat transport commit | 50.72 | 51.59 | 48.17 | 49.22 |

The first registrations improved on both routes. The worst repeat, cue and layout times increased in this comparison. The longest main queue interval started at selection on 116 of 120 highlighted rows and 112 of 120 saved IDs.

## Same-session comparison

The Mac ran two blocks of 30 selections per route and version. The original browser ran between the two blocks of updated code. The order of the two routes reversed on the second block. The control kept the unused modifier declaration and the tests. Only the browser request path changed.

| Median / worst in ms | Highlighted original | Highlighted updated | Saved original | Saved updated |
| --- | ---: | ---: | ---: | ---: |
| First load request to transport request | 18.00 / 19.00 | 15.00 / 16.00 | 19.50 / 20.00 | 14.50 / 16.00 |
| First main queue gap | 21.07 / 24.53 | 19.19 / 20.54 | 21.09 / 24.46 | 18.89 / 21.64 |
| First cue to SwiftUI | 11.89 / 14.85 | 16.52 / 17.79 | 10.50 / 13.20 | 11.74 / 14.50 |
| Repeat cue to SwiftUI | 21.98 / 27.32 | 21.69 / 27.51 | 19.39 / 25.23 | 19.38 / 25.70 |
| Repeat main queue gap | 18.61 / 23.88 | 18.34 / 21.23 | 16.06 / 22.10 | 16.26 / 22.34 |
| Repeat transport commit | 44.84 / 50.14 | 44.09 / 49.92 | 40.59 / 46.51 | 41.25 / 48.51 |

Each column covers four new registrations and 56 repeats. All 240 additional loads passed the opening, peer, render and buffer checks. Every cue reached SwiftUI before commit.

The shorter wait before transport held on both routes. The worst cues took longer in both comparisons. The repeat cue medians were similar. The saved ID repeat took longer to commit. Continue to investigate the first layout and the cue response during repeated selections.

After the hold, check the same cold and warm recordings on the A10X. Measure actual display gaps, visible pending state, physical touch response and first playable audio separately. The Mac callbacks cannot confirm visible frames, audible continuity or an eight-hour set.

## Private evidence

The logs in `TestBuilds/r1167` use `f65379a13` and the patches beside each log. See `times.txt`, `focused.log`, `fixtures.sha`, `compare.log`, `saved.log`, `matched.log` and `alternate.log`. The [earlier comparison](r1165-panel-layout.md) used the same files. The regular runs omitted all timing probes from the application code.
