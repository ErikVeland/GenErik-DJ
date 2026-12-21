# R1300 · Align post-commit cue timing with the main-thread profile

The R1299 replay recorded a 27.06 ms first cue response with retained song rows. The cue fell due 13.57 ms after transport committed. The handler took 18.81 ms to start. [Retained song row replay](r1299-retained-song-rows.md)

This Mac check uses the private 64-minute mix, the four-second peer loop and the original 16 ms wait between scroll steps. It republishes the saved catalogue after selection. Each process loads the mix once and repeats the load three times. The first cue keeps its deadline from before selection, including when the main queue is busy.

The cue marker records selection, commit, cue deadline, handler entry and SwiftUI response. The replay emits it after the measurement window. `TDJ_MIX_REPLAY_FIRST_COMMIT_CUE_MS` can change the first deadline in the `commitWindow` replay. The repeat deadlines keep their existing schedule.

The analysis matches sampled stacks to the queue interval at the deadline, the wait for the handler and the wait for the view to report the change. It excludes 0.5 ms at each end of a window. A sampled stack can count in several categories.

## What occupied the cue window

In two saved R1298 captures, the first cue took 26.27 and 26.82 ms. SwiftUI graph updates, Core Animation or host layout appeared in 29 of 30 running samples while those cues waited for the handler. [R1298 replay](r1298-first-selection-profile.md)

The new immediate-source trace at the 64 ms deadline recorded a 24.57 ms first cue response. The cue became due 16.61 ms after transport committed. The handler waited 15.86 ms. All 14 running samples during that wait contained graph or layer work. Five included AppKit host layout. Three included waveform view work. All eight samples from handler entry to observation included a SwiftUI graph update. Three included arrangement cue or waveform hint views.

The current-build held-source trace also recorded a cue that responded in 2.33 ms during a 24.34 ms queue interval. Its handler ran 0.11 ms after the deadline, before most of the queued view work. That interval included section cue publication. A separate held-source capture sampled load-history adoption while its first cue waited for the handler.

## First-load deadline checks

The four new captures used one executable. Each deadline ran in a fresh process. The operating system could reuse the file cache between runs.

| Source reply | Nominal deadline | Deadline after commit | Handler wait | Total cue response | Queue interval at deadline |
| --- | ---: | ---: | ---: | ---: | ---: |
| Immediate | 64 ms | 16.61 ms | 15.86 ms | 24.57 ms | 22.33 ms |
| Immediate | 76 ms | 24.75 ms | 1.55 ms | 3.58 ms | 9.43 ms |
| Held for 100 ms | 156 ms | 6.87 ms | 5.47 ms | 7.41 ms | 13.53 ms |
| Held for 100 ms | 166 ms | 22.18 ms | 15.25 ms | 23.96 ms | 16.88 ms |

Both slow cues fell due after transport commit. Each also spent more than 8 ms between handler entry and the SwiftUI response. The four original current-build captures also passed. Their first cues took 2.33 to 12.15 ms.

At the held-source deadline of 166 ms, all 12 handler-wait samples contained graph or layer work. Five included AppKit host layout. Both slow captures included two samples with the fallback waveform renderer during the handler wait. Six of eight samples in the held-source observer wait included a SwiftUI graph update.

## Verification scope

All 32 new profiled loads retained the source opening, peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Two first cues exceeded 16.67 ms. All repeat cues met the limit. Three focused replay tests passed.

The replay runs in an offscreen AppKit window and uses simulated input. The fallback waveform and view update work remain in the post-commit window. Physical touch response, the reported iPad freeze and eight-hour A10X acceptance remain open.

`TestBuilds/r1300` holds source and fixture digests, both executables, launch settings, traces, sampled stacks and the cue window analysis.
