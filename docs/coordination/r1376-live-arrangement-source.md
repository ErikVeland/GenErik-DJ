# R1376 Keep live section displays with their recording

Music can replace a file under the same library ID. The opening waveform follows the replacement. [R1373](r1373-pending-music-waveform.md)

The app can save verified replacement sections and retain the earlier file. The live section display also needs to distinguish the two recordings. [R1375](r1375-arrangement-source-recovery.md)

The Mac regression plays the original file on one deck. It loads a same-length replacement on the other deck. It checks section colours, suggested cues and arrangement status. The test reads the original sections from disk in one case and from memory in the other.

All three checks failed in each baseline case. The replacement deck used sections from the original recording until its own analysis finished.

The display and its preparation tasks now use the library ID and decoded audio identity together. The replacement shows its opening waveform while it waits for verified sections. The test also checks the saved Music refresh format without a replacement flag. The peer deck keeps the original sections and its transport generation. Existing hotcue pads stay in place. Only the current recording can add automatic section cues to the shared pads.

A DJ can still edit sections on the deck that plays the original recording. The app saves those edits with the identity of that recording. The current section file stays intact. When Music returns to the original recording, the app uses the most recent matching file. A later shared analysis save keeps the reviewed sections.

## Focused Mac checks

All 11 focused tests passed across 16 cases. Both decks kept distinct sections once the replacement acquired its own verified audio identity. The original deck kept playing and the earlier section file stayed byte for byte. The iOS SDK parsed the nine changed application files.

## Private mix replay

Both versions used the same 64-minute mix from the R1235 handover and the same four-second peer loop. Each process walked 448 catalogue steps, then loaded the mix once and repeated the load three times. The browser either started closed or dismissed at selection. The test set the headphone cue 4 or 36 ms after selection. It kept the 16.67 ms deadline and ran each pair in both orders.

| Condition | Late cues, baseline | Late cues, revised | Worst response, baseline | Worst response, revised |
| --- | ---: | ---: | ---: | ---: |
| Browser closed, 4 ms | 8/8 | 7/8 | 33.50 ms | 31.21 ms |
| Browser closed, 36 ms | 4/8 | 2/8 | 32.50 ms | 24.89 ms |
| Dismissal, 4 ms | 7/8 | 8/8 | 31.28 ms | 36.00 ms |
| Dismissal, 36 ms | 1/8 | 2/8 | 24.51 ms | 27.71 ms |

The revised build took longer on the first cue in the initial dismissal pairs. It took less time on the first cue in the reverse pairs. The slowest revised repeat cue followed 27.72 ms from its deadline to native submission. The dismissal timing remains open.

All 64 loads kept the exact audio opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 15,242,240 stereo frames against the independent render. Peak sampled PCM was 96 MiB on both versions. Both versions reported zero read misses, missing frames and I/O errors.

`TestBuilds/r1376` holds the baseline failure, source patches, binary digests, run settings and replay logs. The reported freeze, live pool coverage, physical A10X response and eight-hour acceptance remain open.
