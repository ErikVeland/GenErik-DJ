# R1499 · Decode saved waveform bins into their final buffer

The saved waveform reader reserves the output array and appends one bin at a time. This change fills each position in the final array directly. It checks the header, dimensions, bin count, checksum and finite samples through the existing validation path. If a sample fails validation, the initializer reports how many bins it wrote before returning the error.

## Decoder comparison

The offline Mac probe compiles both decoder loops into one Release executable. It reads the private 64-minute mix's saved waveform into memory before timing. Both decoders verify the same 4,661,388-byte payload and recover all 388,443 bins. All three fields in each bin match the production reader bit for bit on every run.

The probe alternates the order of the two decoders. It warms both for eight pairs and measures 40 pairs. The test times validation and decoding together. File access and waveform display fall outside the timed interval.

| Decoder CPU | Control | Direct buffer |
| --- | ---: | ---: |
| Median | 3.117 ms | 2.356 ms |
| Maximum | 3.247 ms | 2.432 ms |

The direct buffer used less CPU in all 40 pairs. The median paired saving was 0.757 ms.

A second probe links the production decoder and repeats the comparison against the earlier loop. Median CPU time fell from 3.095 to 2.345 ms. The maximum fell from 3.143 to 2.419 ms. The production decoder used less CPU in all 40 pairs.

Eight storage tests and six waveform handoff tests passed in Mac Release mode. The storage checks include exact bin values, incomplete payloads, corrupt files, late non-finite samples, and rebuilding missing waveforms from verified audio. The iOS SDK parsed the changed source.

## Mounted replay

The control uses R1497. Each process walks 448 catalogue steps and loads the private mix once from the same 208-entry playlist. It then makes three repeat loads. The browser starts partly open at 346 points. The other deck plays a four-second loop.

Two pairs hold the Music reply for 100 ms and two use an immediate reply. Each reply mode runs in both orders. The mounted headphone cue falls due 4 ms after selection. The software block stays at 512 frames and the cue limit at 16.67 ms.

Each cell gives the first load and slowest repeat in milliseconds. Cue time starts when the cue falls due and ends at the first changed headphone buffer. The display gap covers selection through transport commit. Full waveform time starts at selection.

| Reply and order | Mode | Headphone cue | Display gap | Full waveform |
| --- | --- | ---: | ---: | ---: |
| Held A | Control | 39.93 / 50.14 | 40.84 / 47.45 | 130.72 / 113.90 |
| Held A | Direct buffer | 43.87 / 49.73 | 42.44 / 50.82 | 118.50 / 113.06 |
| Held B | Direct buffer | 28.90 / 46.15 | 26.68 / 42.31 | 120.76 / 113.00 |
| Held B | Control | 45.40 / 47.17 | 46.82 / 44.97 | 117.80 / 119.31 |
| Immediate A | Direct buffer | 51.35 / 41.82 | 41.68 / 45.59 | 81.73 / 57.94 |
| Immediate A | Control | 47.82 / 50.84 | 49.80 / 47.50 | 87.65 / 62.29 |
| Immediate B | Control | 47.11 / 50.01 | 45.47 / 47.36 | 90.32 / 68.64 |
| Immediate B | Direct buffer | 40.86 / 48.16 | 34.05 / 49.36 | 77.65 / 65.66 |

The slowest repeat cue arrived 0.41 to 9.02 ms sooner in all four comparisons. The slowest repeat full waveform arrived 0.84 to 6.31 ms sooner. First cues arrived sooner in two pairs and took longer in two. The first full waveform arrived sooner in three pairs and took 2.96 ms longer in Held B.

All 32 loads restored the exact mix, 388,443 waveform bins, 168 sections and eight cues. The peer matched 8,492,032 stereo frames with zero streaming faults. All 32 early cues exceeded 16.67 ms.

## Decision

Keep the direct buffer fill. It reduces CPU time in the storage decoder while preserving the waveform, file validation and repair path. The cue deadline, reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1499` contains the tested patch, decoder probes, executable digests, settings and raw replay logs.
