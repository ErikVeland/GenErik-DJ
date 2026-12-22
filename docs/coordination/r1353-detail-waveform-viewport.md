# R1353 Isolate detail waveform position by deck

The detail waveform and its grid and performance marks read the shared viewport dictionary. Moving either deck can invalidate those reads on both decks. The trial uses the per-deck viewport that already feeds the section header and overview markers.

## Comparison

The Mac compares both read paths in one Release executable. Each process walks 448 catalogue steps, makes one first mix load and repeats it three times. The peer deck plays a four-second loop. The replay measures the headphone cue due 4 ms after selection.

After the loads, the replay moves the viewport on the playing deck 12 times. It omits playback display refreshes during those moves. The hosted detail waveform must read all 12 peer positions. The probe records position reads on the parked deck. It then moves the parked deck once and checks that the new position reaches its own waveform.

The replay checks the highlighted song with an immediate source reply and a reply held for 100 ms. It also checks selection with the browser already closed. A fourth pair reverses the run order for the highlighted song with an immediate reply.

The viewport probe measures reads during view evaluation. Its CPU timer covers the viewport write and forced layout. The Mac uses an offscreen window and a software audio renderer.

## Results

All 48 playing-deck moves reached the detail view on each path. The parked detail view read its position 48 times with the shared viewport and zero times with the per-deck viewport. In all eight processes, the parked view read its new position when its own deck moved.

| Source and browser state | Worst viewport write and layout CPU by process (ms) | First callback after selection (ms) | First changed headphone buffer after cue deadline (ms) |
| --- | ---: | ---: | ---: |
| Immediate, auto-dismiss, first pair | 4.63 → 3.26 | 18.59 → 19.34 | 20.65 → 23.50 |
| Held, auto-dismiss | 3.76 → 3.27 | 17.15 → 18.44 | 15.07 → 14.79 |
| Immediate, already closed | 3.14 → 3.08 | 17.53 → 17.64 | 15.93 → 20.68 |
| Immediate, auto-dismiss, reversed pair | 4.10 → 1.93 | 18.82 → 18.89 | 24.45 → 21.68 |

Each cell shows the shared viewport followed by the per-deck trial. The first callback took longer in all four pairs. The worst repeat callback fell from 22.04 to 19.75 ms. The worst first queue interval before commit rose from 28.75 to 31.27 ms.

The first changed headphone buffer took longer in two of four pairs. With the browser already closed, it rose from 15.93 to 20.68 ms. Across all loads, the count over 16.67 ms rose from 11 to 13 of 16. Local `main` keeps the shared rendering path.

The 32 loads kept the exact audio opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 8,034,816 peer frames. The stream reported zero read misses, missing frames and I/O errors. Four focused tests passed, and the iOS SDK parsed the trial source. The original freeze, A10X response and eight-hour test remain open.

`TestBuilds/r1353` holds the trial patches, executable, fixture digests and replay logs. The repository check reported the same ten historical broken links.
