# R1407 Keep the closed tablet browser stable through Play and Stop

At the closed stop, the two-deck tablet browser used the last open height during playback. Stopping the last deck collapsed the hidden frame to zero and disabled the controls. Starting the first deck restored the frame and enabled its controls again.

The browser now keeps its last open frame and control state across Play and Stop. The workspace clips the closed browser and blocks touch and accessibility input. Idle catalogue requests can still run. Live playback suppresses those requests while the browser is closed, with the existing exceptions for factory controllers.

## Play and browser layout

The private R1235 replay uses the landscape tablet layout on Mac. It opens the browser to 346 points, closes it and toggles playback six times. The baseline frame switched between 0 and 346 points. The updated frame stayed at 346 points across all six transitions. The browser extent remained zero. Each transition matched 5,120 stereo frames against an independent playback run.

Both candidate loads then played the incoming 64-minute mix in headphones while the peer loop stayed sample-exact. The provider reply waited 100 ms.

The first render samples matched at closed, expanded, partly open, dismissed and stopped. The animated reopen samples varied within the same build. After the animation settled, all 12 workspace captures matched across both tablet orientations. Reopen restored the partly open extent in each orientation.

The existing minimised-browser snapshot test failed in the initial baseline run. It reported a missing value in landscape and insufficient disk space in portrait. The paired render harness captured both window sizes. Five focused tests passed on the final source, including dismissal ownership, catalogue refresh and the playback activity policy. The changed Swift files passed the iOS SDK syntax check.

## Private mix load comparison

Each paired process walks 448 catalogue steps and loads the private mix four times. The other deck plays its four-second loop. The replay uses immediate source replies, 512-frame audio buffers and a headphone cue due 5 ms after the deck load request. The 16.67 ms deadline stays in force.

| Browser and build | Slowest first full waveform | Slowest repeat full waveform | Slowest first headphone buffer | Slowest repeat headphone buffer | Late buffers |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, baseline | 72.00 ms | 62.33 ms | 26.73 ms | 16.38 ms | 2/8 |
| Partly open, update | 73.18 ms | 59.78 ms | 17.12 ms | 17.15 ms | 3/8 |
| Closed, baseline | 72.61 ms | 50.36 ms | 34.25 ms | 22.34 ms | 5/8 |
| Closed, update | 72.28 ms | 50.64 ms | 25.14 ms | 22.96 ms | 5/8 |

The first headphone buffer arrived sooner in all four pairs. One more repeat missed the deadline with the browser partly open. These replay timings cover the mix handoff while the peer deck plays. The Play and Stop check measures the closed browser frame.

All 32 loads kept the matching source opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 7,656,960 stereo frames with zero read misses, missing frames or I/O errors.

Keep the stable closed browser frame. `TestBuilds/r1407` holds the source patches, executable digests, render comparisons and replay logs. The repository check reported the same ten historical broken links. The cue deadline, reported freeze and physical A10X response remain open.
