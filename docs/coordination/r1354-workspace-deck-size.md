# R1354 Use the tablet workspace deck size

The workspace calculates the available width and both deck heights before it places the deck views. Each deck then uses a geometry reader to measure the space again. The trial passes the workspace size to the two-deck tablet views.

The trial keeps the same split, panel sizes and preview area. Both layouts keep the same gesture, clipping and accessibility modifiers. The phone, four-deck and standalone views still measure the proposed space.

## Verification

The focused render compares the two paths at normal and compact deck sizes. It checks the empty deck, the pending mix and the loaded deck with hotcue pads. The hosted dismissal check verifies both deck titles, the dock and the playing deck.

The Release replay uses the private 64-minute mix and the four-second peer loop. Each fresh process walks 448 catalogue steps, then loads the mix once and repeats the load three times. The peer headphone cue falls due 4 ms after selection.

Both paths run in the same executable. The browser either dismisses at selection or starts closed. Music replies immediately or waits 100 ms. An extra pair reverses the order for immediate replies with browser dismissal.

## Results

Each cell compares the deck geometry reader with the workspace size. The callback and waveform times start at selection. The first changed headphone buffer uses the cue deadline.

| First load | First callback (ms) | Full waveform (ms) | Native cue (ms) | Changed headphone buffer (ms) |
| --- | ---: | ---: | ---: | ---: |
| Immediate, auto-dismiss, first pair | 16.60 → 20.41 | 53.49 → 65.32 | 12.50 → 16.26 | 19.85 → 17.81 |
| Held, auto-dismiss | 17.49 → 15.15 | 127.20 → 128.98 | 13.37 → 11.01 | 13.86 → 14.27 |
| Immediate, already closed | 20.97 → 19.81 | 61.73 → 65.84 | 16.82 → 15.72 | 20.89 → 17.58 |
| Held, already closed | 21.41 → 18.28 | 130.25 → 128.61 | 17.21 → 14.11 | 24.05 → 14.88 |
| Immediate, auto-dismiss, reversed pair | 19.40 → 19.87 | 56.64 → 64.80 | 15.26 → 15.72 | 17.05 → 17.07 |

The first callback arrived sooner in three of five pairs. On first loads, worst host layout CPU before the callback fell from 3.85 to 3.64 ms. The worst first callback fell from 21.41 to 20.41 ms. The worst repeat callback rose from 20.68 to 21.82 ms.

The worst first changed headphone buffer fell from 24.05 to 17.81 ms. On repeats it fell from 27.44 to 24.72 ms. Late buffers fell from 18 to 15 of 20. The worst repeat native cue grew from 16.43 to 17.64 ms.

Both immediate dismissal pairs delayed the first callback and the native cue. Both delayed transport commit by more than 10 ms. The first pair delayed the loaded waveform mount by 11.69 ms. In the reversed pair the loaded view mounted at the same time to within 0.10 ms. The trial then took 8.24 ms to replace its opening preview. Keep the geometry reader.

All five focused tests passed. The renders matched at both sizes and all three load states. The iOS SDK parsed the trial source. All 40 real mix loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 9,865,728 peer frames. The stream reported zero read misses, missing frames and I/O errors.

The Mac records view updates and software buffer changes. Physical touch, the reported freeze and the eight-hour A10X test remain open. `TestBuilds/r1354` holds the exact source patches, binary and fixture digests, and replay logs. The repository check reported the same ten historical broken links.
