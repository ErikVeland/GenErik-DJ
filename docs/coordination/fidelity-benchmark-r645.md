# Offline TDJ1 fidelity benchmark

8 December 2026 · R645

The benchmark confirmed **33.20 weighted points**, found **7.80 points of difference** and left **59.00 points unverified**. That bounds fidelity under this rubric at **33.20% to 92.20%**. The interval includes the **72.95%** estimate, so the direction of change remains unknown.

The final macOS build and 27 focused host tests passed from local `main` at `2296636aee8782ec5ad41b8bc1b84aa97367e2de`. That revision contains the same application source as `c0a467c522b7edc0078133c384950fd2e5c3f149`. The reference is TDJ1 1.6.8.67 ARMv7 with SHA-256 `9d4f0e78c58bc2bff472c2fcf0e7433d9c0d72c950b4b6ff55dec98ae69d2fa7`. The run used a host build and isolated ARM routine replay. It made no device changes. [Runner](../../tools/fidelity/run.sh) · [Frozen rubric](../../tools/fidelity/rubric.json)

## Weighted results

All columns give points out of the workflow weight. Each workflow has five equally weighted cases. Across the 40 cases, 14 match, three differ and 23 remain unverified. Each case keeps its full weight if a comparison is missing or incomplete.

| Workflow | Weight | Baseline | Match | Difference | Unverified |
| --- | ---: | ---: | ---: | ---: | ---: |
| Audio and live responsiveness | 20 | 13.00 | 0.00 | 0.00 | 20.00 |
| Transport and Sync | 16 | 13.60 | 9.60 | 0.00 | 6.40 |
| Touch, waveform and workspace | 20 | 15.00 | 8.00 | 4.00 | 8.00 |
| Browser and session recall | 12 | 9.00 | 2.40 | 2.40 | 7.20 |
| Mixer, FX and performance modes | 10 | 8.00 | 6.00 | 0.00 | 4.00 |
| Analysis and preparation | 8 | 5.60 | 1.60 | 0.00 | 6.40 |
| Recommendations | 7 | 3.50 | 4.20 | 0.00 | 2.80 |
| Routing, recording, backup and help | 7 | 5.25 | 1.40 | 1.40 | 4.20 |
| **Total** | **100** | **72.95** | **33.20** | **7.80** | **59.00** |

The range relative to baseline is **−39.75 to +19.25 points**. The lower bound includes confirmed matches. The upper bound includes confirmed matches and all unverified points.

## Evidence by workflow

- **Audio and live responsiveness.** Host checks passed for streamed slice holds, queued loop entry with Key Lock, and a waveform release under queue pressure. The original replay supplied no comparable PCM or elapsed-time output for these stress cases. They earn no paired audio points.
- **Transport and Sync.** All 2,098 fixed-grid bar selections and 270 loop scheduling selections agree. Both probes also reproduced same-track grid propagation and different-track isolation. These checks leave ordinary Play, queued cancellation and exact stored-cue recall open.
- **Touch, waveform and workspace.** All 560 stripe targets and execution beats agree. The central pinch spacing rule and pivot agree. GenErik's band and stem-aware waveform processing differs from the original representation. The run leaves contact arbitration and display timing open.
- **Browser and session recall.** All 126 directional loader decisions agree. The original ignored both stationary edge taps. GenErik loaded the selected deck. Cold startup, playing-deck protection and full session recall remain open.
- **Mixer, FX and performance modes.** The two Pitch rates agree at 5468/4096 and 3072/4096. All 1,090 synced Flux exit beats agree. The EQ centre-reset band agrees at ±7.5%. Paired DSP output and overlapping-contact release remain open.
- **Analysis and preparation.** The production reader read all 5,999 entries in the reference collection. Ten inspected examples preserve native identity, tempo, raw cue fields and grid units. Automatic tempo, key, downbeat and energy still need labelled reference output.
- **Recommendations.** Isolated checks agree on the eligible 30-minute recency penalty, the ten-point saved partner boost and the 1,000-point loaded-item adjustment in the tested rank case. The original applies the loaded adjustment to its score. GenErik makes loaded status a ranking priority. Full ranked lists and the relationship between qualifying updates and audible overlap time remain open.
- **Routing, recording, backup and help.** The host WAV is stereo, 44.1 kHz and 16-bit PCM. Its header agrees with the retained 26 original exports. The original tracklist companion is XML. GenErik exports timed text. Route recovery, long paired recordings and backup and help remain open.

The collection and export format checks use retained TDJ1 files. Those files omit the producing app build. They support compatibility checks. The executable hash and ARM instruction replay bind the original-code checks to 1.6.8.67. [Original export provenance](../../Analysis/Traktor-DJ-1x/06-sources-and-evidence.md#l2-existing-recording-exports) · [Analysis provenance requirements](../../Analysis/Traktor-DJ-1x/18-music-analysis-fidelity.md)

## Reproduce the run

1. Use macOS and a Python environment with Unicorn 2.1.4 and Capstone 5.0.7.
2. Use the original ARMv7 executable with the rubric's SHA-256.
3. Run the command from the root of the repository.
4. Use a new result directory for each run.
5. Pass the optional original NML collection to check preparation compatibility. The frozen P05 result requires the exact R843 collection. A different collection still produces a compatibility report. [Collection evidence](fidelity-1.5.1.md#check-the-collection-used-for-p05)

```sh
GENERIK_FIDELITY_PYTHON=/path/to/python tools/fidelity/run.sh \
  /path/to/tdj-armv7 TestBuilds/r645/repeat /path/to/collection.nml.gz
```

The final case-by-case JSON, reference logs, host logs and WAV fixture are in `TestBuilds/r645/latest/`. The initial combined Swift build and test command failed with a file status error. Separate host build and test commands recovered. The earlier logs and partial score runs are retained under `TestBuilds/r645/`.
