# R1225 · Measure the cost of the loading indicator

The [previous comparison](r1223-dock-position.md) had 29 long gaps when the browser cleared a selection. Loads without a selection had 16. In four runs, clearing a selection added 0.49 to 0.82 ms to median layout CPU time.

## Isolate the controls

A temporary Mac test omitted one part of the interface at a time. The window settled for 350 ms before each selection. The second pass reversed the order. The test matched 32 loads per variant by command, position within each group of four and previous cue state.

| Part omitted | Median change in layout CPU time in ms |
| --- | ---: |
| Main waveform area | −1.88 |
| Loading indicator | −1.45 |
| Deck header | −1.00 |
| Opening waveform drawing | −0.97 |
| Browser detail header | −0.82 |
| Deck actions | −0.55 |
| Overview controls | −0.46 |
| Load slider | −0.41 |

The changes overlap. The full waveform area includes its controls and the opening preview. Omitting the loading indicator used less layout CPU time in 26 of 32 pairs. The trial kept the main waveform intact.

## Check the Play button

The dock trial drew a cyan ring around the existing Play symbol. It used a custom SwiftUI progress style on that button. The ring occupied 38 points including the stroke in a row at least 44 points high. The ring ignores touches. The code skips rotation when Reduce Motion is on. The renders did not test that setting.

The new Mac test checked the minimum dock height. It inspected Play and the ring while A prepared a track. It checked again while both decks prepared tracks and after they finished. The original indicator failed the new ring requirement in three places. This was a test of the new design.

All 12 focused tests passed on the trial. The renders showed the ring outside the triangle on each loading deck. Tests covered queued Play, cancellation, replacement during preparation and the loop on deck B.

## Repeat the full load

The timed builds excluded the component probe. The Mac loaded the 64-minute mix on A while B played a four-second loop. The retained library had 6,036 tracks and 7,208 Music entries. The test scheduled a cue on B at 4, 12, 20 or 28 ms. The runs matched the command, earlier cue state and delay for each pair. The cue interval ends at the SwiftUI callback.

### Saved registration

Each version ran first twice. Each column covers 192 loads. The library retained the same 168 sections and eight cues. Three first loads showed 50 bins at the first check. All repeats showed 388,443 bins. Each run ended with the full waveform.

| Mac measure in ms | Original median | Ring median | Original worst | Ring worst |
| --- | ---: | ---: | ---: | ---: |
| Layout CPU time | 10.67 | 10.34 | 16.40 | 14.30 |
| Pending view mounted | 6 | 6 | 14 | 11 |
| Opening returned | 13 | 12 | 26 | 17 |
| Cue response | 9.46 | 9.46 | 25.57 | 22.52 |
| Longest queue gap per load | 13.59 | 13.25 | 39.92 | 38.99 |
| Transport commit | 38.99 | 38.79 | 82.01 | 89.22 |

The ring used less layout CPU time on 118 pairs. Loads with a gap above 16.67 ms fell from eight to six. Gaps above that limit ending after commit fell from three to two. The 95th percentile of the longest gap rose from 16.24 to 16.34 ms.

Both versions missed two cue deadlines. The original missed twice at 4 ms. The ring missed once each at 4 and 12 ms. The second miss was load 25 in `runRingCycle3early17.log`. Its first layout took 9.85 ms. The 38.99 ms gap began at 12.04 ms and used 26.01 ms of main thread CPU time.

### First registration

The Mac then added the same recording to four new temporary libraries per version. The highlighted row used the detail command. B received a cue at 4 ms. The waveform and file caches on the Mac could still be warm.

All eight first registrations had a gap over 16.67 ms. The first audio read ended at 4 ms. The gaps began between 24.01 and 24.60 ms. The registration worker finished at 24 to 26 ms. The app requested playback at 26 to 29 ms. It requested transport at 42 to 45 ms.

| First registration, median in ms | Original | Ring |
| --- | ---: | ---: |
| Cue response | 10.36 | 9.82 |
| Longest queue gap | 19.99 | 19.64 |
| Main thread CPU time across that gap | 18.56 | 19.44 |
| Transport commit | 55.43 | 55.44 |

Of 20 repeats per version, the original had no long gaps. The ring had one at 20.42 ms. All cues met the deadline on both versions. All offline runs ended with zero missing frames, read misses and I/O errors.

## Decision

Keep the ring locally for the clear Play symbol and the small reduction in typical layout work. The measured cue misses remain. Trace the wait before transport after the first registration. Check both displays, Reduce Motion, touch during loading and audible playback on the A10X after the hold. These Mac measurements cannot establish first playable audio, visible frame times or the cause of the 13-second freeze.

Private logs in `TestBuilds/r1225` use 5cc51007d and the patch beside each log. See `partitions.txt`, `before.log`, `ring.log`, `ring-images`, `warm-pairs.txt`, `Ring-paired.txt`, `warm-tally.txt`, `fresh.txt` and `first-stages.txt`. Each replay checked its binary against the saved checksum.
