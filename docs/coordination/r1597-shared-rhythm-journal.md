# R1597 · Save shared rhythm through the library journal

Each shared rhythm save encoded the full library. The app already uses a bounded journal for updates to local rhythm and saved waveforms. Shared rhythm now uses the same save path.

The worker prepares the changed recordings together. A full journal or an older library uses a full save on the background worker. The library actor checks the playback gate and current revision before commit. The existing match rules still check the exact audio identity and preserve user preparation.

The journal requires a regular library file. If a directory occupies that path, the full save reports the write error. The retained replies remain available for restart recovery.

## Private Mac replay

Both builds save four exact replies from the private archive into a copy of the 6,036-track library. The baseline rewrote 39.6 MB in 2.42 to 2.44 seconds. The revision wrote a 40 KB journal in 30 to 32 ms across both run orders. A full journal triggered the background full save in 2.25 seconds.

Every run reopened the same four results, covering 359,162,786 frames and 814,430 waveform bins. The manual grids, corrected keys and saved load event matched. The other library tracks matched too.

The separate restart replay forced a write failure after the catalogue received four valid replies and one crossed reply. After restart with networking denied, it reopened the valid rhythm and section data from the retained files. The retry skipped the four saved names. It rejected the crossed reply and removed the four pending files after a successful save.

## Verification

Five focused Mac Release tests passed across seven cases. The network-denied restart test also passed. The iOS SDK parsed the changed source.

Eight mounted R1235 loads restored all 388,443 waveform bins, 168 sections and eight cues per load. The playing deck matched 2,159,104 stereo frames with zero stream faults. All eight early headphone cues exceeded 16.67 ms. The first changed buffers arrived in 28.64 to 56.77 ms.

The repository check reported the same ten broken historical links. `TestBuilds/r1597` retains the tested source patch, executable digests, profile counts and offline replays.

## Browser dismissal evidence

The saved R1581 profiles contain 1,756 running main-thread samples between browser close and first layout. Of these, 1,708 include a SwiftUI graph update. The app frames cover deck observation, waveform raster release, controls and other views. No one view accounts for most of the time. Resizing both decks adds work while the browser state stays fixed. [Resize isolation replay](r1487-isolate-deck-resize.md)

The early cue deadline, reported freeze, live pool coverage and physical A10X acceptance remain open.
