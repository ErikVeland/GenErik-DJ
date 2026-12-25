# R1650 · Measure reuse of the Songs order when opening Playlists

[R1649](r1649-large-catalogue-dismissal.md) measured a 2.36–2.53 second wait for the playlist picker with 103,277 Songs rows. The picker waited for a second catalogue projection and title sort, even with the same order already on screen.

The candidate reused the Songs rows and row index when the catalogue, library, preparation hints, playlists and sort matched. Both requests needed an empty search and no selected group or suggestions. The worker prepared the playlist groups from the current catalogue and kept the controller row order. Selecting a playlist still resolved its members in playlist order.

The native membership check uses the index from the original catalogue projection. It preserves group eligibility if an older local track shares a native ID. The row index still resolves the same visible row.

## Mac Release replay

Each comparison uses the same saved playlist, the 64-minute R1235 mix and the four-second peer loop. The replay scrolls through 448 catalogue steps before it opens Playlists. It then uses the mounted Load slider once and repeats it three times.

The 103,277-row fixture runs at both browser heights. The 7,208-row control fixture runs with the browser partly open. Each comparison runs in both orders with a 100 ms Music reply hold, 512-frame blocks and the 16.67 ms Cue limit.

## What changed

| Songs rows and browser height | Control picker | Candidate picker |
| --- | --- | --- |
| 103,277, partly open | 2,453–2,603 ms | 87–96 ms |
| 103,277, expanded | 2,510–2,660 ms | 95–96 ms |
| 7,208, partly open | 142–197 ms | 78–93 ms |

The following table gives the change from the control in milliseconds. Each cell gives the first load and the slowest of its three repeats.

| Catalogue, browser and run order | First changed headphone buffer | Longest display interval | Full waveform mount | Transport commit |
| --- | --- | --- | --- | --- |
| Large, partly open, control first | −5.70 / +9.14 | +3.52 / +5.76 | +0.03 / +1.85 | +7.59 / +4.04 |
| Large, partly open, candidate first | −1.82 / +3.54 | −4.58 / −1.02 | −0.34 / −4.48 | −3.01 / −4.93 |
| Large, expanded, control first | −9.63 / −1.48 | +1.58 / −8.45 | +1.57 / +8.47 | +6.54 / +15.04 |
| Large, expanded, candidate first | −4.27 / −1.79 | −10.05 / −1.31 | +0.95 / +4.82 | −3.51 / +3.57 |
| Small, partly open, control first | −8.37 / −6.34 | −1.29 / −1.99 | −0.95 / +1.48 | −1.08 / +2.06 |
| Small, partly open, candidate first | −6.21 / +9.01 | −11.39 / +12.01 | −0.04 / −4.40 | −6.55 / −9.72 |

Archive the candidate at `225952c3` on `feature/r1650-reuse-playlist-picker-rows`. With the large catalogue, both partly open runs had a slower worst repeat Cue. Both expanded runs had a slower worst repeat waveform and transport commit.

All 48 loads missed the Cue limit and restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 14,460,928 stereo frames with zero stream faults. All 1,153 headphone buffers checked after the fade matched. Seven focused Release tests passed.

## Where the expanded handoff slipped

The candidate's slowest expanded repeat in each order was late in a different interval. The table gives elapsed time in milliseconds around the prepared source and the next load request.

| Order and source | Worker resume to main-actor receipt | Opening returned to load request | Load request to full waveform |
| --- | --- | --- | --- |
| Control first, control | 1.62 | 0.65 | 9.24 |
| Control first, candidate | 0.09 | 8.79 | 9.46 |
| Candidate first, control | 0.16 | 0.28 | 8.35 |
| Candidate first, candidate | 5.37 | 0.66 | 9.08 |

The recorded host layout calls overlapped each of the two candidate waits by at most 0.34 ms. [R1651](r1651-render-surface-handoff.md) traced both intervals on current main. It confirmed a render-surface wait and located slow draws in the peer detail waveform area.

`TestBuilds/r1650` holds both executable digests, the setup-only patch from R1649 and the paired results. The reported freeze, physical A10X response and the eight-hour set remain open.
