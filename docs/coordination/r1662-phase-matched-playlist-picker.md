# R1662 · Check the playlist picker at matched loop positions

[R1650](r1650-playlist-picker-rows.md) reduced the playlist picker wait from about 2.5 seconds to under 100 ms in a 103,277-row catalogue. That trial also recorded longer repeat Cue or waveform times. This check tests the same row reuse with a tighter replay comparison.

The saved R1650 runs recorded the peer's source frame after the last slider settle interval. The corresponding control and candidate loads differed by 1.26–1.80 seconds around the four-second loop. These positions precede release and establish a difference in workload. They cannot identify the cause of the earlier timing changes.

The Mac comparison uses one executable. A test switch selects the existing projection or the archived reuse path. The replay waits for a phase in the playing loop before the usual browser and slider settle intervals. The peer advances continuously and the audio checker still compares every rendered frame with the independent transport.

One order starts with an edge of the loop in view. The reverse order starts in the interior. Both cover edge and interior positions on repeats. The comparison checks corresponding release positions within 75 ms. Actual positions are sampled immediately before the Cue schedule and mounted release.

The first pilot compiled the switch out of the Release build. Its control used row reuse. The corrected executable logs the projection path it takes. Each scored control built a projection and each scored candidate reused the rows. The 16 corresponding release positions differed by 0–21.33 ms. All four releases in the first expanded comparison matched exactly.

## Large catalogue replay

Each run opens Playlists after the same 448 catalogue steps, selects the same 208-entry playlist and uses the mounted Load slider four times. Music holds its reply for 100 ms. Cue uses 512-frame audio blocks and the 16.67 ms limit.

The picker took 2,405–2,643 ms in the controls and 89–95 ms with reuse. The table gives candidate minus control, in milliseconds. Each cell gives the first load and the worst repeat for that metric.

| Browser and run order | First changed Cue buffer | Longest display interval | Full waveform mount | Transport commit |
| --- | ---: | ---: | ---: | ---: |
| Partly open, control first | +11.90 / +1.20 | +9.26 / −2.06 | −2.89 / +4.19 | −9.03 / +4.14 |
| Partly open, reuse first | −2.39 / +4.52 | +5.25 / +2.89 | +2.11 / −0.95 | +1.75 / −6.88 |
| Expanded, control first | +4.00 / +9.67 | −6.69 / +4.90 | −13.14 / −4.91 | −12.92 / +0.11 |
| Expanded, reuse first | −9.78 / −0.08 | −12.01 / −6.23 | +4.17 / −11.71 | +3.08 / −10.85 |

The slowest partly open repeat Cue again took longer in both orders. The slowest repeat reached native acceptance 2.44–3.93 ms later. The first display gap also grew in both orders.

The slowest expanded repeat full waveform arrived 4.91–11.71 ms sooner. The first expanded order still delayed the slowest repeat Cue. On the final repeat in that order, which matched the control's release frame, the handler took 30.67 ms and the first changed buffer took 42.77 ms. The control took 22.56 and 26.93 ms. The first host layout started 4.90 ms later with reuse.

Archive the candidate after the held-reply comparison. Matching the loop phase resolves one source of variation. It still exposes a partly open response cost on the existing mounted path.

The focused Mac Release run passed 27 tests, including exact row order and native playlist membership. All 32 mounted loads restored the saved waveform, 168 sections and eight cues. The peer matched 13,308,928 stereo frames with zero stream faults. All 788 buffers checked after the fade matched. All 32 first Cue buffers missed 16.67 ms.

`TestBuilds/r1662` holds the exact comparison patch, executable digests, pilot and scored logs, phase checks and timing results. The reported freeze, physical A10X comparison and eight-hour set remain open.
