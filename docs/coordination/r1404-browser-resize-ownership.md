# R1404 Keep browser resize under touch control during a deck load

[R1374](r1374-browser-selection-dismissal.md) keeps a newer song highlight when an earlier load finishes. The same check allowed Music to dismiss the browser during a divider drag or after a new height settled. The dismissal closed the pane and cancelled the drag.

The standard workspace now includes its layout revision in the load's browser presentation. An active drag blocks automatic dismissal. A drag that starts or a height that changes after selection also invalidates that selection's dismissal. The load continues through waveform publication and transport commit. The normal dismissal still applies when the presentation, selection and layout stay current.

## Offline Mac checks

The focused test holds the Music source reply. It checks a drag already active at selection, a drag started while waiting, a drag that finishes before the reply and a height change made through the same path as the accessibility adjustment. It also tests the unchanged position. The baseline closed the browser in all four changed cases. All 16 focused cases passed with the fix, including queued Play and the waveform handoff. Both changed app files passed an iOS SDK syntax check.

The private R1235 replay walks 448 catalogue steps, starts with the browser half open and loads the 64-minute mix once before three repeat loads. The source waits 100 ms. The peer deck plays its four-second loop. Its cue falls due 4 ms after selection. The replay uses 512-frame software buffers and the existing 16.67 ms deadline.

The original dismissal closed the browser during all eight drags. The fixed build held the browser at 306 points through all eight commits and accepted another divider movement after every commit. An untouched browser still dismissed on all eight loads with the fix.

| Browser state and build | Slowest first callback | Slowest repeat callback | Slowest first full waveform | Slowest repeat full waveform | Late headphone buffers |
| --- | ---: | ---: | ---: | ---: | ---: |
| Held drag, baseline | 36.54 ms | 33.98 ms | 136.77 ms | 123.72 ms | 8/8 |
| Held drag, fix | 20.61 ms | 21.34 ms | 134.75 ms | 132.53 ms | 6/8 |
| Untouched, baseline | 39.40 ms | 44.71 ms | 131.83 ms | 122.43 ms | 8/8 |
| Untouched, fix | 40.59 ms | 43.95 ms | 135.81 ms | 122.43 ms | 8/8 |

The fixed path shortened the first callback during a drag in both run orders. The slowest repeat full waveform took 8.81 ms longer during a drag. All 32 loads matched the audio opening and reached 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 7,771,136 stereo frames with zero read misses, missing frames or I/O errors.

`TestBuilds/r1404` holds both builds, the fixture checks, the replay-only probe and both run orders. The reported freeze, cue deadline and physical A10X touch response remain open.
