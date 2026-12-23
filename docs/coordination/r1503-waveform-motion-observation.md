# R1503 · Scope scrolling waveform motion updates

The scrolling waveform sent the current playhead through the artwork environment on every display frame. The artwork uses the tile and prepared strips until the track, tile or geometry changes.

The trial gives the native raster and Canvas offset their own reads of the shared clock. The artwork receives the stable clock reference and the deck position mode. The playhead, overlays and tile choice still use the same frame. The trial keeps the existing clock cadence, interpolation, seek and loop rules.

## Focused checks

Ten Mac Release tests passed. The mounted regression kept the same native raster while playback moved within a tile. A single display callback moved its layers to the expected position. Other checks exercised loop jumps, queued Sync, hotcues and browser handoff. The iOS SDK parsed both changed Swift files.

The offscreen Mac comparison matched all 12 portrait and landscape workspace captures and all ten waveform captures. It used the archived R1502 rendering control and the same fixed-playhead fixture.

## Private mix replay

The control uses R1502 at `3888962a`. Each Mac process loads the private R1235 mix from the mounted slider with the tablet browser partly open at 346 points. The other deck plays a four-second loop. Each process makes a first load and three repeats.

The headphone cue falls due 4 ms after selection. The software renderer uses 512-frame blocks and the 16.67 ms cue limit. Two pairs hold the Music reply for 100 ms. Two use an immediate reply. Each mode runs in both orders.

Each cell shows the change from the control in milliseconds for the first load and slowest repeat. Negative numbers mean a shorter wait. The cue column measures the first changed headphone signal. Display gaps cover selection through transport commit.

| Source and order | Native cue | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Held, control first | −5.41 / −2.28 | −1.28 / −5.65 | −7.93 / −1.59 | +12.43 / +5.75 |
| Held, trial first | −0.26 / −7.38 | +2.02 / −5.43 | +2.14 / −8.73 | −6.65 / −7.82 |
| Immediate, trial first | +8.72 / +1.77 | +14.84 / +3.38 | +16.13 / +3.82 | +9.07 / −0.35 |
| Immediate, control first | +6.42 / +3.30 | +4.18 / −1.21 | +3.69 / +3.03 | +6.91 / +5.32 |

Held replies brought the slowest repeat cue forward in both orders. Immediate replies delayed first native acceptance, the first headphone signal and the first full waveform in both orders. The first host layout started 7.61 ms and 5.57 ms later. Music had already resolved within 2 ms in all four first immediate loads. The longest peer display interval grew by 6.01 ms and 3.43 ms in those two pairs.

All 32 loads reopened the mix with 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,473,088 stereo frames with zero streaming faults. All 32 early headphone cues missed the limit.

## Immediate reply recheck

| Order | Native cue | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Trial first | +0.12 / −3.85 | +3.76 / −8.15 | −2.45 / −2.53 | +2.22 / −2.28 |
| Control first | +4.39 / −4.95 | +4.08 / −1.48 | +1.00 / −9.13 | +6.83 / −7.29 |

The first cues and waveforms again arrived later in both orders. The slowest repeat cues improved in both rechecks. The playing deck matched another 4,243,456 stereo frames with zero streaming faults. All 16 early headphone cues missed the limit.

## Decision

Remove the trial. It kept the waveform moving and matched the visible layout. It delayed the first headphone cue and full waveform in all four immediate comparisons. The clock observation and view changes ran together. The source of the extra wait before host layout remains open.

All 48 loads kept the playing deck exact. The cue deadline, reported freeze, physical A10X response and eight-hour set remain open. The tested patch, executable digests, settings, captures and raw logs are in `TestBuilds/r1503`.
