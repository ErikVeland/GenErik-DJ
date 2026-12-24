# R1595 · Verify headphone audio after the cue fade

[R1594](r1594-dismissal-cue-recovery.md) found four late headphone threshold crossings on cues scheduled 44 or 64 ms after Load release. The signal had already changed within 16.67 ms on all four. The [saved TDJ1 reference](fidelity-1.5.1.md#deck-headphone-cue-switch) fades its headphone cue over one callback. The existing engine uses the same fade rule.

The mounted replay now keeps at least one complete callback after the fade. When the cue is on, every captured buffer after the fade must match the independent, already cued peer stream sample for sample. When the cue is off, each of those buffers must be silent. The replay records the first exact buffer and the first post-fade block where the peer reference crosses the output threshold. This measures audio agreement and threshold timing separately.

## Private replay

The Mac Release check uses the same mounted tablet layout, 448 catalogue steps, 208-entry Music playlist and authorised 64-minute R1235 mix as R1594. The other deck plays its four-second loop. Music holds each source reply for 100 ms.

Each cue schedule runs with both 256- and 512-frame software buffers. Each process makes one first load and three repeats. The second run reverses the four conditions. The existing cue deadline and output threshold apply.

| Software buffer | Loads | Exact buffers after fade | Late first changed buffers | Late output threshold |
| --- | ---: | ---: | ---: | ---: |
| 256 frames | 16 | 828 | 0 | 1 |
| 512 frames | 16 | 401 | 1 | 5 |

Every captured buffer after the fade reached the exact cue state. The replay checked 417,280 post-fade stereo frames and matched 8,598,272 master frames against the independent playing deck. All 32 loads reopened 388,443 waveform bins, 168 sections and eight cues with zero stream faults.

The late threshold in the 256-frame run gives the clearest example. The headphone signal changed after 12.95 ms and matched the reference sample for sample in the next buffer, at 18.27 ms. Both streams reached the output threshold at 23.61 ms. The threshold lag includes time when the output already matched the reference.

Four late cue-on cases at 512 frames reached the threshold in the first exact buffer after the fade. The other late case turned the cue off. Its first changed buffer itself arrived late at 18.19 ms. The latest threshold crossing in this replay was 23.86 ms.

## Ordinary early cue

Eight ordinary mounted loads used a cue due 4 ms after release, with held and immediate Music replies. They matched another 206 post-fade buffers and 2,142,208 stereo master frames. The first changed buffer took 28.87 to 50.93 ms. All eight exceeded 16.67 ms.

`TestBuilds/r1595` retains the exact test patch, executable digest, run settings, logs and readback summary. The focused capture-duration test passed. The early browser cue deadline, reported freeze, physical A10X comparison and eight-hour set remain open.
