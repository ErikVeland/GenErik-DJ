# R1297 · Defer catalogue projection while the tablet browser is closed

During a live load, the two-deck tablet workspace keeps the closed browser mounted so it can reopen in place. Catalogue changes could build a new song projection on the analysis worker and publish it on the main thread while the list was clipped.

At the closed stop, the retained browser now cancels its song projection request. The next open or drag uses the latest request. If the displayed projection already matches, the browser reuses it. Active factory displays and pending browser commands can still request an update while the panel is closed.

## Mac checks

The hosted request test verifies that closing cancels an active request. A track rename while closed starts no work. Reopening requests the new revision without rebuilding the parent. Three other focused checks cover deck header restoration, browser selection and search reuse.

The offscreen replay uses the private 64-minute mix, the saved catalogue and a four-second peer loop. It walks the list in 448 scroll steps before the first load, returns to the top and loads the mix four times per process. Immediately after each selection closes the browser, it republishes the saved catalogue to trigger a new revision. The test counts requests and results while closed and after reopening. The comparison runs both policies in the same executable with immediate replies and with an imposed 100 ms source hold.

Each run visited 3,594 distinct row backgrounds. The control began and published 16 projections while closed. The revision began and published zero while closed, then published each of the 16 new revisions on reopen. Both policies kept the peer loop, 388,443 waveform bins, 168 sections and eight cues on all 32 loads. The offline renderer reported zero read misses, missing frames and I/O errors. Six separate cold overview jumps matched 386,048 stereo master frames against the peer loop control.

| Worst measure | Project while closed | Defer until reopen |
| --- | ---: | ---: |
| Queue gap during the catalogue walk | 35.87 ms | 37.07 ms |
| Held source, first queue gap | 36.23 ms | 35.17 ms |
| Held source, repeat queue gap | 20.11 ms | 18.86 ms |
| Held source, first cue response | 3.65 ms | 8.61 ms |
| Held source, first transport commit | 145.04 ms | 143.16 ms |
| Immediate source, first queue gap | 35.45 ms | 35.11 ms |
| Immediate source, repeat queue gap | 17.01 ms | 17.29 ms |
| Immediate source, first cue response | 4.73 ms | 8.63 ms |
| Immediate source, first transport commit | 71.41 ms | 69.58 ms |

All simulated cue responses met 16.67 ms. In all eight processes, the largest first-load queue interval began at selection. Keep the deferral to avoid projecting a hidden list. The first selection delay remains open.

The catalogue revision was induced over the saved snapshot. The Music service, iPad controller behaviour, reported screen freeze and eight-hour set remain open. The repository check reports the same ten broken historical links.

`TestBuilds/r1297` holds the source patch, fixture and binary digests, focused checks, paired timings and cold jump results.
