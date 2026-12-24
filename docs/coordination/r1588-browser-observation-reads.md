# R1588 · Check what the retained browser panes read

[R1587](r1587-first-graph-attribution.md) found four retained browser pane evaluations before the first layout. Three printed the incoming waveform's observation label. This check records the property reads directly before changing the browser.

## Check the SwiftUI label

A small Mac view reads only a browser visibility flag. A second view reads only a generic preview slot. Each view prints its SwiftUI change reason.

| Mutation | View evaluations | SwiftUI label |
| --- | --- | --- |
| Close the browser and set the preview in the same turn | Browser and preview | Preview slot on both |
| Set only the preview | Preview | Preview slot |
| Open only the browser | Browser | Browser visibility |
| Set the preview and close the browser in the same turn | Browser and preview | Browser visibility on both |

Both views printed the label of the last mutation when the writes shared an update. The browser only reads visibility. A label from the combined update cannot establish a dependency on the preview slot.

## Read the actual browser dependencies

The Mac diagnostic on `387b5eb5` logs the types and instances of deck values that each retained pane reads during its body evaluation. It records the writes during Load release separately. The mounted replay used the authorised 64-minute R1235 mix. It held the Music reply for 100 ms and ran four loads at each browser height.

The search bar, deck badges, playlist detail and recommendations each ran once before first layout in every load. The first three printed the waveform's `Optional<Track>` label. None of the four pane bodies read a deck value from the tracked storage. Each release published the preparing flag, the selected Music item and the pending waveform in that order.

The search bar reads browser visibility to clear focus, and the badges read it to stop their playback display. The playlist detail uses visibility in the recommendation task key. Preserve those effects. There is no browser waveform read to remove from these pane bodies.

## Check the focus observer separately

In a second small Mac view, the search view observes visibility to request focus release. A matching view puts that observer in a view modifier. Both focus release callbacks ran on each of two closes. The direct search body ran on both closes and both reopens. The scoped search body ran only on its initial mount. This checks the SwiftUI dependency boundary in isolation. The full browser and cue timings need their own check.

## Verification

Two focused Mac Release tests passed. The eight mounted loads reopened 388,443 bins, 168 sections and eight cues. The playing deck matched 2,131,456 stereo frames with zero stream faults. The temporary diagnostic logged values during the load. Its times do not measure a change in product performance.

`TestBuilds/r1588` holds both small checks, the exact Mac diagnostic patch, digests and logs. The app continues to use the R1585 waveform path. The early cue deadline, reported freeze, physical A10X response and eight-hour set remain open.
