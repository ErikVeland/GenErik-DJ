# R1504 · Keep history encoding off the library queue

Build 409 logged a 15.36-second wait between registration request and deck load request. Its worst display gap during that load was 174.44 ms. The separate reported 13-second screen freeze still lacks a matching trace. [R1232](r1232-display-stages.md) · [R1110](r1110-a10x-stalls.md)

A playback event previously decoded and encoded the pending journal on the same serial executor that accepts Music registrations. The library now sends that JSON work to a background queue. A new registration can enter the library actor while the journal encodes.

The library reads the current journal and commits the replacement with the same atomic write. It checks the library revision again before commit. If a new registration or edit has advanced that revision, the writer rebuilds the append against the current state. A changed workspace or journal file causes a stale write error. The journal format, recovery and event deduplication stay the same.

## Archived journal comparison

The probe copied the private R1455 workspace metadata and its 319,712-byte journal. The reopened snapshot had 6,037 tracks and 262 events. The pending journal held 65 events and 32 track updates. No writes went to the original workspace.

The control uses the R1502 library object. Each process appended 32 more load events. It requested a snapshot 0.75 ms after starting each append. The probe ran both versions in both orders and verified the event sequence after reopening every copy.

| Run | Snapshot wait median / worst | Write elapsed median / worst | Snapshots returned before commit |
| --- | ---: | ---: | ---: |
| Control first | 3.363 / 10.640 ms | 5.179 / 12.559 ms | 0 of 32 |
| Candidate second | 0.047 / 1.844 ms | 6.677 / 13.182 ms | 32 of 32 |
| Candidate first | 0.050 / 0.366 ms | 6.362 / 11.594 ms | 32 of 32 |
| Control second | 4.002 / 10.317 ms | 5.834 / 12.223 ms | 0 of 32 |

The actor served all 64 candidate snapshot reads before commit. The median append took 0.528 to 1.498 ms longer. The probe measures access to the library actor during a history write.

## Recovery and concurrency checks

Seven focused Mac Release core tests passed. The held encoder test registered a new track before releasing the writer. The writer retried and reopened with both the event and the exact waveform. A separate check verified that a full save from another writer survives a late encoding result.

The existing tests verified failed-write retry, journal recovery, full saves and preparation edits. The waveform ownership check passed. The iOS SDK parsed the application change.

## Private mix replay

The Mac ran first registration and warm reload of the private R1235 mix while the other deck played a four-second loop. The control uses R1502. Each free-worker comparison ran in both orders. Times below are milliseconds from selection to transport commit.

| Browser and order | Control first / warm load | Candidate first / warm load |
| --- | ---: | ---: |
| Closed, control first | 62.13 / 48.47 | 38.64 / 71.19 |
| Closed, candidate first | 58.68 / 50.53 | 53.75 / 51.76 |
| Expanded, candidate first | 54.52 / 42.13 | 44.96 / 33.16 |
| Expanded, control first | 61.19 / 49.67 | 49.89 / 58.21 |

Each first free-worker load reached transport sooner. Warm timings varied. The slowest candidate warm gap started at selection and took 43.69 ms, with 24.90 ms of main-thread CPU. The same warm case took 23.78 ms on recheck.

The separate 13.25-second test holds the entire library actor. First load commit still took about 13.3 seconds in both versions. The queued Play handler ran within 3.77 ms of its scheduled time during the hold. This distinguishes time spent on the library queue from control response during the wait.

All 20 loads reached headphones. The peer matched 1,743,872 stereo frames against the independent control. Both audio engines reported zero read misses, missing frames and I/O errors. The reported screen freeze, physical A10X response and eight-hour set remain open.

`TestBuilds/r1504` holds the tested patch, binary and fixture digests, probe source, settings and replay logs.
