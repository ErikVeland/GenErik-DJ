# R1550 · Coalesce native catalogue scroll reports

The native catalogue reports its top row after the platform finishes layout. The browser uses the report to remember the playlist position and request nearby artwork. The former code queued a main-thread callback for each changed row. If scrolling returned to the same row before those callbacks ran, each matching callback reported it again.

The trial gives the Mac and iPad tables one pending callback per table. It reports the latest row. Replacing the catalogue projection or restoring the playlist discards any pending row from the previous position.

## Mounted table check

An offscreen Mac table has 7,208 rows. One burst walks through 448 consecutive rows. Another alternates between two neighbouring rows for 448 updates before the main queue runs. Each version makes four runs per condition.

| Burst | Reports before | Reports after | Final row in both versions |
| --- | ---: | ---: | ---: |
| Consecutive rows | 1 | 1 | 449 |
| Alternating rows | 224 | 1 | 33 |

With alternating rows, the queue took 0.144–0.167 ms to reach the next callback before the change. It took 0.056–0.059 ms after the change. The probe counts reports with a callback that stores row numbers. It measures a burst of row notifications. Physical scrolling remains unverified.

## Focused checks

Three Mac Release tests passed. They cover fixed-row reuse, playlist position and browser dismissal ownership. They also verify that a new row replaces a pending report. The UIKit source type-checked against the iOS SDK. A test macro crashed the Swift compiler in the first build. The retry reads the pending closure before it calls it.

## Mounted private mix

The control runs R1549 at `e81bf071`. The trial applies the scroll report change to that source.

The native catalogue walks 448 steps before it opens the same 208-entry playlist. The partly open browser starts at 346 points. The mounted Load gesture selects the private 64-minute R1235 mix once and repeats the load three times. The other deck plays a four-second loop.

The mounted headphone cue falls due 4 ms after the gesture. The replay uses 512-frame audio blocks and the 16.67 ms cue limit. One comparison uses immediate Music replies. The other holds the reply for 100 ms. Both reply conditions run in both orders.

Each cell gives the first load and the slowest repeat. Times are trial minus control in milliseconds. Display gaps cover selection through transport commit.

| Reply and order | Headphone signal threshold | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held, control first | +9.98 / +1.86 | +10.32 / +4.76 | −1.34 / +4.14 |
| Held, trial first | +9.35 / −5.84 | −3.03 / +2.74 | +0.87 / −6.51 |
| Immediate, control first | −7.35 / +1.09 | +2.32 / +0.56 | +1.14 / −3.66 |
| Immediate, trial first | −7.30 / +5.52 | +1.48 / −1.63 | +4.17 / +1.87 |

The first cue arrived sooner in both immediate comparisons. It took longer in both held comparisons. The slowest repeat cue took longer in both immediate comparisons.

All 32 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 8,508,928 stereo frames with zero stream faults. All 32 early cues exceeded 16.67 ms.

### Held-reply recheck

The trial ran between two fresh controls. Its first cue signal took 48.27 ms. The controls took 42.65 and 50.69 ms. The slowest repeat signal took 50.61 ms, between the control times of 43.83 and 52.06 ms.

Two control repeats reached the audible threshold at 118.11 and 139.00 ms. The buffers with their first changed samples finished at 43.83 and 42.40 ms. The replay records both measures.

### Immediate-reply recheck

The slowest trial repeat took 51.58 ms to reach the cue signal threshold. The two controls took 48.19 and 48.75 ms. The trial took 64.88 ms to mount its slowest repeat waveform. The controls took 62.96 and 63.16 ms. The worst repeat display gap was 44.86 ms in the trial and 44.52 and 51.27 ms in the controls.

Both rechecks restored every waveform bin, section and cue. Across all 56 loads, the playing deck matched 14,905,856 stereo frames with zero stream faults. All 56 early cues exceeded the 16.67 ms limit.

## Decision

Archive the trial at `b56e19f6`. The callback count fell in the scroll burst. The slowest repeat cue took longer in all three immediate-reply comparisons.

`TestBuilds/r1550` contains the tested patch, binary digests, callback counts and replay logs. The repository check found the same ten historical broken links. The reported freeze, physical A10X acceptance and eight-hour set remain open.
