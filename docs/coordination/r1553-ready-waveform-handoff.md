# R1553 · Check the control yield on a ready native reload

The slowest repeat waveform in the dock texture trial mounted later after the Music opening returned. The stage logs put more of that wait before the queued playback task started. [R1552](r1552-dock-bevel-textures.md)

The direct Music load normally yields before it requests the deck update. This gives queued controls a turn. The playback task still owns publication of the loaded deck. [Original cue handoff](r1200-cue-handoff.md)

The trial skips the earlier yield only when the same accepted recording is on the deck and the complete saved waveform is ready. It checks the saved waveform against the same source, configuration and reference as the requested track. It checks cancellation and selection ownership before it requests the load.

## Mounted replay

Both paths use one Mac Release executable from `c80c1423` with the trial patch. The Mac replay can force the original yield. The mounted slider starts with the browser partly open at 346 points. It selects the authorised 64-minute R1235 mix once and repeats the load three times while the other deck loops.

Each process walks 448 catalogue steps and opens the same 208-entry playlist. The early cue falls due 4 ms after the Load gesture. The handoff cue falls due 5 ms after the deck request. Two additional runs use a fixed 48 ms cue after selection to check the same timing across both paths. The render uses 512-frame blocks and the 16.67 ms cue limit.

## Replay results

The trial skipped the yield on all 21 ready repeats. Every first load kept the yield. In both immediate early-cue pairs, the repeat opening-to-request wait went from 2–11 ms to less than 1 ms. These stage marks use whole milliseconds. The longest wait from opening to the full waveform fell by 4.53 and 8.52 ms in those pairs.

The table shows how skipping the yield changed the slowest repeat in each pair. Positive values show a longer wait. Full-waveform time starts at selection. The display measure covers selection through transport commit. Cue time starts when the cue falls due.

| Cue and reply | First changed cue buffer, ms | Full waveform, ms | Longest display gap, ms |
| --- | ---: | ---: | ---: |
| Early, immediate, control first | +6.32 | +0.37 | +8.87 |
| Early, immediate, trial first | +0.63 | −3.86 | +1.99 |
| Early, held, control first | −1.91 | +1.65 | +7.25 |
| Early, held, trial first | +1.67 | +0.33 | +0.67 |
| Handoff, immediate | −1.11 | −2.87 | −8.78 |
| Handoff, held | −6.06 | −0.67 | −3.12 |
| Fixed 48 ms, immediate | −6.32 | +7.73 | +4.27 |

All 32 early cues exceeded 16.67 ms. For the handoff cue, the changed buffer missed the limit in seven of eight control loads and five of eight trial loads. The audible threshold missed in seven control loads and six trial loads. In one held trial repeat, the signal changed by 12.79 ms and reached the threshold at 110.43 ms. The reference was already audible in the first changed buffer.

At a fixed 48 ms after selection, three control loads and one trial load missed the first-buffer limit. The full waveform and display gap grew in the slowest repeats. A cue tied to the deck request moves with that request, so the fixed-time pair checks the same point after selection.

All 56 loads restored 388,443 waveform bins, 168 sections and eight cues. The looping deck matched 14,892,544 stereo frames with zero stream faults. The mounted replay renders the direct Music stream offline. [Streamed fallback check](r1549-streamed-fallback-worker.md)

## Focused checks

Five Mac Release tests passed across seven cases. They check the first load and ready repeat, waveform identity after source replacement, load ownership, browser dismissal and peer audio. The two changed application files parsed against the iOS SDK.

## Decision

Keep the existing yield on `main` and archive the tested patch at `a002ef1b`. Skipping it made the early display gap longer in all four pairs and delayed the slowest repeat early cue in both immediate pairs. The cue limit, reported freeze, physical A10X response and eight-hour set remain open.

`TestBuilds/r1553` holds the exact patch, binary digest, focused test logs and mounted replay results. The repository check found the same ten historical broken links.
