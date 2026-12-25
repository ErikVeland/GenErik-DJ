# R1667 · Test the Load knob return on a Core Animation layer

[R1666](r1666-clipped-load-return.md) reset the knob after transport commit. The repeated layouts continued. This candidate kept the SwiftUI face for rest and drag and used a layer for the spring return. It drew one resting face at display scale before release. The spring kept the 0.20-second response and 0.86 damping.

The first prototype matched resting and seated artwork in the Mac captures. Its hosted view stayed centred in the travel capture. A separate Core Animation layer moved in both directions in a visible Mac probe. The return settled at centre in 290–304 ms and completed once in each direction.

## Mounted Load comparison

One Mac Release executable ran six pairs with the mounted playlist slider, the 64-minute R1235 mix and the peer deck's four-second loop. Both browser heights ran a 100 ms Music hold in both orders. Each height also ran one immediate-reply pair.

Held-reply releases differed by at most 21.33 ms around the peer loop. One immediate repeat differed by 42.67 ms. The other immediate releases differed by at most 10.67 ms. Each candidate load started one layer return. The controls showed zero layer returns.

The native layer reduced the layout count after commit through write completion from 12,308 to 859 across 24 loads per setting. Pooled median repeat layout CPU in that interval fell from 102.46 to 14.16 ms.

Each cell gives the candidate minus control in milliseconds for the first Load and the slowest repeat. The last column measures the longest display callback gap that overlapped commit through write completion.

| Browser, reply and order | First changed Cue buffer | Display gap through commit | Full waveform | Transport commit | Display gap after commit |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, held, control first | −10.79 / −0.01 | −2.81 / +0.23 | −2.86 / −4.71 | −0.38 / −2.44 | −8.45 / −6.40 |
| Partly open, held, layer first | +0.21 / −5.50 | −6.34 / −10.87 | +1.57 / +0.72 | +1.06 / +1.24 | −5.46 / +0.48 |
| Expanded, held, control first | +6.78 / +1.49 | +2.39 / +1.16 | +11.35 / +5.43 | +4.85 / +4.48 | −9.83 / +0.28 |
| Expanded, held, layer first | +2.01 / +0.36 | +11.97 / +2.46 | +5.29 / −3.29 | +4.41 / −0.83 | −9.82 / −0.50 |
| Partly open, immediate, control first | +4.37 / +2.09 | +4.29 / +4.36 | +4.23 / +4.55 | +4.16 / +8.59 | +1.54 / −0.14 |
| Expanded, immediate, layer first | +12.97 / +6.20 | +5.46 / +9.43 | +1.27 / +1.83 | +1.63 / −0.33 | −0.35 / +4.55 |

**Archive the layer return.** Both immediate comparisons widened the worst display gap through commit and delayed the slowest repeat full waveform. Both held, expanded pairs delayed the first full waveform. The extra wait from source resolution to full waveform was 12.70 and 4.67 ms in those two first loads. Keep the verified Load path and distinguish the proven CPU reduction after commit from the earlier handoff delay.

## Verification

The final Mac Release build passed four focused tests, including artwork size and layer spring checks. The iOS SDK parsed the changed app files and type-checked the layer against a small test context. All 48 mounted loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 17,104,384 stereo frames with zero stream faults. All 1,268 headphone buffers checked after fade matched. Every first changed buffer exceeded 16.67 ms.

`TestBuilds/r1667` holds the candidate patch, probe sources, build logs, binary digest, settings and replay results. The reported freeze, A10X comparison and eight-hour set remain open.
