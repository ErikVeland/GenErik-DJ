# R1631 · Account for the first Cue budget

The native playlist path uses two host layouts before it delivers the first Cue. [R1624](r1624-browser-layout-owners.md) identified both native table and SwiftUI layout requests. This check measures how much time the two layouts can account for before another change targets either request.

The audit uses the 32 unmodified control loads from [R1629](r1629-load-contact-state.md) and [R1630](r1630-overview-cue-labels.md). Both used the same frozen Mac Release executable. Each mounted Load gesture loads the authorised 64-minute R1235 mix next to the four-second peer loop. Music holds its reply for 100 ms. The replay uses 512-frame audio blocks and schedules Cue just before Load release with a 4 ms delay.

## Time before Cue

| Measure | Partly open, 16 loads | Expanded, 16 loads |
| --- | ---: | ---: |
| Browser close to pending mount | 8.82–24.80 ms | 12.09–16.87 ms |
| Cue due time to first host layout start | 7.94–27.32 ms | 11.09–19.27 ms |
| Budget expired before first layout | 15 of 16 | 5 of 16 |
| First host layout duration | 3.84–7.26 ms | 2.92–7.18 ms |
| Second host layout duration | 0.78–1.53 ms | 1.16–2.32 ms |
| First Cue buffer above the 16.67 ms budget | 11.55–36.43 ms | 7.00–27.98 ms |

The browser close finished before Cue was due in 29 of 32 loads. The Cue handler started after the 16.67 ms budget in every load. Subtracting both measured layouts from the observed headphone timings still leaves all 32 above budget. This calculation holds the other phases and buffer timing fixed.

## Where the earlier work runs

The three [R1628](r1628-pre-dismissal-graph.md) high-frequency profiles use the same executable. They cover the expanded native playlist, the SwiftUI playlist and the native playlist with the Load spring off. Of 1,353 main-thread samples between browser close and pending mount, 1,345 include a SwiftUI graph update. The sample window omits 0.3 ms at each boundary.

The same interval contains 365 view body samples and 242 layout calculation samples. The categories overlap. The largest named app group was workspace and deck code in 68 samples. A specific browser, deck, control or waveform owner was absent in 1,202 samples. The profiles show the cost of the combined update. They leave the largest avoidable dependency open.

The before-Cue windows in all three profiles contain zero stacks with both observation cancellation and a native set copy. Keep the earlier A10X watchdog finding as a separate device investigation. [Saved device traces](r1267-observation-stack-audit.md)

Use the verified load path. Measure the work behind the graph update before pending mount before trialling another layout or drawing change. Use the later commit interval as a separate budget. Preserve the 16.67 ms limit and check the first changed headphone buffer as well as the handler.

`TestBuilds/r1631` holds the alignment scripts and the per-load phase and profile results. This audit uses saved Mac data. Physical A10X response, the reported freeze and the eight-hour set remain open.
