# R1111 · Post-sync A10X measurements, 19 December 2026

## Two separate delays

The earlier [observation cleanup stall](r1110-a10x-stalls.md) did not recur during these tests. After Music sync the catalog exposed two local entries for the same 64:44 mix. Both Music IDs were already linked to one saved track. Both openings had fingerprint prefix `0ff6b5db5`. Their playback revisions differed because each revision includes the Music ID and URL.

Build 409 registered the source again on every switch. Each new registration replaced the full waveform with a 22,050-frame preview. The next registration could wait for the library service to finish saving the previous history event. The service validated and encoded the whole library. The Time Profiler trace from 31 to 41 seconds contained 5,138 of 5,967 background samples in WorkspaceStore.save. The stack included LibraryService.record and ReplicaModel.enqueueHistory.

For revision `693bdd4b`, median transport acceptance took 11,455 ms. The other revision took 687 ms. In the longest load the app requested the deck load at 16,233 ms and committed the transport at 16,402 ms. The longest display interval in that load was 174 ms. The source opened on a worker thread. Selection, publication, opening return, registration request and transport acceptance ran on the main thread. Registration itself ran on the library service.

Build 411 accepts a linked source when the opening fingerprint, sample rate, catalog links and calculated playback revisions agree. Build 412 saves history separately when the track data has no pending registration. A full library save incorporates those events. The recovery test covers a shutdown between the full save and history cleanup.

## Paired replay

Each replay ran silently with Calling Africa looping on deck B. The browser expanded before each load. The harness checked loop state and generation before and after the load. Values are milliseconds from automatic selection, except for the display interval. The callback after mounting is a proxy for presentation. No physical touch events occurred.

| Build | Loads | Worst pending mount | Worst next callback | Worst transport | Worst display interval during load |
| --- | ---: | ---: | ---: | ---: | ---: |
| 409 | 24 | 70.3 | 187.3 | 16,401.8 | 208.7 |
| 411 | 4 | 76.7 | 160.2 | 572.9 | 163.8 |
| 412 | 4 | 54.8 | 128.2 | 510.5 | 132.1 |
| 413 | 4 | 53.7 | 175.4 | 432.8 | 181.3 |
| 414 | 24 | 72.6 | 159.4 | 486.8 | 166.6 |
| 415 | 4 | 64.5 | 149.4 | 334.4 | 151.7 |

Build 414 reused registration on 24 of 24 loads. The waveform mounted within 377 ms. Across the full replay the display gap reached 311 ms. Audio counters showed zero deadline misses, render failures, invalid timestamps or timestamp gaps for 91,476 callbacks. Short runs are screening checks. Only 409 and 414 used 12 passes through both sources. Both extended runs included profiling during part of the replay. The pre-sync 408 run used one source per pass.

## One-hour diagnostic from 409

The signed diagnostic used the shared code in f285ef827. Its source fingerprint was `1adbe6bba4d08455c2b6b8df2d1cebb4b3ce54c92766162e14b736d93e3d7abb`. The run started at 16:48:55 Brisbane time. The iPad recorded results at 17:49:58.

The 337,577 callbacks peaked at 5.174 ms with no deadline overruns, invalid timestamps, render failures or timestamp gaps. The recording dropped zero frames. The test failed on controls. Of 153,248 batches, 99,030 missed the control deadline. Maximum lateness was 147.2 ms. During playback 2,431 of 160,568 display intervals reached 50 ms. The longest was 163.2 ms. Including setup and shutdown the maximum was 907.6 ms.

The private evidence is in `TestBuilds/r1111`. See `warm409d.trace`, `hour409.json`, `display409.json`, `health409.json`, `end409-loads.json`, `all414-loads.json` and the individual reports. The combined files merge intermediate and final samples by selection uptime because each report retains only 16 recent loads.

[Library coverage](r1112-analysis-readback.md) remains incomplete. Audible output, physical touch, presentation timing and eight hours of continuous playback remain unverified.

## Browser comparison

Build 416 ran four automatic selections with the browser closed, then four with the browser fully expanded before each load. Both used the same Music IDs and loop. With the browser closed, selection to the first callback after pending mount peaked at 49.8 ms. With the browser open, it peaked at 151.5 ms. Worst display intervals during loading were 88.9 and 153.1 ms respectively. The browser transition contributed to the delay. It cannot explain all of it.

## Departure handoff

Build 417 retained the side controls under the expanded browser. The worst loading gap was 135.8 ms. Build 418 moved the stack at the two panel stops. The clean four-load replay peaked at 283.5 ms to transport, 101.2 ms to the callback after pending mount and 108.3 ms between display updates during load. The whole run peaked at 212.2 ms. No audio faults appeared in 3,139 callbacks. See clean418.json. A separate screenshot run confirmed browser and deck placement. The normal workspace opened at 18:24 Brisbane time. Both decks were stopped. Physical touch and eight-hour acceptance remain open.
