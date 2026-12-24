# R1612 · Fit fully decoded preview strips in the waveform cache

The scrolling waveform tints the part of the recording that still needs decoding. A strip can sit entirely before that boundary while the rest of the track is incomplete. The old renderer kept the transparent rows on those strips. The renderer now uses the existing row compaction when the tint starts beyond the strip. [R1603 row compaction](r1603-loop-return-waveform-strips.md)

The probe reads actual progressive waveform data from the authorised R1235 mix and its peer recording. It captures the opening and a later update from the native decoder. The later updates cover 17.76 to 18.50 seconds of each recording.

The closed waveform measures 1,004 × 259 points at 2× scale. The probe uses a 2.5-second viewport and a four-second loop. It starts with the closed-height strips already drawn. It checks the current view and the loop return after a browser height change. In four cases wholly within the decoded region, both views fit within 8 MiB with the revised strip representation. The original representation could not keep both views in those four cases.

At the start of the peer recording, the prepared strips used 7.45 MiB, down from 11.95 MiB. At the start of the mix, they used 0.79 MiB, down from 11.95 MiB. These totals include lookahead strips.

The probe compared 60 viewport captures at different playhead positions. Every pixel matched. The captures include the opening preview, a loop that crosses the decode boundary and a loop beyond it.

The built renderer matched another 60 viewport captures against full-height rendering. Five focused Mac Release tests passed across 18 cases. They check pixels at 1×, 2× and 3× scale, the decode boundary and the previous-height cache limit. The iOS SDK parsed the changed application file.

Eight mounted R1235 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 2,132,480 stereo frames with zero stream faults. All eight early Cue responses exceeded 16.67 ms.

`TestBuilds/r1612` holds the probe source, exact application patch, decoder comparisons and mounted replay logs. Physical A10X response, the reported freeze and the eight-hour set remain open.
