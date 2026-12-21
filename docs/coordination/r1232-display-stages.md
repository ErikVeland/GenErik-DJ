# R1232 · When the A10X stopped updating the display

On build 418 the longest gap in each of four loads ended before the app asked Music for audio. Changing the decoder alone cannot fix those four gaps. The [saved replay](r1111-post-sync.md) alternated two Music sources for the same recording. It kept a loop playing on the other deck.

The Mac checked the saved reports during the gig hold. No new run took place on the iPad.

## Locate the first gap

Each row shows four selections in the same source order. Times are in milliseconds. The last two columns show maxima. All other columns show medians.

| Build and browser | Selection to mount | Mount to callback | Selection to callback | Longest load gap | Latest transport commit |
| --- | ---: | ---: | ---: | ---: | ---: |
| 416 closed | 31.11 | 12.15 | 44.75 | 88.91 | 227.15 |
| 416 expanded | 57.96 | 87.94 | 145.90 | 153.06 | 486.43 |
| 417 expanded | 65.77 | 53.85 | 118.89 | 135.78 | 314.00 |
| 418 expanded, clean run | 47.94 | 51.55 | 98.94 | 108.32 | 283.52 |

On 416 the expanded browser added 78.44 to 117.35 ms to the first callback. The paired median increase was 99.71 ms. The median increase after mount alone was 72.86 ms. The runs always used the closed browser first. They do not isolate cache or run order.

On 418 each longest interval began 3.23 to 7.17 ms before selection. Each ended at the first callback after the pending view mounted. The Music request followed 0.19 to 0.20 ms later. The largest gap in the whole run was 212.19 ms. It ended 1.79 seconds before the first mix selection.

### Follow one load on 418

Load 3 had the longest gap. The table shows elapsed time from selection. The app used thread 259 for the main thread.

| Event | Time in ms | Thread |
| --- | ---: | --- |
| Publish pending state | 0.36 | 259 |
| Mount pending view | 48.86 | 259 |
| Next display callback | 101.15 | Main |
| Request source | 101.36 | 259 |
| Resolve source | 120.04 | 259 |
| Start decoder | 129.85 | 79875 |
| Finish preview | 170.01 | 84755 |
| Reuse registration | 170.61 | 259 |
| Mount waveform | 207.47 | 259 |
| Request transport | 227.93 | 259 |
| Commit transport | 282.49 | 259 |

The later waveform update also needs a check. On 418 three gaps of 59.90 to 70.75 ms included the return from opening and the waveform mount. All four expanded loads on 416 had a similar gap. Three closed loads had one too. A separate 72.40 ms gap on the last clean load on 418 crossed the return from loading.

## Separate registration from display work

On 409 the longest transport delay was 16,401.79 ms on load 14. The app requested registration at 874.54 ms and requested the deck load at 16,232.69 ms. The report has no separate registration start or finish for that load. The longest display gap was 174.44 ms and ended at 169.88 ms.

On 20 of 24 loads the longest gap crossed selection and ended at the first callback after mount. The other four crossed the load and transport requests. On 414 all 24 longest gaps crossed selection. All 24 ended before the Music request.

## Match the saved main thread samples

Each trace sampled the Music loader twice. It also contained two groups of samples in the prepared track loader. The Mac compared the spacing between selections and both delays to the load request. Only one pair per trace matched all three intervals within 2 ms.

| Trace | Loads | Largest difference in ms | Samples with QuartzCore before mount | Samples with QuartzCore after mount to first callback |
| --- | --- | ---: | ---: | ---: |
| 409 warm409d | 11 and 12 | 0.59 | 1 of 124 | 49 of 213 |
| 414 warm414c | 3 and 4 | 0.78 | 0 of 121 | 88 of 180 |

The sample counts exclude 1 ms at each boundary. They show where layout and display work occurred. They do not measure the exclusive cost of any view. Both traces also contain header logo and cover lookups. The [artwork change](r1120-load-artwork.md) already moved the image reads and removed directory checks.

## Evidence and limits

The analysis matched the full opening fingerprint, 171,300,286 frames at 44,100 Hz and an active peer. It merged snapshots by selection time and checked the owner. Each report kept 16 loads and up to 32 playback gaps of at least 50 ms. The recorder kept the callback after the load ended.

The Mac matched each worst interval to a unique gap by duration and overlap with the load. Two intervals had no match. These were the first closed load on 416 and the first load in the separate end418 report. Neither contributes a gap location. The clean run excludes both other 418 reports.

The build records in `docs/testing/builds` identify 409 as `f285ef827`, 414 as `5bb7dacd5`, 416 as `3e69f0084` and 418 as `388b16de7`. See `TestBuilds/r1232` for the private scripts, `table.txt`, `aligned.txt`, `inputs.sha` and `profile.sha`.

The current source at `362113270` can open local audio concurrently with layout. Repeat both browser states after the hold. Measure the first callback and the waveform update separately. Check the physical controls, both screens, first playable audio and the peer loop.

The automatic runs recorded zero touches. A callback cannot prove visible presentation. The reported 13-second freeze and eight-hour acceptance remain open.
