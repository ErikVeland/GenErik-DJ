# R1282 · Hold first Music registration for 13 seconds

The saved build 409 trace spent more than 15 seconds between the registration request and the deck load request. Its worst recorded display interval was 174.44 ms. R1261 checked that a registered mix could load while the library worker was busy. This replay measures a first registration that has to wait for that worker. [R1261](r1261-retained-load-contention.md)

## Private Mac replay

The test uses the verified 64-minute mix with a new Music ID in a temporary library copy. A second transport plays the same four-second peer loop as a reference. The test compares each master buffer with the reference and detects the incoming mix on the headphone bus.

Each process makes one new registration and then repeats the load with the saved registration. The runs use the same executable, file and catalogue. Two pairs start with the browser closed and two with it expanded. Each path runs first once in each browser state. The file cache can stay warm between processes.

Set `TDJ_MIX_REPLAY_REGISTRATION_WAIT_MS=0` on the first-output replay to test a new registration with the worker free. Set it to `13250` to hold the worker before selection. A test task releases the worker independently of the main queue. Halfway through the hold, a simulated Play command cancels the queued start. A second Play queues it again. The replay checks that the handler ran after the registration request and before the release.

## Results

| Worst first-load measure | Worker free | Worker held |
| --- | ---: | ---: |
| Selection to pending view mount | 7.78 ms | 7.17 ms |
| Registration request to worker start | 0.02 ms | 13,243.04 ms |
| Registration work | 17.86 ms | 23.32 ms |
| Longest main queue interval through writes | 17.83 ms | 17.71 ms |
| Selection to transport commit | 57.32 ms | 13,301.41 ms |
| Commit to first incoming headphone buffer | 86.99 ms | 86.95 ms |

The held runs had 1,659 to 1,660 main queue callbacks before commit. The simulated Play handler ran within 3.65 ms of its deadline in all four held runs. The two longest gaps that began during the hold took 16.99 and 17.12 ms. The other two began after release. Transport followed the registration return on every first load. The traces record the request and return on the main thread and the registration work on a worker.

All 16 paired loads preserved the saved track's analysis and preparation. They matched 2,914,304 stereo master frames against the peer loop control. Both transports reported zero read misses, missing frames and I/O errors. Three focused Mac tests and four loads through the existing retained-mix replay also passed.

The imposed delay held load readiness for about 13 seconds. The offscreen Mac queue continued to service controls and playback during the wait. The trial covers one stalled library worker, simulated commands and offline audio. The reported A10X screen freeze, physical touch response and eight-hour set remain open.

`TestBuilds/r1282` holds the source patch, fixture and binary digests, run settings and raw timings.
