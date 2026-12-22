# R1423 Read the cue bank directly in the hotcue row

[R1422](r1422-deck-task-timing.md) measured up to 29.29 ms of waiting before the transport task started. The hotcue row reads the waveform-bearing track to get its ID. This trial reads the existing cue bank for the deck’s assigned track. It also applies pending button availability at the row. The row keeps its height, labels and contact cancellation gate.

## Checks

The Mac checks that waveform hydration leaves the trial cue reader unchanged. A cue change and track removal must still update the row. The hosted render covers both decks when the row is ready, pending and ready again. It checks that a pending load cancels a held pad.

Five focused tests passed across ten cases. All six row capture pairs matched pixel for pixel. The iOS SDK syntax check passed.

The timing replay uses one Release executable with a setting for each mode. It walks 448 catalogue steps and loads the private R1235 mix four times beside a four-second peer loop. Music replies immediately. Each mode runs first once with the browser already closed and once with the browser partly open. The cue falls due 5 ms after the deck request. The 512-frame software buffers keep the 16.67 ms cue deadline.

## Results

The table gives the slowest values across both run orders. The headphone times start at the cue deadline and end when the first changed buffer finishes.

| Browser at selection | Cue reader | First deck-to-transport wait | Repeat deck-to-transport wait | First headphone buffer | Late buffers |
| --- | --- | ---: | ---: | ---: | ---: |
| Closed | Current | 28.80 ms | 18.27 ms | 30.51 ms | 5/8 |
| Closed | Trial | 27.74 ms | 18.99 ms | 32.23 ms | 5/8 |
| Partly open | Current | 21.05 ms | 14.11 ms | 26.17 ms | 2/8 |
| Partly open | Trial | 22.00 ms | 13.55 ms | 25.17 ms | 3/8 |

With the browser closed, the trial shortened both first deck-to-transport waits by 0.25 to 1.06 ms. The first headphone buffers took 1.72 to 5.34 ms longer. In both pairs, the cue reached the native queue sooner and spent more time waiting for the next software buffer.

With the browser partly open, one trial repeat exceeded the limit at 17.12 ms. In that repeat, native acceptance took 7.32 ms. The matched current run took 7.22 ms to accept the cue and 8.14 ms to finish the changed buffer. All 32 cue commands reached the first eligible software buffer after native acceptance.

All 32 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 7,664,128 stereo frames with zero read misses, missing frames or I/O errors. The longest software render gap was 13.32 ms.

## Decision

Keep the current pad row. The closed-browser first loads still spent more than 27 ms between the deck and transport requests. The reported freeze and physical A10X response remain open.

`TestBuilds/r1423` holds the trial patch against `6515839e`, executable and fixture digests, pad captures and replay logs.
