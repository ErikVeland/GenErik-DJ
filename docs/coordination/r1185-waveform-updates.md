# R1185 · Check the first selection and a parked waveform

The Mac trial stopped a parked marker from updating when the other deck moved. Delays increased during the load test. The app keeps its existing code. The replay and rendering tests changed.

## Check the first selection

The replay now uses the saved ID on the first load of a registered track. Earlier runs used the Music item for the first load on this route. A separate test stops after one selection. It observes the parked waveform until the pending file read finishes.

The highlighted row and the saved ID both showed 50 opening bins at the first check. In all four single loads the observer received a change. The model then exposed all 388,443 bins without another selection or gesture.

## Compare the same load

The Mac used [the prepared 64-minute mix](r1177-prepared-mix.md), 6,036 tracks, 7,208 Music entries and 69 playlists. The other deck played a four-second loop. A headphone cue on that deck fell due 4, 12, 20 or 28 ms after selection.

The new optional replay task follows the 33 ms playback monitor cadence. Each load had at least two updates through the write flush. The first can follow transport commit. A separate 8 ms main queue timer measured gaps.

Each version had 64 selections per route. The Mac ran the original code, the trial twice and the original code again. It reversed the route order for each pair of runs. The Mac also ran the private arrangement analysis throughout.

| Measure | Original | Trial |
| --- | ---: | ---: |
| Loads with a queue gap above 16.67 ms | 5 of 128 | 10 of 128 |
| Cue responses above 16.67 ms | 2 of 128 | 4 of 128 |
| Median queue gap in ms | 13.97 | 13.93 |
| 95th percentile queue gap in ms | 16.44 | 17.12 |
| Worst queue gap in ms | 19.02 | 21.93 |
| Worst pending mount in ms | 8 | 8 |
| Worst opening return in ms | 16 | 16 |
| Worst cue to handler in ms | 11.64 | 12.46 |
| Worst cue to SwiftUI in ms | 18.11 | 20.46 |
| Worst transport commit in ms | 47.50 | 46.78 |

All 256 cue changes reached SwiftUI before commit. Each load kept 168 aligned sections and eight cues. The offline renderer reported zero missing frames, read misses and I/O errors. All runs released the stream buffers.

The longest trial gap started at the first selection by saved ID. Layout took 6.70 ms of main thread CPU time. The thread used another 14.75 ms between the first audio block and the first timer callback. The slowest cue occurred on another load. It fell due at 12 ms and waited 12.30 ms for its handler.

Six long trial gaps crossed transport commit. Two original gaps crossed commit. The other three long original gaps started 73 to 81 ms after the first selection. Profile that first waveform read and the handoff separately. These results cannot identify the cause of the 13-second freeze.

## Check the trial

The trial gave each deck its own waveform position, marker and zoom state. Over 120 playback updates the parked marker received zero notifications. The original received 120. The playing marker kept all 120 updates.

The first trial lost a marker update when a stopped cue at 15 seconds returned to frame zero in Freeze. The audio stayed at zero. The revised trial observed the pending cue separately. The correct marker updated once. All 46 focused tests passed on this version.

## Check the colours

The old image test expected an orange chorus on an ungridded track. Both versions failed the same five checks. The test now checks for no ranges before grid resolution and two ranges with a 120 BPM grid. It checks the pink chorus from R1049 in the header and in the section waveform. Frequency mode keeps the pink header alone. The three waveform images matched byte for byte across versions.

## Evidence

The private files in `TestBuilds/r1185` use `f5b8be453` with the source patches beside the logs. The rejected change and its tests remain in `cursor-trial.patch`. See `before.log`, `coldBefore.log`, `exact.log`, `paired.txt`, `paired-intervals.txt` and the four `ClockOnce` logs. The timing runs use `Control`, `Verified`, `Recheck` and `Back` in that order.

All 17 focused checks passed on the retained source. The first single-load attempt stopped at the old repetition check. See `tabletDetailClockFresh.log`. The image failures remain in `colourBase.log`, `colourChange.log` and `grid.log`. See `unchanged.log`, `comparePalette.txt` and `kept.log` for the retained tests.

The Mac window ran offscreen. Check actual touch response, both displays, time to playable and audible continuity on the A10X after the hold.
