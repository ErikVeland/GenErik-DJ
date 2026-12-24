# R1566 · Hide the native catalogue at the closed tablet stop

The [R1565 profiles](r1565-waveform-bitmap-retirement.md) still showed native table work between the first host layout and cue entry. Native table stacks appeared in 33 of 291 running main-thread samples in the control. The tablet browser clips the native list when it closes, but the platform view remains visible to its own rendering system.

This trial sets the native scroll view or table to hidden only when the retained tablet browser is at its closed stop and a deck is active. It keeps the coordinator, cells and scroll offset. The table stops reporting scroll positions while hidden and resumes on reopen. The existing code still applies projection changes, row changes and controller reveal requests.

[R1421](r1421-closed-browser-opacity.md) tested SwiftUI opacity for the whole browser. This trial changes the native table view. It keeps the current browser and deck layout, search focus release and Load slider.

## Checks

Three Mac Release tests passed across four cases. The native list test scrolls, hides the mounted table before the queued callback, and reopens it at the same offset. It checks that reporting resumes when a new row reaches the top. The browser tests cover drag geometry and dismissal ownership. The iOS SDK type-checked the native table and parsed both changed application files.

The network-denied Mac replay uses the app and test source on `ddfab182` as its control. Each process walks 448 catalogue steps, opens the same 208-entry playlist and loads the authorised R1235 mix with the mounted tablet Load slider. The browser starts partly open at 346 points. Each process makes one first load and three repeats beside a four-second loop on the peer deck.

The headphone cue falls due 4 ms after Load release. The replay uses 512-frame software buffers and the 16.67 ms limit. Immediate Music replies and 100 ms holds both run in each order.

## Mounted replay

Each cell gives the first load and the slowest repeat in milliseconds. Cue time starts at the deadline. Waveform time starts at selection. The display interval covers selection through transport commit.

| Reply and order | Cue, control → trial | Display interval, control → trial | Full waveform, control → trial |
| --- | ---: | ---: | ---: |
| Held, control first | 40.69 / 52.08 → 43.53 / 47.75 | 41.00 / 48.31 → 40.76 / 43.61 | 120.73 / 113.81 → 123.01 / 113.61 |
| Held, trial first | 40.35 / 55.71 → 47.08 / 36.79 | 39.00 / 59.12 → 40.06 / 38.98 | 117.85 / 114.20 → 118.16 / 117.77 |
| Immediate, control first | 48.62 / 43.69 → 34.92 / 40.83 | 38.25 / 51.58 → 34.55 / 43.17 | 76.03 / 62.52 → 72.54 / 58.23 |
| Immediate, trial first | 39.78 / 60.33 → 43.65 / 44.17 | 37.01 / 51.20 → 37.97 / 45.26 | 81.76 / 72.07 → 81.80 / 61.41 |

The slowest repeat cue arrived 2.86 to 18.92 ms sooner in all four pairs. The worst repeat display interval fell by 4.70 to 20.14 ms. Both held-reply first cues took longer. The immediate-reply first cue moved in opposite directions with run order.

All 32 loads restored the exact mix, 388,443 waveform bins, 168 sections and eight cues. The peer matched 8,553,472 stereo frames with zero stream faults. All early cues exceeded 16.67 ms.

## Held-reply recheck

| Order | Cue, control → trial | Display interval, control → trial | Full waveform, control → trial |
| --- | ---: | ---: | ---: |
| Control first | 37.46 / 55.37 → 44.44 / 46.56 | 34.78 / 59.25 → 45.18 / 44.60 | 118.62 / 117.86 → 119.23 / 113.84 |
| Trial first | 42.77 / 47.64 → 44.16 / 40.84 | 36.13 / 43.10 → 41.34 / 34.33 | 119.30 / 123.77 → 120.18 / 125.02 |

The first cue took 1.39 to 6.98 ms longer across all four held pairs, including the recheck. The slowest repeat cue and worst repeat display interval improved in all six timed pairs. The 16 recheck loads restored the full waveform and matched another 4,276,224 peer stereo frames with zero stream faults. Every early cue exceeded 16.67 ms.

## Main-thread profile

A separate held-reply pair matched another 2,146,304 peer stereo frames across eight loads. Both profiled runs restored all 388,443 bins, 168 sections and eight cues. Every early cue exceeded 16.67 ms. The trial brought the first profiled cue forward from 52.96 to 31.46 ms. The slowest repeat went from 53.61 to 59.35 ms.

| Running main-thread samples across four loads | Control | Trial |
| --- | ---: | ---: |
| Selection to first host layout, all samples | 820 | 935 |
| Selection to first host layout, native table stacks | 0 | 22 |
| Layout return to cue entry, Core Animation commit stacks | 339 | 178 |
| Layout return to cue entry, native table stacks | 41 | 0 |

The trial shifted the observed native table work to before the first layout. It did not remove the delay before the first layout. The samples describe one profiled pair and do not give exact durations for each operation.

## Decision

Keep the current native catalogue on `main`. The repeat gains were consistent in the unprofiled runs. The first held-reply cue took longer in every pair. Archive the trial at local commit `b1e7cd0e`.

`TestBuilds/r1566` holds the tested source patch, binary digests, replay logs, trace exports and focused checks. The repository check found the same ten historical archive links. The reported A10X freeze, physical input response and eight-hour set remain open.
