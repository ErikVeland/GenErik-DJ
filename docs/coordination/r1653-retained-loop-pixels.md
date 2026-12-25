# R1653 · Check retained loop paint before replay

[R1652](r1652-peer-waveform-paint.md) traced a 10.49 ms render wait to the loop Canvas on the playing deck. The early Cue waits occurred in separate intervals.

## Match the pixels before measuring Load

A Mac probe compared the Canvas with three ways to draw its fill and inner border. The 80 cases covered 1× and 2× scales, narrow loops, fractional positions, clipped edges and two backgrounds.

| Draw method | Pixel mismatches |
| --- | ---: |
| Core Graphics fill, clip and stroke | 0 of 80 |
| Core Animation shape layer | 24 of 80 |
| Core Animation border | 26 of 80 |

A second probe stored the top and bottom rows and one row of the uniform fill. Assembling those rows on physical pixel boundaries matched the static Canvas in all 56 cases.

## Keep the Canvas when the loop moves

The Mac Release test compared the proposed retained layer with the existing Canvas. It found 46 mismatches in 64 cases at four heights and two scales. The two timing tests and the two existing waveform mark tests passed.

In a separate 320-case probe, 28 of 64 stationary comparisons and 210 of 256 moving comparisons differed. The moving checks included fractional offsets smaller than one point. The largest channel difference was 252 of 255. Pixel differences persisted with changes to the layer filter and clip placement.

A direct Core Graphics redraw of the projected rectangle differed from the offset Canvas in 203 of 320 cases. A compact redraw gave the same mismatch counts and largest channel differences in every case.

The candidate stopped at the pixel check. The app keeps its current Canvas. Any new loop renderer must match the clipped, moving loop before a mounted Load comparison. The isolated dismissal replay reproduces a late Cue before the new deck starts loading. [R1639](r1639-isolated-browser-dismissal.md)

`TestBuilds/r1653` holds the probes, candidate patch, Mac Release test log and binary digest. The patch uses app source `4e980760`. The reported freeze, A10X response and eight-hour set remain open.
