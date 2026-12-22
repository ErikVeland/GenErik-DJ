# R1367 Retain a ready waveform index without another view update

[R1325](r1325-waveform-index-handoff.md) let the loaded waveform use an exact cached index on its first draw. The view task still loaded that index from the cache and wrote it to SwiftUI state. This could redraw the same waveform after the handoff.

The trial captures an exact ready index when SwiftUI builds the view. The task retains that index for use after a cache trim. The view observes retained index changes when it needs an earlier preview or waits for a new index. The draw can still read an index that becomes ready after SwiftUI builds the view.

## Replay

The Mac uses the same 448-step catalogue walk, direct Music load command and private 64-minute mix as [R1364](r1364-selection-cue-deadlines.md). The other deck keeps its four-second loop. Each process makes one first load and three repeats. The software renderer compares 512-frame master buffers with an independent peer render.

The first comparison uses immediate Music replies and cues due 4 or 28 ms after selection. The second uses a cue due 18 ms after transport commit, with immediate replies or a 100 ms hold. Both comparisons use dismissal at selection and the browser already closed. They alternate version order.

## Cues during selection

Each cell gives the control first and the trial second. Native and headphone times start at the cue deadline. Full waveform times start at selection and mark when the full bins reach the view.

| Browser and deadline | First native cue (ms) | First headphone buffer (ms) | Worst repeat headphone buffer (ms) | First full waveform (ms) |
| --- | ---: | ---: | ---: | ---: |
| Dismissal, 4 ms | 15.82 → 12.23 | 21.07 → 17.10 | 19.95 → 23.79 | 58.72 → 54.37 |
| Already closed, 4 ms | 11.81 → 16.81 | 20.23 → 17.73 | 25.18 → 22.95 | 53.43 → 63.32 |
| Dismissal, 28 ms | 17.62 → 17.06 | 25.04 → 19.85 | 14.80 → 12.56 | 56.95 → 58.40 |
| Already closed, 28 ms | 21.85 → 18.92 | 27.86 → 19.18 | 17.97 → 16.45 | 62.49 → 59.21 |

All four first headphone buffers exceeded 16.67 ms on both versions. The trial added two late repeats with the browser closed at 4 ms and removed one with the browser closed at 28 ms.

## Cues after transport commit

| Browser and Music reply | First native cue (ms) | First headphone buffer (ms) | Worst repeat headphone buffer (ms) | First full waveform (ms) |
| --- | ---: | ---: | ---: | ---: |
| Dismissal, immediate | 1.54 → 16.33 | 12.12 → 17.60 | 13.54 → 10.79 | 51.46 → 52.50 |
| Already closed, immediate | 15.69 → 1.28 | 22.13 → 10.95 | 11.48 → 11.80 | 57.09 → 61.70 |
| Dismissal, held | 14.21 → 0.28 | 16.38 → 2.81 | 11.46 → 10.78 | 129.79 → 134.01 |
| Already closed, held | 13.81 → 12.06 | 18.72 → 21.17 | 8.97 → 12.06 | 135.95 → 132.73 |

All post-commit repeat cues met 16.67 ms. Both versions had two late first cues across the four post-commit conditions. The trial added a late first cue with immediate dismissal and removed one with an immediate reply and the browser already closed.

## Rechecks and decision

With the browser already closed and the cue due at 4 ms, the reversed first headphone buffer fell from 22.02 to 16.58 ms. All three repeats were late in each version. The two extra late repeats from the first comparison did not recur.

With immediate dismissal and a cue due after commit, the reversed first native cue rose from 12.33 to 15.99 ms. The first headphone buffer rose from 21.45 to 23.47 ms. Both exceeded 16.67 ms. The first native cue took longer in both run orders in this condition.

Across 40 loads per version, 16 cues were late in each version. The worst selection cue fell from 27.86 to 23.79 ms. The worst post-commit cue rose from 22.13 to 23.47 ms. Set aside the trial because the first cue after an immediate dismissal took longer in both post-commit pairs.

## Verification scope

Nine focused Release tests passed. The observation check kept a ready index through a cache trim and notified the reader when a missing index arrived. The tests also checked the pending preview, load ownership and exact index selection. The iOS SDK parsed the changed source.

All eight static deck images matched byte for byte. Seventeen of 24 decoded images matched across the full render set. Fourteen matched when the same control executable ran twice.

All 80 real-mix loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The software master matched 18,994,176 peer frames. The stream reported zero read misses, missing frames and I/O errors.

`TestBuilds/r1367` holds the trial patches, input digests, executables and raw replay logs. The reported freeze, physical A10X response and eight-hour acceptance remain open.
