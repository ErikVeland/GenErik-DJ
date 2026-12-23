# R1522 · Draw the scrolling beat grid with the waveform strips

[R1521](r1521-native-opening-handoff.md) found a render-surface wait during the Music handoff. The prepared scrolling waveform uses native image layers for its audio strips and a SwiftUI Canvas for beat lines.

The trial draws the beat positions into a one-pixel-high image. A layer stretches the row to the waveform height and moves it with the audio strips. A height change can reuse the row. Changes to the tile, grid, width or display scale replace it.

The preview Canvas and wide-zoom grid path keep their existing drawing method. Both paths use the same beat and bar widths, colours and opacity.

## Render checks

Nine focused Mac Release tests passed. The new test checks bar emphasis, horizontal motion, exact-height reuse and grid removal. The iOS SDK parsed the four changed source files.

All ten isolated audio-strip captures matched. The two expanded workspaces matched. The other ten workspace captures differed in beat-line columns. The largest difference in a colour channel was 13 of 255 in landscape and 2 of 255 in portrait.

## Private mix replay

The control uses the application and replay sources at `8ca765c3`. Each Mac process walks 448 catalogue steps and opens the same 208-entry playlist. The browser starts 346 points open. The mounted slider loads the private R1235 mix once, then repeats the load three times beside a four-second loop.

The cue is due 4 ms after the replay starts the Load gesture. The software buffer has 512 frames and the cue limit is 16.67 ms. Each cell gives the first load and the worst repeat in milliseconds. Values are trial minus control.

| Reply and order | Selection to first layout | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Held, control first | +0.75 / +0.96 | −3.32 / +0.75 | −4.19 / +1.59 | −10.35 / −0.03 |
| Held, trial first | −5.56 / −4.62 | −6.37 / −6.55 | −3.36 / −9.33 | +2.51 / +6.83 |
| Immediate, trial first | +7.19 / −9.62 | +13.71 / −10.29 | +12.04 / −11.99 | +6.71 / −12.81 |
| Immediate, control first | +3.43 / +2.25 | +11.88 / −0.89 | −0.35 / +4.50 | +2.45 / +2.08 |
| Immediate recheck, control first | +3.62 / +5.06 | +11.31 / +8.76 | +2.39 / +6.73 | +0.16 / +8.67 |
| Immediate recheck, trial first | +1.93 / −3.06 | −0.77 / −2.62 | +0.33 / −11.37 | +7.22 / −6.78 |

The first layout and first full waveform took longer in all four immediate pairs. The first headphone cue arrived 11.31 to 13.71 ms later in three of those pairs. With held replies, both first cues arrived sooner.

On the first immediate loads, the decoder finished the preview within 1 ms of the control. Main-thread receipt took 3 to 9 ms longer in the stage log. The first pending mount also took longer in all four pairs.

All 48 loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched all 12,717,568 stereo frames with zero stream faults. All early cues exceeded 16.67 ms.

## Immediate-reply profile

Time Profiler sampled another four loads on each build. The trial reached first layout 1.55 ms earlier in this pair. Its first headphone cue arrived 1.81 ms later and its first full waveform arrived 4.26 ms later. All eight early cues exceeded 16.67 ms. The playing deck matched another 2,127,360 stereo frames.

| Running main-thread samples | Control | Trial |
| --- | ---: | ---: |
| Selection to first layout, SwiftUI graph updates | 791 / 845 | 843 / 906 |
| First layout return to cue handler, RenderBox display | 27 / 174 | 30 / 185 |

SwiftUI graph updates occupied about 93% of running samples before layout in both profiles. The beat row drawing accounted for zero samples in that phase. RenderBox display still appeared after layout.

## Decision

Archive the beat row trial. The first layout and first full waveform took longer with immediate replies. The cue deadline, reported freeze and physical A10X acceptance remain open.

Local evidence under `TestBuilds/r1522` includes the exact patch, binary digest, captures, replay logs and traces.
