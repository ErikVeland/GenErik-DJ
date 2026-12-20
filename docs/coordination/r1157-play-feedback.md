# R1157 · Play feedback during selection

## Where the main thread spent time

The [Mac replay](r1154-load-layout.md) used the saved library, the tablet panel policy and two copies of the 64-minute mix. The other deck played a four-second loop. A timer requested a headphone cue on that deck 4 ms after selection. The baseline used `413a839e5`. The longest callback interval began at selection on 118 of 120 loads. The first layout took a median 15.56 ms and used 15.46 ms of main thread CPU.

The first private comparison omitted one area at a time. It ran the areas in both orders. Each group used the same audio workload. The two waveform views here are the main waveforms. The overviews stayed in place.

| Area omitted | Loads | Median first layout in ms | Median scheduled cue to SwiftUI in ms |
| --- | ---: | ---: | ---: |
| None | 30 | 15.18 | 23.07 |
| Incoming deck | 20 | 10.84 | 13.64 |
| Playing deck | 20 | 14.39 | 19.58 |
| Main waveforms | 20 | 14.86 | 21.12 |
| Dock | 20 | 13.64 | 20.72 |
| Library | 20 | 13.32 | 20.41 |

These differences overlap. The test without the incoming deck could not show a pending waveform. All views and input checks remain in the app.

## Why both Play buttons updated

In a second comparison, both Play buttons updated during all 36 control selections. The playing deck kept the same transport generation. Each button read the same dictionary of queued starts. Clearing an absent entry during selection notified observers on both decks. The new test failed on the empty queue and on the unrelated deck.

Each deck now observes its own queued load identifier. The combined queue still includes deferred playback. The replay also tracks the peer's queued Play state from selection through write completion.

The library search bar read visibility to update its two playback badges and release keyboard focus. The badges now observe that state together. In the private comparison, each badge still updated on all 24 selections. The search bar updated on none. Median cue response went from 24.17 to 23.36 ms. The worst response went from 29.54 to 29.57 ms.

Two other trials changed the scroll container and the progress indicator. Neither improved the worst cue time. Both original controls remain in place.

## Full views and offline playback

All 14 focused checks passed. Each replay used two new registrations and 118 repeats. The control and changed runs used the same Mac and files.

| Time in ms | Original | Changed |
| --- | ---: | ---: |
| Median first layout | 15.56 | 15.46 |
| Worst first layout | 21.89 | 21.15 |
| Worst pending mount | 17 | 15 |
| Worst interval through commit | 27.90 | 27.04 |
| Worst interval ending after commit | 17.64 | 15.60 |
| Median scheduled cue to SwiftUI | 23.51 | 23.58 |
| Worst scheduled cue to SwiftUI | 30.80 | 31.47 |
| Worst first transport commit | 69.87 | 68.37 |
| Worst repeat transport commit | 54.91 | 53.84 |

The changes removed redundant observations. They did not reliably shorten cue response. The longest interval began at selection on 116 of 120 loads after the change. Every cue reached SwiftUI before transport commit. All openings matched. The renderer reported no missing frames, read misses or I/O errors. It released the stream buffers after each run.

Check the saved track ID route separately. After the gig hold, measure both displays, touch response, time to playable audio and external sound on the A10X. The 13.23-second stall and the eight-hour run remain open.

The private folder `TestBuilds/r1157` contains the source revisions, patches, test logs, `areas.txt`, `controls.txt`, `base120.txt` and `ready120.txt`. The first queue test used the instrumented build. The final tests and replays used the regular views.
