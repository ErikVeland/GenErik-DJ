# R1540 · Stabilise the closed FX drawer input

The partly open browser resizes both decks when it closes. The existing drawer already keeps its last visible height. It still receives the new deck height as a view input while closed. [R1502](r1502-closed-drawer-height.md) · [R1539](r1539-held-dismissal-layout-profile.md)

The trial supplies a height while the drawer is open or in a partial position. SwiftUI can reuse the FX drawer when its model, deck, geometry and input gate match. The mixer keeps its existing content binding and uses the same geometry calculation. The existing presentation and cancellation paths still handle contacts.

## Drawer checks

Six focused Mac Release tests passed on both builds. They cover deck control geometry, panel replacement, input cancellation, source opening and exact-height waveform reuse. The iOS SDK parsed the changed source.

The offscreen check captured both drawers closed, open during a resize, and after reopening from a closed resize. The input gates followed the drawer state. The check selected a new effect with FX closed and verified the choice on reopen. All seven captures matched pixel for pixel between builds. To compare the captures, the check links the existing capture helper against each Release build.

## Mac replay

The control uses `main` at `2a28388c`. Each build scrolls 448 catalogue steps and opens the same 208-entry playlist. The mounted Load slider loads the private 64-minute mix once and repeats it three times. The browser starts at 346 points while the other deck plays a four-second loop.

Both builds run first in each reply condition. Music replies immediately or after a 100 ms hold. The replay schedules the headphone cue just before slider release with a 4 ms delay. The audio clock uses 512-frame blocks and the 16.67 ms limit.

Each cell gives the first load and the slowest repeat. Values show trial minus control in milliseconds.

| Music reply and run order | Main CPU to pending mount | Changed headphone signal | Display interval | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Immediate, control first | −1.99 / +0.37 | −4.40 / +6.61 | −9.66 / +3.76 | −3.96 / +3.36 |
| Immediate, trial first | −0.42 / +3.01 | −4.38 / +3.30 | +2.96 / +8.34 | −4.60 / +1.22 |
| Held, trial first | +2.99 / −0.47 | −0.03 / +1.29 | +6.37 / −1.94 | +3.48 / −3.68 |
| Held, control first | −2.60 / −3.21 | −0.59 / −3.67 | −5.57 / −9.28 | +1.67 / −2.60 |

The initial immediate pairs moved the first cue and first full waveform forward. Both delayed the slowest repeat cue and increased the worst repeat display gap. With held replies, the first cue changed by less than 0.60 ms in both comparisons.

All 32 loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,497,152 stereo frames with zero stream faults. Every early cue exceeded the limit.

## Immediate-reply recheck

Both build orders ran again because the initial pairs slowed the worst repeat cue and display interval.

| Run order | Main CPU to pending mount | Changed headphone signal | Display interval | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Trial first | −3.79 / +0.40 | +1.35 / −2.03 | −7.86 / −5.97 | −4.31 / +3.00 |
| Control first | +0.30 / +0.74 | +2.53 / −1.76 | +4.55 / −1.64 | −2.78 / −1.75 |

Both rechecks shortened the worst repeat cue and display interval. The first cue took longer in both. The 16 recheck loads restored the same preparation and matched another 4,254,720 stereo frames with zero stream faults. Every early cue exceeded the limit.

## Decision

Archive the trial. The first full waveform appeared 2.78 to 4.60 ms sooner in all four immediate pairs. The cue and display results changed direction on recheck. The same-build timing spread includes these first-waveform differences. [R1536](r1536-replay-repeatability.md)

`TestBuilds/r1540` holds both patches, executable digests, captures and replay logs. The repository check reports the same ten historical archive links. The reported freeze, physical A10X acceptance and eight-hour set remain open.
