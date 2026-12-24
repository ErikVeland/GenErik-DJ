# R1534 · Keep waveform zoom updates on their own deck

## Immediate Music handoff

This analysis splits the 16 immediate handoff windows from [R1533](r1533-renderer-surface-waits.md) at pending mount. The bounds still exclude 0.20 ms at each end of the worker-to-main interval.

| Renderer | Graph updates before pending mount | Core Animation commit after pending mount | Mounted cue handler after pending mount |
| --- | ---: | ---: | ---: |
| Stationary | 113 / 116 samples | 88 / 123 samples | 30 / 123 samples |
| Scrolling | 93 / 97 samples | 77 / 107 samples | 20 / 107 samples |

The categories can share samples. Layout samples before pending mount include the decks and dock. After pending mount, the mounted cue also contributes work to the measured interval. The sampled stacks leave the original cause of graph invalidation open.

## Deck observation

The waveform zoom and Grid Edit zoom used shared dictionaries. A view that read zoom for one deck subscribed to changes across all decks. The trial uses the existing per-deck observation slots. An update publishes when the value or its load identity changes.

The focused check loads both decks through the model. It checks normal and Grid Edit zoom. Each case checks that a repeated value and a stale load identity publish zero updates. A valid change must update its own deck without notifying the peer observer.

Four Mac Release tests passed across 11 cases. They cover zoom, section header position, automatic Freeze and source opening during pending layout. The iOS SDK parsed the changed model.

## Private mix replay

The control uses the same Release executable as R1533. Its source matches `main` at `1ebb527c`. The trial changes the two zoom stores and adds the focused test.

Each offline process scrolls the catalogue 448 steps and opens the same 208-entry playlist. The mounted Load slider loads the 64-minute mix once and repeats the load three times. The other deck keeps its four-second loop.

The browser starts at 346 points. Both builds use the scrolling detail renderer. The replay schedules the mounted headphone cue with a 4 ms delay just before releasing the slider. It uses 512-frame audio blocks and keeps the 16.67 ms cue limit. Immediate and 100 ms held Music replies each run in both orders without Instruments.

Each cell shows the first load and the slowest repeat. Values are trial minus control in milliseconds. Negative values mean an earlier stage or a shorter interval.

| Reply and run order | Main CPU to pending mount | Changed headphone signal | Display interval | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Immediate, control first | −5.48 / +0.43 | −10.61 / +7.12 | −10.30 / +7.06 | −1.93 / +0.89 |
| Immediate, trial first | −0.23 / −1.99 | −8.13 / −6.68 | +2.22 / −5.39 | −1.35 / −0.99 |
| Held, trial first | +1.40 / +2.40 | +0.72 / +7.87 | +6.53 / −1.70 | −9.33 / −8.38 |
| Held, control first | +8.98 / −2.11 | +15.74 / −3.80 | +9.60 / +2.13 | −2.99 / −0.20 |

Both immediate pairs brought the first headphone signal forward. Both held pairs delayed it. The first full waveform arrived sooner in all four pairs. All 32 loads restored the exact recording, 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,485,888 stereo frames with zero stream faults. All 32 cues exceeded the limit.

## Held-reply recheck

| Run order | Main CPU to pending mount | Changed headphone signal | Display interval | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Trial first | +3.38 / +1.73 | +7.05 / +3.47 | +3.56 / +6.70 | +10.59 / −0.21 |
| Control first | −4.95 / +2.72 | −13.68 / +10.25 | −14.81 / +8.73 | +1.79 / +0.02 |

Both rechecks delayed the slowest repeat headphone cue and increased the worst repeat display interval. The first-cue result changed direction with run order. All 16 recheck cues exceeded the limit. All loads restored the saved preparation and kept another 4,241,920 peer stereo frames sample-exact with zero stream faults.

## Decision

Archive the zoom trial. The repeat regression appeared in both held-reply rechecks. The original freeze and physical A10X acceptance remain open.

`TestBuilds/r1534` retains the exact patch, executable digest, focused tests, replay logs and the R1533 stack analysis. The repository check reports the same ten historical archive links.
