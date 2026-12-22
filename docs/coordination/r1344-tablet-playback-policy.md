# R1344 Check tablet layout invalidation at transport commit

The tablet workspace checks for playing or queued decks before it animates the browser. The workspace read the individual deck phases. A load can change an empty deck to ready while the other deck keeps playing. That phase change can invalidate workspace geometry even though the animation decision stays the same.

The trial reads one Boolean from the control display. The display publishes it only when the first deck becomes active or the last active deck stops. It calculates that value from one transport snapshot. Individual controls still receive their own phase changes.

## Verification

The control display test observes workspace activity and deck A independently. It loads A while B plays, transfers activity between them and checks the last stop. It also checks activity on deck D and clears the display snapshot.

The real R1235 replay compares both observation paths in one Release executable. Each process walks 448 catalogue scroll steps and makes one first load and three repeat loads. The other deck plays the four-second loop. The browser is either already closed or dismisses when the highlighted song loads. The source replies immediately or waits 100 ms. The headphone cue falls due 4 ms after each transport commit.

## Paired results

The initial comparison ran six pairs. It used both run orders for the highlighted song route. One repeat missed the headphone deadline with the trial. Two more highlighted-song pairs with held replies checked whether that miss recurred. Each path made eight first loads and 24 repeat loads across the complete comparison.

| Measure | Individual deck phases | Shared activity value |
| --- | ---: | ---: |
| Workspace geometry evaluations before commit, all loads | 24 | 24 |
| Workspace geometry evaluations after commit, first loads | 8 | 0 |
| Worst first callback from selection | 18.39 ms | 19.09 ms |
| Worst repeat callback from selection | 18.23 ms | 20.91 ms |
| Worst first native cue submission from the cue deadline | 7.31 ms | 13.70 ms |
| Worst first changed headphone buffer from the cue deadline | 15.62 ms | 16.06 ms |
| Worst repeat changed headphone buffer from the cue deadline | 16.85 ms | 17.14 ms |
| Changed headphone buffers over 16.67 ms | 1 of 32 | 1 of 32 |

The individual deck phases caused one extra geometry evaluation 1.78 to 4.49 ms after the first transport commit in each process. The shared value removed that evaluation in all eight pairs. A highlighted song still caused one geometry evaluation at dismissal. No repeat load recorded a workspace geometry evaluation after commit in either path.

With the browser already closed, the first changed headphone buffer arrived 3.95 to 9.49 ms sooner in the two pairs. The highlighted-song timings varied.

The trial missed the cue deadline once in the initial comparison. The original path missed it once in the additional held-reply checks. Both misses occurred on repeats with zero workspace geometry evaluations after commit.

The worst first queue interval after commit rose from 23.20 to 38.31 ms. It began 17.80 ms after the transport commit, 32.25 ms after the full bins arrived. The main thread ran for 33.88 ms during the interval. Three host layout calls used 9.13 ms of that CPU time. The workspace geometry had zero evaluations. Profile the other main-thread work in this interval.

All 64 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight saved cues. The stereo master matched 16,656,384 frames against the independent peer loop. The stream reported zero read misses, missing frames and I/O errors.

## Final source

Keep the shared activity value to remove the extra geometry evaluation. Four focused tests passed after removal of the comparison hooks. They checked playback activity, both deck headers after dismissal, dismissal ownership and waveform ownership. The iOS SDK syntax check also passed.

Eight more private mix loads passed the audio and preparation checks. The stereo master matched 2,097,152 peer frames. One repeat headphone buffer took 17.41 ms with the browser already closed. That process recorded a 32.70 ms interval between offline renders. A10X response, the original freeze and the eight-hour set remain open.

`TestBuilds/r1344` holds the source patches, binary and fixture digests, and replay logs. It includes the first local compilation failure, which lacked shared test helpers. The repository check reported the same ten historical broken links.
