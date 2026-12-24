# R1536 · Measure load timing on the same executable

[R1534](r1534-deck-zoom-observation.md) and [R1535](r1535-equal-browser-panel-state.md) recorded different cue and display timings across code variants. This comparison measures how much those timings change when both sides run the same code.

## Same-build control

All processes use the same Mac Release executable and verify its digest before launch. The application and replay source match `main` at `ff807f83`. No process runs alongside a build, another replay or Instruments.

Each process walks 448 catalogue steps and opens the same 208-entry playlist. The browser starts at 346 points. The mounted Load slider selects the private 64-minute R1235 mix once and repeats the load three times. The playing deck keeps its four-second loop. The replay uses the scrolling detail renderer and a 512-frame audio buffer.

The immediate and 100 ms held settings match the archived comparisons. The mounted headphone cue has a 4 ms delay from just before slider release. It keeps the 16.67 ms limit. Each reply condition uses four pairs of processes. Each case label runs first twice per reply condition.

The first load is the first selection in its process. The Mac file cache can stay warm between processes.

## Timing scope

Compare the first load and the slowest repeat separately. Match each load ordinal when comparing the parts of headphone response. Measure the time to the main-thread handler, then the time from the handler to native acceptance. Measure the remaining time to the first changed block. Keep the first full waveform and the longest display interval through transport commit as separate measures.

## Same-build differences

The table shows the largest absolute difference across the four pairs in each condition. Each cell gives the first load and the slowest repeat from this Mac session.

| Music reply | Main CPU to pending mount | First changed headphone block | Display interval | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Immediate | 8.95 / 4.19 ms | 16.11 / 7.42 ms | 18.46 / 5.76 ms | 19.14 / 11.44 ms |
| Held | 7.54 / 2.67 ms | 11.59 / 2.07 ms | 9.13 / 6.24 ms | 12.58 / 3.88 ms |

All 64 loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 17,017,344 stereo frames with zero stream faults. All 64 early cues exceeded 16.67 ms.

## Where the cue time changed

| Music reply | Deadline to handler | Handler to native acceptance | Native acceptance to changed block |
| --- | ---: | ---: | ---: |
| Immediate, 32 loads | 24.37–45.23 ms | 3.02–4.38 ms | 0.15–12.60 ms |
| Held, 32 loads | 17.13–41.94 ms | 3.22–4.79 ms | 0.11–10.36 ms |

The callback gap that contained the cue deadline started at selection in all 64 loads. The cue handler also fell inside that gap in every load. The largest change between corresponding cue phases was in deadline-to-handler time for 22 of the 32 paired load ordinals. The first changed headphone block was the first block that adopted the native cue on all 64 loads.

Every held-reply cue changed the headphone output at least 47.45 ms before Music released the source. The main thread used at least 99.35% of the time from selection to pending mount in both conditions. Immediate replies took 23.43–49.17 ms from worker resume to main receipt. Held replies took 0.015–10.435 ms.

## Compare the archived trials

The settings match R1534 and R1535 byte for byte. The same-build comparison gives a reference for reading those results.

- R1534 delayed the worst held repeat cue by 3.47 and 10.25 ms in its recheck. The largest same-build difference was 2.07 ms.
- R1535 delayed the worst immediate repeat cue by 9.75 and 14.49 ms in its first comparisons. The largest same-build difference was 7.42 ms, and the recheck cue differences fell within that range. The original pair with the trial first increased the display gap by 11.32 ms. The largest same-build difference for that gap was 5.76 ms.

Keep both trials archived. Use the main-thread handler and the first changed block as separate measures when assessing the next layout change. The held results keep selection and pending layout in scope before the Music reply. The reported freeze, physical A10X acceptance and eight-hour set remain open.

`TestBuilds/r1536` retains the ordered replay logs, binary identity, phase checks and paired results. The repository check reports the same ten historical archive links.
