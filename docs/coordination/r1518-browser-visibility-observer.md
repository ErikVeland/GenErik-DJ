# R1518 · Observe browser visibility in the browser view

The [R1517 replay](r1517-browser-height-thresholds.md) found SwiftUI graph activity on both sides of the dock threshold. The tablet workspace reads `browserVisible` to synchronise the panel. It also reads the panel extent to lay out the decks and dock.

The trial observes visibility in the browser view. It applies the same panel update there. The workspace geometry still follows the panel extent. The load path still closes the panel before releasing search focus. The iOS SDK parsed the changed view.

Six focused Mac Release tests passed across 13 cases. The mounted test toggles visibility directly, requests full expansion through the model and closes the panel on load. The other tests check dismissal ownership, keyboard resize order, clipped selection and the closed slider.

## Replay

The control uses the application and replay source on `f8f7ca30`. Each process walks 448 catalogue steps and opens the same 208-entry playlist. The mounted slider loads the private R1235 mix once and repeats the load three times beside a four-second loop.

The browser starts at 346 or 692 points. The cue falls due 4 ms after the replay starts sending the Load gesture. The software buffer has 512 frames and the cue limit is 16.67 ms.

## Timed loads

Each cell gives the first load and the worst repeat for that measure. Values are trial minus control in milliseconds. The display gap covers selection through transport commit.

| Browser and order | Selection to first layout | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Partly open, control first | +2.49 / +8.53 | +6.05 / +13.98 | +4.38 / +17.24 | +3.77 / +11.38 |
| Partly open, trial first | +6.78 / +0.63 | −0.08 / +5.93 | +8.99 / +1.12 | +5.47 / −0.42 |
| Expanded, trial first | +5.79 / +7.95 | +10.84 / +16.89 | −1.14 / +15.45 | +2.78 / +9.46 |
| Expanded, control first | +5.55 / +2.10 | +4.54 / −0.44 | +14.63 / +6.57 | +8.30 / −1.45 |

The trial delayed first layout and the first full waveform in all four pairs. The worst repeat display gap also grew in each pair. Both partly open runs delayed the slowest repeat cue.

All 32 cues exceeded 16.67 ms. Every load kept the exact mix, 388,443 waveform bins, 168 sections and eight cues. The playing deck matched all 8,451,072 stereo frames with zero stream faults.

## Expanded-browser profile

Time Profiler sampled another four loads on each build. Before first host layout, SwiftUI graph work appeared in 492 of 519 running main-thread samples on the control. It appeared in 805 of 842 on the trial. The trial had more graph samples across the four loads. The traces cannot assign the increase to one view.

The profiled trial reached first layout 9.70 ms later on the first load. Its first cue arrived 16.96 ms later. One repeat cue on the control met 16.67 ms. The other seven profiled cues exceeded the limit. The playing deck matched another 2,102,272 stereo frames with zero stream faults.

## Decision

Archive the trial. It delayed first layout and the first full waveform at both browser heights. All 22 offscreen workspace and waveform captures matched. The cue deadline, reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1518` holds the exact patch, tested binary digest, captures, replay logs and traces.
