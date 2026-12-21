# R1306 · Prepare the first dense overview on the waveform worker

R1305 found one dense overview draw per first load. The reuse trial missed on both draws. This check measures when the first draw can get its exact inputs. It then tries preparing those paths on the existing background waveform index queue. [Overview contour reuse](r1305-overview-contour-reuse.md)

## When the inputs arrive

The Mac loaded the private R1235 64-minute mix while the peer deck played a four-second loop. Each process walked 448 catalogue steps and refreshed the catalogue during each load. The first cold view and three repeat loads shared the same cue deadline of 18 ms after transport commit. The operating system could keep the audio and waveform files in cache between processes.

Two Release diagnostic runs identified the first overview with all 388,443 indexed bins and 168 section colours. The layout proposal and drawn size matched at 996 × 24 points. All times below are relative to transport commit, except the last two rows.

| First load event | Immediate source | Source held for 100 ms |
| --- | ---: | ---: |
| Full waveform index available to the overview | +0.47 ms | −93.45 ms |
| Overview body has all section bounds | +12.23 ms | +12.73 ms |
| Dense Canvas draw starts | +18.92 ms | +20.03 ms |
| Matching overview body to dense draw | 6.69 ms | 7.30 ms |
| Canvas commands for the dense waveform and section colours | 0.89 ms | 0.86 ms |

The held source gave the full index nearly 94 ms before commit. The first view with all section bounds still appeared about 13 ms after commit. Both dense draws began while the simulated cue waited. All six diagnostic repeats already had the section bounds in the pending overview. None drew the dense waveform again during the measured load interval.

## Worker trial

The Mac trial submits a waveform job when the view has the full index and layout bounds. It transfers immutable path copies and leaves the Canvas paint and section colours in place. The Canvas uses the original drawing path if the worker has no matching result. The shared worker keeps its background priority. The replay enables this path only for the dense overview.

Two separate verification runs used the prepared paths in the first dense draw. Both matched all three full contours and the clipped paths for all 168 sections against synchronous construction. The verification runs include the geometry comparisons. Their cue times are outside the paired timing result.

## Paired Release replay

Four pairs ran in alternating order with one first load and three repeats per process. Both modes used the same instrumented Release binary. The worker supplied all four first dense draws. The draw began 2.73 to 3.31 ms after worker submission. Canvas commands took 0.47 to 0.50 ms with the prepared paths and 0.88 to 0.94 ms with synchronous paths.

| Worst time | Synchronous contours | Worker contours |
| --- | ---: | ---: |
| Immediate first cue | 23.38 ms | 34.17 ms |
| Immediate repeat cue | 1.83 ms | 1.95 ms |
| Immediate first queue gap ending after commit | 20.90 ms | 26.38 ms |
| Held first cue | 19.02 ms | 18.30 ms |
| Held repeat cue | 2.45 ms | 2.10 ms |
| Held first queue gap ending after commit | 20.53 ms | 19.44 ms |

Both immediate first cues exceeded 16.67 ms in each mode. Late held first cues increased from one of two to two of two. All repeat cues met the limit. The worker took less time in Canvas. The worst immediate cue and queue gap grew. Keep the current renderer and investigate the rest of the post-commit graph, layer and host layout work.

## Verification scope

All 48 loads across the diagnostic, geometry and matched timing runs kept the exact source opening, four-second peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Four focused replay timing and load stage tests passed. The repository check found the same ten broken links in the historical Traktor notes.

The Mac used an offscreen window and simulated input. The reported freeze and eight-hour physical A10X acceptance remain open. `TestBuilds/r1306` holds the trial patches, replay logs and fixture and executable digests.
