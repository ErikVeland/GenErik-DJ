# R1446 · Bind waveform touch to the audio load

The incoming waveform can appear after its preview clears and before the audio renderer accepts the load. The outgoing transport can still own the deck during this interval. Waveform input must use the same load as the visible waveform.

The focused test holds the replacement at the decoded checkpoint. It checks the detail waveform and the overview while the peer deck plays a four-second loop. One contact ends during the hold. Another stays down through acceptance and a second contact joins it. A fresh contact then seeks the accepted track.

On `c4db41c5`, the first detail tap moved the outgoing playhead from zero to frame 44,100. The contact held through acceptance moved the incoming playhead to frame 88,200. The overview entered preview before acceptance and again when a second contact joined. That left the subsequent fresh seek at the wrong position.

Both surfaces now check for an unaccepted audio load as well as the existing pending Music preview. A contact that starts during that interval must lift before a new gesture can start. A fresh contact can seek once the waveform belongs to the accepted generation.

## Private mix replay

The Mac replay uses the private 64-minute mix, its prepared waveforms and the four-second peer loop. With the browser partly open and closed, the replay sends both kinds of tap during the decoded checkpoint on the second load. It checks the outgoing transport frame and the visible start position during that checkpoint. Separate processes time ordinary selection and headphone delivery.

Ten focused Mac tests passed across 22 cases. Both contact cases kept the outgoing frame, rejected the held contact across acceptance and let the fresh contact seek to the exact requested frame. The iOS SDK parsed the changed Swift files.

Both private contact replays kept the outgoing frame and the incoming start position during the checkpoint. The peer matched 1,986,048 stereo frames in those two runs.

## Ordinary handoff timing

The control and fixed build ran in both orders for each browser position. Each process made four selections. The cue fell due 4 ms after selection. Each table cell gives the current source first and the fix second. Waveform time starts at selection. Headphone time starts at the cue deadline.

| Browser | First full waveform, two pairs | First changed headphone buffer, two pairs | Late buffers |
| --- | --- | --- | ---: |
| Partly open | 72.78 to 72.31 ms and 76.28 to 73.27 ms | 36.02 to 44.18 ms and 45.78 to 35.42 ms | 8 to 8 of 8 |
| Closed | 70.47 to 78.48 ms and 72.55 to 66.32 ms | 31.93 to 29.85 ms and 29.32 to 26.56 ms | 8 to 8 of 8 |

All 40 loads across the contact and ordinary runs kept the exact mix opening and restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 9,923,072 stereo frames with zero read misses, missing frames or I/O errors. All 32 early cues exceeded 16.67 ms. The timing changes varied by browser and run order. The reported freeze, physical A10X response and eight-hour set remain open.

## Verify the merged source

GitHub `main` added the cover recommendation change during testing. The merge `9559c33c` passed seven focused tests across 16 cases. These include cover selection in both deck orders, catalogue refresh during playback, cached recall and the two waveform contact paths. The iOS SDK parsed the combined Swift source.

The merged source passed the private contact and ordinary replays in both browser positions. An extra closed-browser contact run also passed. All 20 loads restored the full waveform and preparation. The peer matched 4,956,672 stereo frames with zero read misses, missing frames or I/O errors.

The first closed-browser contact run recorded a 141.59 ms software display interval and a 21.59 ms software audio callback interval. The same run recorded a 91.96 ms main-queue gap during catalogue scrolling before selection. The repeat recorded maximum display and audio callback intervals of 52.68 and 19.14 ms. The measurements leave the display and callback timing work open.

`TestBuilds/r1446` holds the control failure, source patches, executable and fixture digests, Swift checks and private replay results for both source revisions.
