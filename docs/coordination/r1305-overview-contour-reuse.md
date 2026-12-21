# R1305 · Test retaining overview waveform contours

Both matched R1304 traces sampled clipped waveform path construction while the first cue waited after transport commit. The trial retains one set of paths per deck overview. A redraw can reuse the paths when the sampled columns, scale, height and section bounds match. The overview discards them when it disappears. [Commit-relative cue replay](r1304-commit-relative-cue-replay.md)

## Isolated path preparation

The optimised Mac check used the retained R1235 waveform and 168 saved section bounds. Each draw processed 2,224 columns and 507 paths. The comparison rebuilt the sampled columns on each draw. It kept the graphics context and paint work outside the measurement.

| Thread CPU per draw | Original median | Trial median | Original longest batch average | Trial longest batch average |
| --- | ---: | ---: | ---: | ---: |
| No retained paths | 456.76 µs | 480.74 µs | 476.01 µs | 506.95 µs |
| Redraw with matching inputs | 472.25 µs | 119.81 µs | 542.61 µs | 141.07 µs |

## Rendering checks

Five focused Mac tests passed. They covered replacement of retained paths when the sampled waveform or clip geometry changes. The retained and uncached overview draws matched at 1×, 2× and 3× in sRGB bitmaps. The section colour checks also passed for decks A and B in normal, effects and Freeze views.

## Private Release replay

The Mac loaded the private 64-minute mix while the peer held a four-second loop. Each fresh process walked 448 catalogue steps, refreshed the catalogue after selection and made one first load and three repeats. The cue was due 18 ms after transport commit on every load. Both versions ran first once with an immediate source and once with a 100 ms source wait.

| Worst time | Original contours | Retained contours |
| --- | ---: | ---: |
| Immediate source, first cue | 21.02 ms | 19.24 ms |
| Immediate source, repeat cue | 1.97 ms | 2.33 ms |
| Immediate source, first queue gap ending after commit | 21.54 ms | 21.27 ms |
| Immediate source, repeat queue gap ending after commit | 16.89 ms | 17.31 ms |
| Held source, first cue | 17.64 ms | 20.64 ms |
| Held source, repeat cue | 2.01 ms | 2.52 ms |
| Held source, first queue gap ending after commit | 17.79 ms | 19.94 ms |
| Held source, repeat queue gap ending after commit | 17.65 ms | 15.74 ms |

Both builds recorded three late first cues in four loads. Every repeat cue met 16.67 ms. The first held pair improved from 17.64 to 16.25 ms. The second rose from 14.97 to 20.64 ms at the same offset.

## Contour reuse during loading

A separate Release diagnostic counted overview draws with at least 100 visible section bounds. It found one dense draw in each four-load run. Both drew 168 sections on the first load and missed the cache. The draws began 20.39 ms after commit with an immediate source and 20.25 ms with a held source. Both happened while the cue handler was waiting. The timed comparison excluded the counters.

Keep the current renderer. Repeated matching draws used less CPU in isolation. The measured handoff drew the full overview once per first load, and the paired first cues showed mixed results. The first dense draw and the surrounding graph and layer work remain open.

## Verification scope

All 32 timed loads and eight diagnostic loads kept the source opening, four-second peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. The repository check found the same ten broken links in the historical Traktor notes.

The Mac used an offscreen window and simulated input. The reported freeze and eight-hour A10X acceptance remain open.

`TestBuilds/r1305` holds the trial and diagnostic patches, fixture and executable digests, benchmark inputs and replay logs.
