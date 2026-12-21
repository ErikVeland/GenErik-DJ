# R1215 · Skip the outgoing waveform when the new preview takes its place

A Music selection cleared the highlight, closed the library and replaced the deck. SwiftUI also asked the outgoing waveform for its drawing on the same update. The old drawing built a second waveform and its cue overlay. The playing deck did not rebuild its waveform.

The outgoing drawing now checks the pending selection on its own deck. The parent still shows the new preview. No changes apply to the touch surfaces, the audio path or the other deck.

## Separate the layout steps

A temporary Mac probe split the steps in three ways. Each run used 16 loads. With the library already closed, the pending deck still took about 9 ms of layout CPU time. A separate trace showed a change of identity on the outgoing view.

The original built two waveform views on all 45 repeats. The revised code built one on all 45. The first load in each run had no outgoing waveform. The timed comparison excluded the probe.

## Compare the complete load

The [Mac replay](r1214-load-observers.md) kept the pads open on A and a four-second loop on B. It used the saved 64-minute mix, 168 sections and eight cue suggestions. Each version ran 192 loads with a headphone cue due on B 4 ms after selection.

| Mac measure | Original median | Revised median | Original worst | Revised worst |
| --- | ---: | ---: | ---: | ---: |
| First layout CPU time | 12.68 ms | 12.27 ms | 19.00 ms | 19.50 ms |
| Cue due to SwiftUI callback | 12.48 ms | 12.09 ms | 19.25 ms | 20.53 ms |
| Main queue gap | 15.79 ms | 15.27 ms | 23.11 ms | 22.87 ms |
| Pending view mounted | 7 ms | 7 ms | 14 ms | 13 ms |
| Source open | 15 ms | 14.50 ms | 22 ms | 22 ms |
| Transport commit | 44.76 ms | 44.02 ms | 54.23 ms | 58.42 ms |

The first 96 pairs had 46 long queue gaps on the original and 34 on the revised code. Both had eight late cues. The other 96 reversed the order. Both had 37 long gaps. Late cues fell from eight to six. A long gap or late cue exceeded 16.67 ms.

The second and third playback updates had 96 more loads per version. All cue responses stayed within 11.53 ms. The original had 50 long gaps and the revision had 48. First layouts over 16.67 ms rose from nine to 19 in these runs. In the early cue runs they fell from 20 to ten.

## Check new registrations

Each version used four fresh workspaces. Each run gave the same local audio a new Music ID in the test catalogue. It loaded that item once and reused it five times. The opening fingerprint and frame count matched on every load. The host file cache could stay warm.

| Test | Original median commit | Revised median commit | Original long gaps | Revised long gaps |
| --- | ---: | ---: | ---: | ---: |
| Four new registrations | 60.61 ms | 60.93 ms | 3 | 4 |
| Twenty repeats | 40.22 ms | 38.76 ms | 6 | 4 |

Registration took 15 to 20 ms from request to adoption. The first load had two late cues on the original and three on the revision. The repeats had none.

Across 312 timed loads per version, 142 original loads and 127 revised loads had long gaps. The Mac recorded 18 late cues before the change and 17 after. The offline renderer reported zero missing frames, read misses and I/O errors. It released the stream buffers.

The change removes duplicate work. Timing varied and the worst early cue took longer. Keep acceptance open. Check the iPad scrolling waveform, both displays, physical controls and audible output after the hold.

## Evidence

Sixteen focused tests passed on each version. Seventeen of 24 images matched exactly. Seven hosted renders differed by at most three colour steps in 255. Three checks passed again after the original code ran for the second time.

Private evidence in `TestBuilds/r1215` uses 0e374ddc0 and the patch beside each log. See `probe.patch`, `trialProbe.patch`, `Trial-paired.txt`, `TrialLater-paired.txt`, `cold.txt` and `pixels.txt`.

The first explanation run used four loads. The rotation check required 16. The repeat used 16. The first report included a probe filename and failed its source check. The corrected report selects only the four timed cycles per version.
