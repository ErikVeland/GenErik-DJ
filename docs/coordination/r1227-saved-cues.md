# R1227 · Restore saved cues while library files are busy

The [previous Mac replay](r1226-first-registration.md) found no sections or cues on the first load of a saved mix. The next load had both. That run lacked a trace of the saved file read.

## Hold the library queue

The original deck read shared a serial background queue with unrelated file operations. The new test held one operation on that queue. The deck had a valid file with two sections and a manual cue in slot 3. The original code failed both the section and automatic cue checks after two seconds. The manual cue survived.

The Mac then repeated the first failing command with the same 64-minute recording. The detail pane had no highlight. Deck B played the same four-second loop. Its simulated headphone cue was due 4 ms after selection on deck A. Each run covered 16 loads in the same order.

A temporary probe held the library queue before selection. It released the queue after the checks for arrangement version and cues. Each time below measures milliseconds from selection on the first load.

| Run | Transport commit | Read request | File read starts | Cues published | Check | Queue released | Sections / cues at check |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Original, free | 50.81 | 55.45 | 55.70 | 61.43 | 220.63 | Free | 168 / 8 |
| Original, held | 45.27 | 49.00 | 193.09 | 201.06 | 192.28 | 193.03 | 0 / 0 |
| Original, held again | 46.39 | 50.48 | 181.48 | 186.30 | 180.88 | 181.42 | 0 / 0 |
| Separate queue, free | 51.84 | 56.35 | 56.75 | 63.19 | 223.41 | Free | 168 / 8 |
| Separate queue, held | 47.40 | 51.54 | 51.60 | 56.21 | 202.44 | 202.48 | 168 / 8 |
| Separate queue, held again | 50.33 | 54.09 | 54.17 | 64.41 | 210.88 | 210.91 | 168 / 8 |

The original failed with both a full waveform and a 50-bin preview. In both cases the same local file supplied the missing data as soon as the queue ran. No new pool reply or second selection was necessary. This reproduces one cause of the symptom. It cannot identify which operation delayed the earlier untraced run.

The first held run also showed a second request at 163.18 ms when the full waveform arrived. Both reads ran after release. The first task found that SwiftUI had cancelled it. Only the second published cues. The revised held runs each needed one file read. A slow section file could still cause a second request.

## Separate file access

The deck and library now use a dedicated serial queue for saved arrangement files. Local preparation and shared analysis use the same queue for their file writes. This keeps these writes in order with deck reads. A section read can still wait for another section operation. The app keeps the existing priority, track checks, manual cue rules and playback protection.

The probe saw file reads and decoding on a background worker. Requests and publication ran on the main thread. The two revised held runs still had first-load queue gaps of 16.96 and 20.04 ms. The simulated cue response took 9.74 and 10.17 ms respectively.

## Verify saved analysis

The 21 focused Mac tests passed without the probe. These included the blocked queue test, manual cues, shutdown, protected playback, offline retries and grid alignment.

The storage replay used temporary libraries. The first pass combined rhythm and sections. The second requested sections first. Both orders matched [the previous results](r1224-pool-retry.md) across all six runs and 99 simulated record failures.

| Library | Existing deep results | New deep results | Tracks with sections | Tracks with usable cues | Usable cues |
| --- | ---: | ---: | ---: | ---: | ---: |
| Crates | 58 | 80 | 138 | 138 | 926 |
| Other set | 0 | 152 | 152 | 152 | 1,021 |
| Historical | 0 | 48 | 48 | 45 | 334 |

The crate copy still had 14 key flags, one grid flag and four preparation flags. It included 39 simulated registrations. The other set had no waveform files. Each of three historical recordings had a single section starting at the grid marker. That marker was the only installed cue. The [audit](r1201-effective-cues.md) correctly excluded it.

## Verify the mix without tracing

The Mac ran 96 load pairs with the library queue free. Both versions used the same 6,036 tracks, 7,208 Music entries and 69 playlists. Each command used the same selection state, cue delay and prior cue state. The versions took turns running first. No pool tests ran during playback.

| Mac measure in ms | Original median | Revised median | Original worst | Revised worst |
| --- | ---: | ---: | ---: | ---: |
| Pending view mounted | 5.00 | 6.00 | 7.00 | 7.00 |
| Simulated cue handler | 6.69 | 7.09 | 10.06 | 10.81 |
| Cue response in the observer | 8.23 | 8.61 | 13.83 | 16.01 |
| Transport commit | 37.62 | 38.35 | 53.96 | 48.48 |
| Longest main queue gap through writes | 12.11 | 12.49 | 19.03 | 23.15 |

Every load showed all 388,443 waveform bins, 168 sections and eight cues. The offline renderer kept the loop and reported zero read misses, missing frames and I/O errors. Every simulated cue met 16.67 ms. Both versions had two longer queue gaps. All four occurred on the first load in a process.

The revised 23.15 ms gap began at 10.99 ms. It used 22.87 ms of main thread CPU time. The app requested transport at 34.22 ms and committed at 48.25 ms. The deck only requests the saved arrangement after preparation clears. The other revised gap began after commit at 56.83 ms. It lasted 19.57 ms.

Keep the file change to restore saved cues during unrelated work. The timing results do not show an improvement in general UI response. Trace the first load before and after transport separately.

## Evidence and limits

The private files in `TestBuilds/r1227` use b225511f9 and the patch beside each log. The original binary for the untraced comparison used 7c58c7f48 with `r1226/prior.patch`. That patch matches the changes in `Replica` through b225511f9.

The original regression test failed in `baseline.log`. The first probe build failed because Swift rejected a thread check in an asynchronous function. The corrected probe used the platform thread check. See `before-report.txt`, `separated-report.txt`, `repeat.txt`, `validated.txt` and the two expected failures in `before1.log` and `priorAgain.log`.

The final checks are in `final.log`, `matching.txt`, `Files-paired.txt`, `checks.txt` and `saved.txt`. The traces record model publication. The Mac cannot establish when the iPad displayed the cues or responded to a physical touch. Verify both displays, audible playback, first playable audio and local pool adoption after the hold. The reported 13-second freeze and eight-hour acceptance remain open.
