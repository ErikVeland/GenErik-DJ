# R1500 · Cancel obsolete saved waveform reads

A replaced Music selection cancels its preview task. The saved waveform worker used to check cancellation before and after the read. Once the worker started decoding a payload, it finished every bin before it could serve the next request.

The first trial checks for cancellation after the file read and between batches of 4,096 bins. It releases the partial buffer and returns cancellation to the caller. The original cache file remains available for the next load.

The cache still validates the header, source dimensions, checksum and every decoded sample. The file read and checksum call each run to completion once they start. The cancellation checks bound the bin decoding that follows.

## Verification

The worker test holds a 12,288-bin fixture decode before its second batch. It cancels that task and lets it continue on the serial worker. The next request on the same worker reads all 12,288 expected bins. The cache file matches its original bytes.

Nine storage tests and six waveform handoff tests passed in Mac Release mode. The iOS SDK parsed the changed storage code.

## Decoder cost

The offline Mac probe uses the verified 388,443-bin waveform from the private mix. It compares the previous decoder with the production decoder. The complete decodes validate all 4,661,388 bytes and match every bin bit for bit. The probe alternates test order and times 40 pairs after eight warm-up pairs.

| Decoder CPU | Median | Maximum |
| --- | ---: | ---: |
| Previous complete decode | 2.356 ms | 2.416 ms |
| Complete decode with checks | 2.552 ms | 2.663 ms |
| Cancel before the second batch | 2.125 ms | 2.210 ms |

The probe injects cancellation after the first 4,096 bins. The decoder skips the remaining 384,347 bins. The median paired cost of the checks on complete decodes is 0.194 ms. These timings include validation and bin decoding. The probe reads the cache file before it starts timing.

## Mounted replay

The control uses R1499. Each process walks 448 catalogue steps and loads the private 64-minute mix once from the same 208-entry playlist. It then makes three repeat loads. The browser starts partly open at 346 points. The other deck plays a four-second loop.

Two pairs hold the Music reply for 100 ms and two use an immediate reply. Each reply mode runs in both orders. The mounted headphone cue falls due 4 ms after selection. The software block stays at 512 frames and the cue limit at 16.67 ms.

Each cell gives the first load and slowest repeat in milliseconds. Cue time starts when the cue falls due and ends at the first changed headphone buffer. The display gap covers selection through transport commit. Full waveform time starts at selection.

| Reply and order | Mode | Headphone cue | Display gap | Full waveform |
| --- | --- | ---: | ---: | ---: |
| Held A | Control | 42.06 / 51.40 | 48.46 / 47.97 | 123.37 / 114.61 |
| Held A | Trial | 51.56 / 56.12 | 43.08 / 50.78 | 124.78 / 116.00 |
| Held B | Trial | 38.32 / 51.14 | 40.77 / 49.60 | 117.22 / 113.17 |
| Held B | Control | 47.49 / 54.95 | 43.97 / 44.74 | 130.25 / 124.25 |
| Immediate A | Trial | 42.41 / 44.87 | 48.58 / 44.50 | 81.62 / 55.84 |
| Immediate A | Control | 51.05 / 49.56 | 47.80 / 49.05 | 83.10 / 66.90 |
| Immediate B | Control | 50.37 / 51.63 | 41.62 / 44.50 | 85.37 / 65.55 |
| Immediate B | Trial | 40.01 / 43.32 | 44.12 / 45.47 | 78.17 / 59.32 |

First and repeat cues arrived sooner in three pairs and took longer in Held A. In Held A, the first command reached native playback 1.52 ms later. The first changed headphone buffer took 9.50 ms longer.

All 32 loads restored the exact mix, 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,512,512 stereo frames with zero streaming faults. All early cues exceeded 16.67 ms.

## First trial recheck

The recheck uses the same held reply and puts the control first again. The first cue took 8.89 ms longer. The slowest repeat took 11.27 ms longer. The first full waveform took 0.18 ms longer. The eight recheck loads matched another 2,125,312 peer stereo frames with zero streaming faults.

The separate superseded-selection replay performed one Music lookup per burst. Each burst queued four obsolete requests and one current request. Both loads delivered the current recording to headphones. The master samples for the playing deck matched the reference.

## Cancel at read and validation boundaries

The second trial checks cancellation after the file read and after validation. It checks before allocating the output array. It uses the R1499 bin loop. When cancellation arrives during bin decoding, the worker checks again before it returns the result.

The revised worker test pauses just after validating the fixture. It cancels before the first bin and confirms that the next request reads the complete cache. Nine storage tests and six waveform handoff tests passed in Mac Release mode. The iOS SDK parsed the changed source.

On the same 388,443-bin payload, median decoder CPU was 2.348 ms for the control and 2.364 ms for the revised reader. The median paired cost was 0.019 ms across 40 pairs. Injected cancellation at the validation boundary returned in a median of 2.117 ms with no bin decoding.

The mounted replay uses the same playlist, peer loop, cue timing, block size and source reply order as the first trial. Each cell gives the first load and slowest repeat in milliseconds.

| Reply and order | Mode | Headphone cue | Display gap | Full waveform |
| --- | --- | ---: | ---: | ---: |
| Held A | Control | 46.65 / 54.67 | 51.28 / 50.42 | 121.73 / 117.20 |
| Held A | Boundary checks | 38.56 / 53.05 | 43.78 / 52.24 | 123.46 / 118.74 |
| Held B | Boundary checks | 40.16 / 47.03 | 37.31 / 49.97 | 117.43 / 116.35 |
| Held B | Control | 31.92 / 47.67 | 30.56 / 51.72 | 121.93 / 117.80 |
| Immediate A | Boundary checks | 44.44 / 46.07 | 39.26 / 41.24 | 81.83 / 57.31 |
| Immediate A | Control | 40.42 / 46.59 | 37.10 / 51.21 | 73.50 / 64.38 |
| Immediate B | Control | 50.08 / 52.22 | 46.81 / 49.34 | 82.31 / 61.14 |
| Immediate B | Boundary checks | 39.19 / 49.47 | 44.68 / 48.52 | 76.89 / 61.87 |

The slowest repeat cue arrived 0.52 to 2.75 ms sooner in all four pairs. First cue and waveform timings changed in both directions. All 32 loads restored the exact mix, 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,508,416 stereo frames with zero streaming faults. All early cues exceeded 16.67 ms.

The revised build also passed four superseded-selection loads with the browser expanded and closed. Each burst performed only the current lookup, reached headphones and preserved the peer audio.

## Decision

Keep the boundary checks. They stop an abandoned read before bin decoding when cancellation arrives during the file read or validation. The per-batch trial delayed first and repeat cues in the held-reply recheck. The cue deadline, reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1500` holds both patches, executable digests, decoder probes, settings and replay logs.
