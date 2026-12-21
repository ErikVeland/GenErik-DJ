# R1302 · Replay catalogue browsing in an optimised build

The private R1235 replay uses a 64-minute mix and a four-second loop on the playing peer. Before selection, it walks 448 catalogue steps at the original 16 ms cadence and returns to the starting offset. After selection closes the browser, it refreshes the saved catalogue. [Post-commit cue profile](r1300-post-commit-profile.md)

The old Release test compiled out the catalogue walk and the refresh. It accepted the same settings as Debug. A Release replay could therefore pass with a different workload.

Both Mac configurations now run the walk, publish the catalogue revision while the browser is closed and reopen the browser. Release uses the current app behaviour. Debug also counts row reads and projection events. The test requires Debug for the original closed-browser request mode and inline song rows.

## Release control

The unchanged Release test passed with the original settings. It skipped both catalogue steps. The first cue fell due 20.10 ms after transport commit. The handler waited 7.97 ms, and SwiftUI took another 12.78 ms to report the cue change. The full response took 20.75 ms.

The initial whole-module test build took several minutes. A compiler sample landed in its diagnostic passes. This check used per-file Release compilation for the interface test target. The app kept its standard Release settings. The revised Release build selected the replay test file to focus the validation.

## Full Release replay

Both runs reached 207,872 points after 448 scroll steps and returned to the starting offset. Each run made four catalogue refreshes while the browser was closed. Each load reopened the browser with the new catalogue revision.

| Source reply | Nominal first deadline | Deadline relative to commit | First cue response | Longest first queue gap | Longest first queue gap ending after commit |
| --- | ---: | ---: | ---: | ---: | ---: |
| Immediate | 64 ms | −4.07 ms | 9.93 ms | 29.18 ms | 19.51 ms |
| Held for 100 ms | 166 ms | +37.41 ms | 3.51 ms | 25.32 ms | 19.71 ms |

The two fixed deadlines fell outside the longest queue intervals near or after commit. Both intervals exceeded 16.67 ms.

## Profile near transport commit

The fixed-deadline runs showed where the long queue intervals began. A fresh process in each source condition aimed its cue deadline into those intervals.

| Source reply | Nominal first deadline | Deadline relative to commit | Handler wait | Cue response | Queue interval at deadline |
| --- | ---: | ---: | ---: | ---: | ---: |
| Immediate | 84 ms | +18.02 ms | 11.79 ms | 19.56 ms | 20.61 ms |
| Held for 100 ms | 140 ms | +7.59 ms | 1.44 ms | 3.43 ms | 9.27 ms |

All 11 main-thread samples during the immediate handler wait included a Core Animation commit. Five included AppKit host layout. One sampled fallback waveform drawing and another sampled sorting cue flag slots in the overview. SwiftUI graph flushes appeared in all seven samples between handler entry and cue observation.

The held cue ran before a later 17.48 ms queue gap. Fourteen of the 15 running samples in that gap included a graph update, layer commit or host layout. The trace main thread IDs were 5307081 for the immediate reply and 5309159 for the held reply.

Without Instruments, the immediate cue took 10.88 ms. Its deadline fell 31.19 ms after commit, compared with 18.02 ms in the profile. The held cue took 2.07 ms inside a 20.97 ms queue interval. It ran 0.19 ms after its deadline, near the start of the interval. Match the deadline relative to commit when comparing changes to this part of the load.

## Verification scope

All 24 full Release loads kept the source file opening, four-second peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. The longest repeat cue took 7.92 ms. The longest repeat queue gap took 23.01 ms. The repository check found the same ten broken links in the historical Traktor notes.

Five focused cue timing and queue interval tests passed in both configurations. The Debug replay visited 3,594 distinct rows. For each of its four loads, the new projection started and published once after reopening. The playing peer loop stayed active throughout.

The replay uses simulated input, an offscreen AppKit window and offline audio. The reported 13-second freeze and eight-hour A10X acceptance remain open.

`TestBuilds/r1302` holds the build and fixture digests, settings, patches, logs, Instruments traces and sampled stacks.
