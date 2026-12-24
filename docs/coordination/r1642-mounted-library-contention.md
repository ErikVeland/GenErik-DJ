# R1642 · Load the retained mix through a busy library queue

The build 409 A10X report recorded 15.36 seconds between the registration request and the deck load request. Its longest display interval during that load was 174.44 ms. A separate profile showed playback history writes saving the full workspace. [Build 409 evidence](r1111-post-sync.md#two-separate-delays)

The [R1261 replay](r1261-retained-load-contention.md) reached Ready with the library queue held. This check uses the same queue hold with the current mounted playlist gesture. It measures host layout and headphone output.

## Replay

The Mac Release app source matches `4cd7e4a4` under `Replica`. The [R1639 test executable](r1639-isolated-browser-dismissal.md) adds the Mac dismissal replay markers. It uses the authorised 64-minute mix, the same saved playlist row and the four-second loop on the other deck.

The replay checks the partly open and expanded browser, in both run orders. Each process does one first Load and three repeats. The queue hold applies to the first Load of each held process. The replay keeps a 100 ms Music reply delay in both conditions.

The test enters the library service before it arms the Load slider. It holds the service until the deck reaches Ready. The test fails if the hold reaches its three-second timeout first. It then releases the queue and waits for the saved writes. Just before slider release, it schedules headphone Cue with a 4 ms delay. The response limit remains 16.67 ms.

## First Load in each run

Cue time starts when the signal is due. Full waveform and transport times start at selection. Each cell gives the free queue followed by the held queue.

| Browser and order | First changed Cue buffer | Full loaded waveform | Transport commit |
| --- | ---: | ---: | ---: |
| Partly open, free first | 48.00 → 44.24 ms | 120.05 → 118.68 ms | 137.58 → 135.57 ms |
| Partly open, held first | 52.28 → 22.00 ms | 118.69 → 118.02 ms | 132.55 → 135.65 ms |
| Expanded, held first | 31.05 → 28.08 ms | 118.66 → 119.37 ms | 135.39 → 137.51 ms |
| Expanded, free first | 36.12 → 33.83 ms | 119.32 → 119.54 ms | 136.81 → 135.37 ms |

All four held loads committed transport in 135.37–137.51 ms before the queue released. Each displayed all 388,443 saved bins in the pending deck 37.55–70.45 ms before source opening returned. This verifies the saved waveform and retained registration paths with the current mounted gesture under a simulated queue hold.

All 32 loads reused the registration and restored the saved grid, key, rhythm, 168 sections and eight cues. The peer matched 8,514,560 stereo frames with zero stream faults. All 795 headphone buffers checked after the fade matched.

All 32 early Cue responses exceeded 16.67 ms, including every run with the library queue free. Continue to use early Cue, layout and waveform timings to measure browser changes. The reported 13-second freeze, physical A10X response and the eight-hour set remain open.

`TestBuilds/r1642` holds the settings, checks and logs. The first launch could not apply the network-denied sandbox. The eight recorded replays ran inside that sandbox.
