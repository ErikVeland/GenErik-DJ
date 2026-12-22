# R1355 Start the saved waveform read independently of selection layout

The saved waveform read already runs on a serial background worker. The current load starts the task that submits the read on the main actor. The audio opening starts from a separate task.

The trial submits the saved waveform read from a utility task after the DJ selects a downloaded track. It uses the same file worker and the same checks. The main actor still verifies load ownership before it publishes the waveform. The deck can still take over an unfinished read when audio opens first.

## Verification

One Release executable compares both paths with the private 64-minute mix and the four-second peer loop. Each process walks 448 catalogue steps, then loads the mix once and repeats the load three times. The headphone cue falls due 4 ms after selection.

The browser either dismisses at selection or starts closed. The Music reply is immediate or held for 100 ms. Both dismissal conditions repeat with the run order reversed. The first load in each process starts with an empty in-memory waveform cache. The Mac file cache can stay warm.

The read trace records task start, file-worker start and finish, main-actor receipt and cache publication. The view trace records the pending view and the full waveform. The Mac uses an offscreen window and software audio output.

## Results

Each cell compares the current path with the independent task. Worker start, full waveform and first callback use the selection clock. The first changed headphone buffer uses the cue deadline.

| First load | Worker start (ms) | Full waveform (ms) | First callback (ms) | Changed headphone buffer (ms) |
| --- | ---: | ---: | ---: | ---: |
| Immediate, auto-dismiss, first pair | 15.84 → 0.28 | 50.57 → 47.13 | 15.95 → 17.14 | 18.27 → 16.07 |
| Held, auto-dismiss, first pair | 16.04 → 0.44 | 124.12 → 129.56 | 16.15 → 20.13 | 13.04 → 22.87 |
| Immediate, already closed | 20.97 → 0.32 | 63.22 → 52.04 | 21.19 → 19.94 | 17.86 → 23.25 |
| Held, already closed | 18.95 → 0.37 | 130.34 → 129.68 | 19.11 → 17.98 | 23.79 → 22.75 |
| Immediate, auto-dismiss, reversed pair | 17.95 → 0.30 | 58.35 → 53.91 | 18.13 → 18.58 | 18.25 → 18.93 |
| Held, auto-dismiss, reversed pair | 16.55 → 0.40 | 126.97 → 129.44 | 16.69 → 20.22 | 21.04 → 25.53 |

The current task started on the main thread in all six first loads. The trial task started on a worker. Both paths read and validated the waveform off the main thread. The trial read finished between 8.85 and 11.30 ms after selection, or at 11.41 ms in the reversed held pair.

The main actor received the trial waveform less than 0.04 ms before the first callback in every first load. The current path received it 7.05 to 31.04 ms after the callback. The first callback took longer in all four automatic dismissal pairs. In both held dismissal pairs, the native cue command took 3.51 to 3.90 ms longer.

With immediate replies, the trial published the verified waveform to the cache 22.57 to 32.86 ms sooner. The loaded view received all bins 3.44 to 11.18 ms sooner. With held replies, both dismissal pairs took longer to reach full coverage. No repeat load read the file again.

The trial reduced late buffers from 20 to 18 per 24 loads. The worst first buffer rose from 23.79 to 25.53 ms. The first buffer in the two held dismissal pairs took 4.48 and 9.83 ms longer. Keep the current task scheduling.

All four focused tests passed across eight cases. The iOS SDK parsed the trial source. All 48 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 11,850,240 peer frames. The stream reported zero read misses, missing frames and I/O errors.

The reported freeze, physical touch response and the eight-hour A10X test remain open. `TestBuilds/r1355` holds the exact patches, executable and fixture digests, and replay logs. The repository check reported the same ten historical broken links.
