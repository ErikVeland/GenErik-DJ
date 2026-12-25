# R1643 · Keep exact waveform strips through a repeat Load

The scrolling waveform keeps a cache in its loaded view. The pending preview replaces that view during a Load. The next loaded view starts with an empty cache, even when it shows the same recording at the same size.

The handoff keeps one raster window with the deck while its loaded view is absent. Each active view keeps its existing drawing state. The next view uses the exact strips when the configuration and visible tile indices match. Different geometry, source or preparation still use the existing fallback.

The cache clears when the deck becomes empty or shows a load failure. An iPad memory warning clears the window during a pending Load.

The change keeps the pending preview, transport and touch ownership on their existing paths. The [R1460 height cache](r1460-exact-height-waveform-reuse.md) still controls previous-height reuse. The existing request still prepares its source and checks each strip. [Earlier source preparation trial](r1615-ready-raster-window.md)

## Mounted comparison

One Mac Release test executable can use the view-owned or deck-owned cache. The replay loads the authorised 64-minute mix beside the four-second peer loop. It uses the mounted native playlist and the same 512-frame audio blocks. The partly open browser uses an immediate Music reply. The expanded browser uses a 100 ms hold.

The test records when the loaded view mounts with all three exact visible raster strips. It counts raster requests before that mount and across the load. The full waveform availability marker still records when the loaded view has all saved bins. The two markers measure different stages of the handoff.

## First comparison

The expanded browser kept the same raster geometry between loads. The view-owned cache requested five strips on each repeat. The deck-owned cache requested zero on all six repeats. Both builds still requested strips on the first load.

The first comparison kept the active raster window in a shared observable object. In the two expanded orders, the slowest repeat exact raster mounted 19.78 ms and 1.11 ms sooner. The longest repeat display interval shortened by 8.73 ms and 4.16 ms. The slowest repeat Cue and the full waveform availability marker changed direction between orders.

The partly open browser changed the raster size. The first Cue took 6.36 ms and 9.22 ms longer, and both builds requested the same strips. The revised candidate transfers the window at view replacement and keeps strip publication in the existing local view state.

## Revised handoff

The expanded repeats again mounted with zero strip requests. The view-owned cache requested five on each repeat. With the partly open browser, the deck changed height and both builds still drew the required strips.

Times are deck-owned minus view-owned in milliseconds. Each cell gives the first load and the slowest repeat.

| Browser and order | Exact raster mount | First changed Cue buffer | Display interval |
| --- | ---: | ---: | ---: |
| Expanded, view first | +1.52 / −11.21 | −14.69 / −4.03 | −5.34 / +2.72 |
| Expanded, deck first | +4.98 / −8.77 | +7.94 / +0.90 | +6.51 / −1.03 |
| Partly open, view first | +1.86 / +9.15 | −7.45 / −4.92 | −4.95 / −5.46 |
| Partly open, deck first | +1.91 / +0.34 | −0.98 / +3.57 | +1.18 / −0.76 |
| Partly open recheck, view first | +0.80 / −17.59 | +3.89 / +0.89 | −1.00 / −5.25 |

Keep the handoff for exact raster reuse. The slowest expanded repeat mounted 8.77–11.21 ms sooner. First raster mounts took 0.80–4.98 ms longer. The first partly open pair had a slower repeat mount. The recheck reversed that result. The slowest repeat raster mount varied by 15.21 ms across the three partly open controls.

All 40 loads in the revised comparison restored 388,443 bins, 168 sections and eight cues. The playing deck matched 10,641,408 stereo frames with zero stream faults. All 976 headphone buffers checked after the fade matched. Every early Cue exceeded 16.67 ms.

Six focused Release tests passed across eight cases. They cover exact pixels through a loop jump, changed recording identity, previous-height limits, waveform preparation and peer audio. The clean Mac Release target built. The iOS SDK parsed the changed application files.

`TestBuilds/r1643` holds both candidate patches, the comparison logs and the exact raster mount checks. The first build reached debug-symbol generation and lacked permission to finish it. Its retry passed. The reported freeze, physical A10X response and eight-hour set remain open.
