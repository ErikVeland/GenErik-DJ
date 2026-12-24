# R1624 · Identify the second browser dismissal layout

The [R1623 baseline](r1600-verified-load-work.md#where-cue-still-waits) found two host layouts before Cue with the partly open and expanded browser. Both layouts in all eight saved Time Profiler loads ran inside the AppKit window display cycle. The second layout occurred while Music held its reply and before the first scheduled playback refresh.

An offline debugger pass used the Mac Release executable from `cd83fdd6`, the same 64-minute mix, the expanded playlist and a 100 ms Music reply hold. The probe followed layout invalidations on the same host while the peer deck played its four-second loop.

Three captures reached the second layout in the probe window. Each recorded three requests to lay out the same host again. Two passed through native view constraint propagation. One of those stacks includes `NSTableRowData` attaching a row to the retained playlist table. The third request came through a SwiftUI root graph update during host layout. The fourth capture did not resolve the same sequence under the debugger.

The table row can cause a layout request even after the browser clips it. The root graph also requests layout in the same interval. A request does not give the cost of a layout or show which request was necessary for it. The debugger interrupted Cue order on all four loads. Use the stacks for attribution and the uninterrupted replays for timing.

The iPad uses `UITableView`. The captured `NSTableView` and its constraint path apply to the Mac. An earlier Mac trial that hid the clipped table moved native table work before the first layout and delayed every first held-reply Cue. [R1566](r1566-clipped-native-catalogue.md)

## Check the role of the list

The same binary ran the expanded Songs browser with native rows and SwiftUI rows. The mounted slider loaded the same mix four times in each run. Every load had one host layout before Cue. With SwiftUI rows, the first changed Cue buffer took 10.82 ms longer and the first full waveform took 12.09 ms longer. Both runs kept the peer audio exact and restored the saved preparation. One paired comparison gives no basis to switch the list.

The uninterrupted native playlist replay selected the actual row and used the mounted Load slider. It recorded two layouts before Cue on all four loads. The first changed headphone buffer arrived 23.85 to 43.11 ms after Cue was due, above the 16.67 ms limit. The Songs and playlist routes have different selection setup and layout. Their results locate the delay in this playlist workload and give no isolated timing cost for the native list.

All 12 uninterrupted loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 3,124,736 stereo frames with zero stream faults. The 297 headphone buffers checked after fade matched their targets.

The playlist attempt with SwiftUI rows stopped before the first load. The lazy list reported an estimated document height. The replay picker required the height of all fixed rows. A second probe set the playlist occurrence ID directly. Opening a playlist hides its detail pane, and the row action opens it again. The direct selection left the pane closed, so there was no mounted Load action. Both attempts stopped before the app selected a deck. Preserve the normal row gesture for playlist comparisons.

`TestBuilds/r1624` retains the source and executable checks, the failed selection attempts, the debugger stacks and the uninterrupted replays. The reported A10X freeze, physical touch response and eight-hour set remain open.
