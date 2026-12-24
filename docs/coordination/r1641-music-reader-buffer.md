# R1641 · Measure a reusable Music reader PCM buffer

The Music asset decoder creates a Float32 format and PCM buffer for each reader packet. It then copies the packet into a second stereo array. The candidate reads from one reusable interleaved buffer and copies only the requested frames into the stream worker’s block. Mono samples still go to both output channels.

The buffer grows within the existing 32,768-frame limit. A seek clears its valid frame count before the next packet arrives. A failed packet copy also clears that count. The decoder retains its serial ownership and sample validation.

## Full recording read

The Mac Release probe used AVAssetReader on the authorised R1235 mix. Each run read all 171,300,286 stereo frames in 20,911 requests of up to 8,192 frames. Opening and seek samples matched in each pair. The opening also matched the direct file reader.

A separate parity check compared every decoded PCM bit and six seek requests against the control. It passed on the full R1235 mix and the existing 705,600-frame M4A fixture.

The table measures the CPU inside the full decoder reads. The comparison hashes the output after each timed read.

| Order | Control | Revised | Saving |
| --- | ---: | ---: | ---: |
| Control first | 663.61 ms | 119.47 ms | 544.15 ms |
| Revised first | 666.92 ms | 121.96 ms | 544.96 ms |
| Control first | 655.00 ms | 122.66 ms | 532.34 ms |
| Revised first | 659.61 ms | 120.01 ms | 539.60 ms |

The revised reader used 81–82% less CPU in these reads. This saves about half a second of CPU across the full 64-minute recording. Warm opening reads used 0.04–0.19 ms less CPU in the three pairs after the first process-wide open.

## Mounted Load gesture

One Mac Release test executable contains both readers. Its control matches the decoder at `9e8b0529`. The replay forces the asset reader for the same local mix, then checks the unmodified file path separately. Each run loads the mix four times through the native playlist while the other deck plays a four-second loop. The partly open browser uses an immediate Music reply. The expanded browser holds Music for 100 ms. Each setup runs in both orders.

Times are candidate minus control in milliseconds. Each cell gives the first load and the slowest repeat.

| Browser and order | First host layout | Opening read | First changed Cue buffer | Full waveform | Transport commit | Longest display interval |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Partly open, control first | +11.54 / −2.81 | +1.12 / −2.04 | +24.44 / +3.40 | +23.43 / −1.51 | +23.41 / +0.78 | +10.76 / +0.95 |
| Partly open, candidate first | −0.06 / −2.44 | −0.13 / −0.58 | +6.56 / −3.53 | +1.22 / −2.42 | −1.61 / −3.63 | +0.75 / −3.34 |
| Expanded, candidate first | +5.03 / −0.21 | +0.23 / −0.15 | +8.08 / −2.88 | +3.86 / −1.55 | +1.23 / −0.20 | +5.27 / +2.09 |
| Expanded, control first | −0.54 / +2.32 | −0.19 / −0.97 | +2.34 / +1.53 | −2.41 / −3.42 | −1.38 / −13.99 | −2.38 / +0.92 |

Keep the current reader. The slowest repeat full waveform arrived 1.51–3.42 ms sooner, while the first Cue buffer arrived 2.34–24.44 ms later in every pair. The candidate changes decode work, and browser work can delay Cue before Music opens. The replay gives no basis to count this CPU saving as a Load response improvement. All 32 asset-reader Cue buffers exceeded the 16.67 ms limit.

## Verification

Five focused Mac Release tests passed across nine cases. These cover exact mono and stereo reads, forward and backward seeks, opening samples, background waveform work and the peer deck. The iOS SDK parsed the candidate source.

All 40 mounted loads restored 388,443 visible waveform bins, 168 sections and eight cues. The peer matched 10,634,240 stereo frames with zero stream faults. All 981 headphone buffers checked after the fade matched. `TestBuilds/r1641` holds the candidate patch, binary digest, parity checks and replay logs. The reported freeze, physical A10X timing and eight-hour set remain open.
