# R1544 · Test asynchronous drawing for the pending detail waveform

[R1539](r1539-held-dismissal-layout-profile.md) found extra view updates and layer commits when the partly open browser closed. Its first layout samples included drawing the incoming waveform. This trial tests whether asynchronous Canvas drawing reduces that work while the deck waits for Music.

The trial applies only to the pending detail Canvas. Its source remains the prepared waveform, accepted beat grid and saved section colours. The [R1293 trial](r1293-overview-canvas.md) tested asynchronous drawing for the overview and found later cues in held-source loads.

## Mounted waveform captures

The Mac window test used the 388,443-bin R1235 mix waveform. The paired recording supplied a 39,484-bin saved waveform. The test captured the mix, the replacement, the cleared deck and the mix again. At both widths, 1,004 and 734 points, all four states matched the control pixel for pixel. Each capture follows a 150 ms settling interval.

Five focused Mac Release tests passed across 12 cases. They check beat spacing, section colours, hotcue layout, overview ownership and a replacement from Music. The changed file parsed with the iOS SDK.

## Private mix replay

The control is the Release executable from R1543. Each process scrolls the catalogue 448 steps. It selects the private 64-minute mix from a 208-entry playlist. The mounted Load slider makes one first load and three repeats. The browser starts at 346 points and the other deck plays a four-second loop.

Each Music reply mode runs once in both orders. The replay tests immediate replies and a 100 ms hold. Just before slider release, it schedules the mounted headphone cue with a 4 ms delay. The software buffer is 512 frames. The cue deadline is 16.67 ms.

The table shows trial minus control, in milliseconds. Each cell gives the first load and the slowest repeat.

| Reply and order | First layout duration | Cue handler wait | Changed headphone signal | Display gap | Full waveform |
| --- | ---: | ---: | ---: | ---: | ---: |
| Held, control first | −0.71 / +0.24 | −8.35 / −1.16 | −13.58 / +6.05 | −6.73 / −6.58 | −1.83 / +3.74 |
| Held, trial first | +0.33 / −0.20 | +4.73 / +0.31 | +6.13 / −0.20 | +8.01 / +6.29 | −0.93 / +0.75 |
| Immediate, trial first | −0.08 / −0.10 | +1.76 / −0.49 | +3.86 / +2.40 | −2.26 / +0.69 | −0.39 / −0.47 |
| Immediate, control first | −0.27 / +0.35 | −3.90 / +5.77 | −4.82 / +13.96 | −10.99 / +11.47 | −5.27 / +9.48 |

All 32 loads restored 388,443 waveform bins, 168 sections and eight cues. The other deck matched 8,495,104 stereo frames with zero stream faults. All 32 cues exceeded 16.67 ms.

## Decision

Archive the trial. The slowest repeat cue took 2.40 and 13.96 ms longer in the immediate pairs. The worst repeat display gap also grew in both pairs. First layout duration changed by less than 0.4 ms on repeats. The reported freeze, physical A10X acceptance and eight-hour set remain open.

`TestBuilds/r1544` holds the patch, executable digests, captures, matched timing results and replay logs.
