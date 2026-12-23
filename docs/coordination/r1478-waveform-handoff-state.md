# R1478 · Compare waveform handoff state and measure the pending saved waveform

In the expanded playlist replay with the Music reply held, the source worker finished before the main thread received the result. The recorded full waveform time marks the loaded deck drawing. The saved waveform can already be available in the pending view at that point.

The trial recorded when the complete saved waveform became available for the pending view. It recorded that stage separately from the loaded drawing. Transport carried an opening into the loaded detail only while the full waveform was still missing. The opening updated the display state for that load with no extra track publication.

Keep the current transport handoff. The slowest repeat cue with a held Music reply took longer in all four paired comparisons. Keep the opt-in Mac replay sample so future runs can measure saved waveform coverage separately from the loaded drawing.

## Private waveform handoff

The offline Mac probe held the Music reply and the overview index on the R1235 recording. It then released Music and held transport. The incoming detail kept the same 128 bins and pixels across the handoff. The overview still used the 50-bin decoder preview. The retained opening triggered zero additional load-identity notifications.

The detail kept its opening after transport accepted frame zero. Both views then received all 388,443 saved bins when the index returned. A warm load recorded saved waveform readiness while the Music reply was still held. Its overview matched all 1,024 reference ranges. Track replacement and index eviction also preserved those ranges. The probe matched 786,432 peer stereo frames with zero streaming faults.

Six focused Release Mac tests passed across 19 trial cases. They cover load-identity observation, saved timing, source replacement, cancellation and browser resize. The iOS SDK parsed both trial application files.

## Expanded playlist with the Music reply held

The control uses source `7312f0c7`. Each process walks 448 catalogue steps and uses the mounted slider for one first load and three repeats. The peer plays a four-second loop. The provider waits 100 ms. The cue falls due 4 ms after selection. The buffer stays at 512 frames and the deadline at 16.67 ms.

On the trial, the first complete saved preview was ready at 54 and 57 ms. The decoder finished at 103 and 105 ms. The loaded deck drawing mounted at 124 and 126 ms. On repeats, the saved preview was ready within 2 ms. These times show when the pending view had the complete data and when the loaded view mounted.

| Run order | First loaded full waveform | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: |
| Control first | 127.19 → 124.44 ms | 36.67 → 28.96 ms | 39.15 → 45.37 ms |
| Trial first | 135.30 → 126.07 ms | 36.34 → 38.74 ms | 33.36 → 39.29 ms |

The first loaded drawing mounted sooner in both pairs. The slowest repeat headphone buffer took longer in both pairs. All 16 loads kept the peer audio exact across 4,227,072 stereo frames. Each early cue missed the deadline.

## Immediate Music reply

The two browser positions use the same source, audio buffer and cue deadline as the held-reply comparison. The partly open browser shows Songs. The expanded browser shows the saved native playlist.

| Browser and run order | First loaded full waveform | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: |
| Partly open Songs, control first | 98.11 → 97.96 ms | 43.97 → 44.99 ms | 54.37 → 48.69 ms |
| Partly open Songs, trial first | 85.20 → 95.40 ms | 31.89 → 45.49 ms | 43.08 → 47.84 ms |
| Expanded native playlist, control first | 92.71 → 85.61 ms | 40.03 → 42.49 ms | 39.10 → 39.61 ms |
| Expanded native playlist, trial first | 90.30 → 80.77 ms | 32.89 → 29.68 ms | 39.97 → 36.93 ms |

Both expanded playlist pairs mounted the first full waveform sooner. The first partly open cue took 13.60 ms longer in the trial-first pair. All 32 loads kept peer audio exact across 8,462,848 stereo frames. Every early cue missed 16.67 ms.

A separate four-load contact replay preserved the outgoing playhead when detail and overview contacts arrived before acceptance. The peer matched another 1,064,960 stereo frames.

## Held playlist recheck

The repeat comparison used the same 100 ms source wait and 4 ms cue. Each cell gives control followed by the trial.

| Run order | First loaded full waveform | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: |
| Trial first | 129.08 → 133.94 ms | 33.98 → 28.23 ms | 31.45 → 43.12 ms |
| Control first | 124.80 → 124.91 ms | 39.49 → 38.70 ms | 32.10 → 43.23 ms |

The slowest repeat cue took 11.13 to 11.67 ms longer in the recheck. All 16 loads kept the peer audio exact across 4,212,224 stereo frames. All cues missed the deadline.

## Retained replay measurement

`TDJ_MIX_REPLAY_SAMPLE_SAVED_PREVIEW=1` adds one pending waveform sample per load to the mounted Mac replay. It uses the existing polling interval. The sample gives the first observed coverage, the bin count and the time the source returned. A poll can observe the data after it became ready. The loaded drawing keeps its separate `fullWaveformMounted` stage.

On the current app source, the opted-in run observed all 388,443 saved bins 52.42 to 84.27 ms before Music returned. The first pending view had those bins by 51.99 ms. The loaded drawing mounted at 124.06 ms. The default replay emitted no saved waveform samples. Both runs kept all eight loads exact, with 2,106,880 matching peer stereo frames and zero streaming faults.

Three focused Mac tests passed across eight cases on the original retained source. After the search keyboard fix reached `main` at `d06609e9`, five focused tests passed across ten cases. They include the keyboard viewport regression. The rebased replay observed the complete saved waveform 56.27 to 86.14 ms before Music returned across four loads. Peer audio matched another 1,052,672 stereo frames with zero streaming faults.

The reported freeze, cue deadline and physical A10X acceptance remain open. `TestBuilds/r1478` holds the trial patch, source references, binary digests, replay settings and raw logs.
