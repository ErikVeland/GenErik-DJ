# TDJ1 fidelity audit · Build 311

7 December 2026 · R632

TDJ1 1.6.8.67 and GenErik DJ 1.5 build 311 agree on **14 of 87 scoped checks**. Of the remaining 73, 47 have partial evidence, five show a difference, and 21 lack a comparison. **The full behavioural distance to 100% remains unknown.** No category has complete paired evidence on the 2017 A10X iPad Pro. Continuous audio and physical touch remain the first acceptance gates. [A10X acceptance](release-gates.md)

## Build identity

Build 311 is the latest signed iPad archive. Its bundle hash, signature, embedded framework and source digest match the receipt. The source digest was reproduced from `7c9c26fa32941720d1c790b8e520e6f472f4e876` and the local vocal model asset. The TDJ1 ARMv7 executable hash is `9d4f0e78c58bc2bff472c2fcf0e7433d9c0d72c950b4b6ff55dec98ae69d2fa7`. Build 311 remains uninstalled. Build 301 has the latest recorded successful A10X installation and launch. [Build 311](../testing/builds/311.json) · [Build 301](../testing/builds/301.json)

The only app-source changes after 311 are the SuperSlicer Pitch rates and their use in waveform touch handling. Both are on `main` from R630. R631 adds evidence and capture preparation. R632 adds the audit and reconciles Git history. The current app-source digest is `8d82447be236676fe85803e2389d8d215618b830efb4f3be94564d2e91dbed26`. [1.5.1 fidelity work](fidelity-1.5.1.md) · [R630–R631 capture plan](fidelity-capture-r630.md)

## Distance by category

Each check has one status. **Match** means the stated result agrees within the recovered routine, source path or fixture. **Partial** means a working path or relevant evidence exists and the full comparison is incomplete. **Different** means a measured result or source rule differs. **Open** means the required reference or comparison is unavailable. The selected checks span the full 146-entry inventory. They have equal weight for counting, and the acceptance gates retain their existing priority. The 43 performer contracts, 28 gesture families and 10 recommendation scenarios still await full reference acceptance. These lists overlap. [Full inventory](../../Analysis/Traktor-DJ-1x/02-feature-and-interaction-inventory.md) · [Performer contract](../../Analysis/Traktor-DJ-1x/contracts/performer-fidelity.json) · [Gesture contract](../../Analysis/Traktor-DJ-1x/contracts/gesture-fidelity.json) · [Recommendation contract](../../Analysis/Traktor-DJ-1x/contracts/next-track-suggestions.json)

| Category | Match | Partial | Different | Open | Remaining |
| --- | ---: | ---: | ---: | ---: | ---: |
| Continuous audio | 0 | 2 | 0 | 3 | 5 / 5 |
| Physical touch and frame pacing | 1 | 1 | 0 | 3 | 4 / 5 |
| Workspace and waveform rendering | 1 | 2 | 1 | 1 | 4 / 5 |
| Transport, Sync and quantisation | 1 | 4 | 0 | 1 | 5 / 6 |
| Stripe and waveform navigation | 2 | 2 | 0 | 1 | 3 / 5 |
| Beatgrid editing and synced propagation | 3 | 4 | 0 | 0 | 4 / 7 |
| Hotcues and ordinary loops | 0 | 4 | 0 | 2 | 6 / 6 |
| Freeze, Flux and SuperSlicer | 2 | 3 | 1 | 1 | 5 / 7 |
| Mixer, filter, FX and Key Lock | 1 | 5 | 0 | 1 | 6 / 7 |
| Browser, loading and startup | 1 | 3 | 1 | 1 | 5 / 6 |
| Automatic music analysis | 0 | 4 | 0 | 0 | 4 / 4 |
| Next-track suggestions | 2 | 3 | 1 | 2 | 6 / 8 |
| Monitoring, routes and controllers | 0 | 3 | 0 | 2 | 5 / 5 |
| Recording, tracklists and export | 0 | 3 | 1 | 1 | 5 / 5 |
| Preparation, settings, help and lifecycle | 0 | 4 | 0 | 2 | 6 / 6 |
| **Total** | **14** | **47** | **5** | **21** | **73 / 87** |

### Audio, touch and visuals

- **Continuous audio.** Partial for continuity at tested streamed seeks and loop transitions, and for recording continuity in host fault and rollover fixtures. Open for paired click and dropout measurement under load, a sustained two-deck set with recording and permitted background work, and recovery through real output-route changes. The host checks for R624 and R627 each report zero missing frames in two streamed cases. The 512-frame, 48 kHz workload retains its 10.667 ms callback limit and 20 ms exact-control limit. [Grid replay records](../../Analysis/Traktor-DJ-1x/17-gesture-fidelity.md#synced-beatgrid-edits-with-an-active-loop--7-december-2026) · [A10X acceptance](release-gates.md)
- **Physical touch and frame pacing.** Match for a shared steady-state performance display update with separately handled touch input. Partial for overlapping contact ownership in host tests. Open for physical input-to-audio latency, missed or delayed contacts, and frame delivery under load. Historical build 258 measured 58.63 fps with both decks playing and a longest gap of 37.5 ms. Build 301 requests 60 Hz during system capture and up to 120 Hz outside capture. There is no paired frame-pacing measurement for 311. [Display-loop trace](../../Analysis/Traktor-DJ-1x/README.md#binary-evidence-for-the-display-update-loop) · [Build 258](../testing/builds/258.json) · [Build 301](../testing/builds/301.json)
- **Workspace and waveform rendering.** Match for a detailed plot and whole-track stripe visible together. Partial for workspace and drawer geometry, and for playhead, cue, loop and viewport rendering. GenErik uses its own waveform shaping and stem-aware clarity policy. That is a visual difference driven by the product direction. Open for paired readability across zoom, orientation and real tracks. [Waveform evidence](../../Analysis/Traktor-DJ-1x/README.md#binary-evidence-for-scrolling-waveform-tiles) · [Waveform clarity](../../ARCHITECTURE.md#waveform-clarity)

### Transport and performance gestures

- **Transport, Sync and quantisation.** Match for the four Quantize Sizes. Partial for shared tempo and half-sync, the one-beat Play rule, exact queued Play cancellation, and moving lead-in feedback. Open for ordinary Play and interruption timing on both apps with the same clock, tracks and touch events. The archive proof for the stripe scheduler applies to that jump route. [Transport contract](../../Analysis/Traktor-DJ-1x/03-transport-sync-and-queued-starts.md) · [Project Play behaviour](live-test-144.md)
- **Stripe and waveform navigation.** Match for one jump request on detail contact after stripe inspection and for its target and execution beat. Partial for stripe pinch and first-lift handoff, and for manual scrub when stopped or playing. Open for physical timing, correspondence at the edges and the return to waveform follow. Build 311 source matched the archived jump planner in **560/560** comparisons. [Stripe traces](../../Analysis/Traktor-DJ-1x/README.md#binary-evidence-for-overview-stripe-scrub-and-release)
- **Beatgrid editing and synced propagation.** Match for the bar selectors, loop-edge scheduling, and a playing follower loaded with a different track retaining its existing grid and speed. Partial for the pinch and phase editing workflow, downbeat and tempo changes with persistence, the stopped follower and next Play, and application to both copies of the edited track. GenErik's magnetic fit uses cached attacks and permits up to 10% BPM adjustment. The original fit scoring remains unresolved. Build 311 source matched **2,098/2,098** bar selections and **270/270** loop-edge selections. The same-track archive replay passed six matching-ID cases and six controls. A separate 12-case GenErik probe passed in both deck directions. Same-track identity, clock and cue handling agree within the tested paths. Exact playing seek positions and the audible transition require a common fixture and physical capture. [Grid gesture and edit evidence](../../Analysis/Traktor-DJ-1x/17-gesture-fidelity.md#beatgrid-pinch-phase-and-downbeat--7-december-2026) · [Build 311](../testing/builds/311.json)
- **Hotcues and ordinary loops.** Partial for hotcue creation and recall, stored-loop recall, two-finger loop creation, and two-finger move and resize. Open for the exact original dismissal and simultaneous-release rules, and a real saved-loop comparison after reload and relaunch. The retained preparation exports contain no stored loops. [Loop gesture evidence](../../Analysis/Traktor-DJ-1x/17-gesture-fidelity.md#two-finger-loop-move-resize-and-release--5-december-2026) · [Preparation data](../../Replica/TraktorPreparation.md#real-data-and-verification)
- **Freeze, Flux and SuperSlicer.** Match for Loop Stutter's one-third, half and full-slice repeats, and for the synced Flux correction after a grid edit. Partial for Freeze and Freeze on Load, Loop Slicer and its parent-loop return, and Scratch, Brake and Reverse. Build 311 differs on the Pitch rate. Open for the exact audible release when slicer and mixer contacts overlap. Build 311 source matched **1,090/1,090** archived Flux phase selections. [Slicer and Flux evidence](../../Analysis/Traktor-DJ-1x/17-gesture-fidelity.md#freeze-and-loop-slicer-release--5-december-2026) · [R630 offline trace](fidelity-capture-r630.md#2-effects-and-overlapping-gestures)
- **Mixer, filter, FX and Key Lock.** Match for the EQ centre reset and the 7.5% tolerance on either side after the handle test. Partial for temporary two-finger EQ and release, XY filter and lock, FX selection and locks, FX-tail continuation, and Key Lock. Open for paired sound across the EQ and crossfader curves, both filter axes, all 11 named effects and non-unity Key Lock ratios. Host checks establish filter attenuation, a captured tail and unity-rate bypass. [EQ trace](../../Analysis/Traktor-DJ-1x/17-gesture-fidelity.md#eq-centre-taps-and-two-finger-release--6-december-2026) · [Effects](../../Replica/Effects.md)

### Library, analysis and supporting workflows

- **Browser, loading and startup.** Match for the directional drag's release action and deck assignment. Partial for library entry and navigation, loader contact and cancellation geometry, and protection for queued or playing decks. GenErik adds instant A/B edge taps. TDJ1's traced path claims a contact within 20 layout units of the knob centre and commits after that contact crosses the threshold on release. Open for paired cold launch, catalogue availability and first-Play timing. [Browser and startup capture](fidelity-capture-r630.md#3-browser-preparation-and-recording) · [Original startup trace](../../Analysis/Traktor-DJ-1x/README.md#binary-evidence-for-startup-and-recall)
- **Automatic music analysis.** Partial for each of BPM, exact key, downbeat and energy. GenErik has working analysis for all four. The strict TDJ1 benchmark has no qualifying paired corpus. The 57-track preparation comparison below measures agreement with saved values. [Analysis benchmark](../../Analysis/Traktor-DJ-1x/18-music-analysis-fidelity.md#executable-acceptance-benchmark)
- **Next-track suggestions.** Match for the 30-minute linear penalty after a track qualifies for recent-history scoring, and for the stored-match bonus of 10 points. Partial for artwork and deck context, the centred overlap gate, and partner history and restart. The original scorer applies a −1,000 adjustment in the recovered loaded-item branch. Build 311 filters loaded identities before scoring. That difference is at the scorer boundary. Open for visible candidate order and indicators, and for the influence of timbre and genre. **0/10** full reference scenarios have paired ranking results. [Recommendation contract](../../Analysis/Traktor-DJ-1x/16-next-track-suggestion-fidelity.md#reference-comparisons) · [History replay scope](fidelity-capture-r630.md#4-music-analysis-and-recommendations)
- **Monitoring, routes and controllers.** Partial for headphone Cue and master blend, supported controller mappings and feedback, and touch/controller coexistence. Open for paired master and cue output on real hardware, and connection, interruption and recovery during a set. [Monitoring inventory](../../Analysis/Traktor-DJ-1x/02-feature-and-interaction-inventory.md#monitoring-audio-routes-and-controllers) · [Z1 routing](z1-audio-routing.md)
- **Recording, tracklists and export.** Partial for master capture, timed tracklists, and loading or sharing saved recordings. GenErik saves AIFF by request. The retained original exports are WAV. Open for paired long recording, interruption and low-space recovery through the normal iPad workflow. Historical Mixcloud availability remains a reference question. [Recording](../../Replica/Recording.md) · [Extended recording and recovery](extended-performance-r506.md)
- **Preparation, settings, help and lifecycle.** Partial for NML17 import, deck and preparation recall, settings and feature guidance, and background or offline operation. Open for original backup and exchange conflict behaviour, and a paired settings, help and lifecycle run. The current importer protects local edits and preserves the source collection. [Preparation](../../Replica/TraktorPreparation.md) · [Settings and lifecycle inventory](../../Analysis/Traktor-DJ-1x/02-feature-and-interaction-inventory.md#recording-history-persistence-help-and-lifecycle)

## Measured differences and evidence limits

### SuperSlicer Pitch

The archived table at `0x32d2c0` selects mode 13 for Pitch Up and mode 14 for Pitch Down. The mode initializer stores 5468 and 3072. The scheduler divides those rates by 4096. Build 311 uses a continuous height-based rate. The calculation below uses the centre of each row. [Pitch decompilation](fidelity-capture-r630.md#2-effects-and-overlapping-gestures)

| Pitch row | TDJ1 rate | Build 311 rate at centre | Relative error | Pitch error |
| --- | ---: | ---: | ---: | ---: |
| Up | 1.334961× | 1.587401× | +18.91% | +3.00 semitones |
| Down | 0.750000× | 0.629961× | −16.01% | −3.02 semitones |

R630 uses the exact archived coefficients across both rows in current source. The source coefficients agree. The prepared streamed regression and physical audio checks remain open. [Capture sequence](fidelity-capture-r630.md#end-of-work-verification)

### Recommendation scoring

The archived history replay confirms the two-deck gate after 1,200 qualifying updates with the fader strictly inside its centred interval. GenErik counts audio frames and requires 20 seconds in the centred range. An update-count to audio-time comparison remains open. GenErik keeps up to 250 pairs. The original partner update and retention need a paired replay before claiming equal behaviour across multiple partners and restart. [Reference ranking notes](../../Analysis/Traktor-DJ-1x/16-next-track-suggestion-fidelity.md) · [iPad history source](../../Replica/Sources/TDJInterface/PerformanceRecommendationHistory.swift)

The iPad ranks by additive tempo, key and history scores plus a download bonus. The documented performer policy ranks key, ±8% BPM tier, similar energy, and prior pairing in that order. For a seed at 120 BPM, the iPad scores a 128 BPM exact-key candidate at 1.5 and a 121 BPM incompatible-key candidate at 4.0 with no history or download adjustments. The performer policy puts the exact-key candidate first. The original visible ranking for that comparison is unknown. [iPad scorer](../../Replica/Sources/TDJCore/BrowserRecommendations.swift) · [Performer policy](../../Replica/PerformerSuggestions.md)

### Agreement with retained library preparation

The intake matched 58 of 60 tracks by unambiguous native Music ID. Of those, 57 had a local file, an eligible saved duration, and the required original BPM, key and grid origin. The destination values are retained GenErik analyses from the R156 pool. TDJ1's build, decoded audio hash and automatic analysis history are absent from the preparation copy. This comparison can expose disagreements for investigation. It supplies zero qualifying automatic reference pairs for build 311. [Intake provenance](fidelity-capture-r630.md#4-music-analysis-and-recommendations) · [NML17 fields](../../Replica/TraktorPreparation.md#identity-and-field-mappings)

| Check against saved TDJ1 preparation | Saved GenErik first pass | Saved GenErik final analysis | Remaining in final analysis |
| --- | ---: | ---: | ---: |
| BPM within 0.02 BPM | 21 / 57 | 22 / 57 (38.6%) | 35 |
| Exact key by tonic and mode | 26 / 57 | 29 / 57 (50.9%) | 28 |
| Nearest bar origin within 20 ms | 21 / 57 | 21 / 57 (36.8%) | 36 |
| Projected bar error within 20 ms over the track | 14 / 57 | 14 / 57 (24.6%) | 43 |
| Energy | Unlabelled | Unlabelled | Unknown |

Missing results count towards the remaining column. The final analysis returned BPM for 51 tracks, a key for 47 and a usable bar estimate for 44. The projected bar check extends the saved tempo and first bar across a constant grid. It cannot evaluate tempo drift against consecutive annotated beats. [Benchmark limits](../../Analysis/Traktor-DJ-1x/18-music-analysis-fidelity.md#executable-acceptance-benchmark)

## Consolidated source and evidence

All fetched branch tips and the four historical worktree tips are in the history of local `main`. The R109 and R125 commits have patch-equivalent integrations. The R410 squash has identical app and ledger files to its remote branch tip. The current build 278 receipt contains both early failed launch attempts and later successful checks. The two preserved stashes are represented by the R558 pilot and the build 55 receipt. The history merge added ancestry with a byte-identical tree. The worktrees, stashes and local browser diagnostics are retained. [Build 278](../testing/builds/278.json) · [Build 55](../testing/builds/55.json) · [R558 pilot](shared-analysis-r558.md)

The fresh checks include the four planner comparisons against exact build 311 source, the same-track and different-ID probes, the original recommendation history replay, the archive identity check and the preparation comparison. Logs and per-track measurements are in the ignored `TestBuilds/r632/` directory. Both the initial stripe replay path error and the successful retry are recorded. The earlier failed builds and tests remain in their original records. This audit used the saved iPad archive and offline probes. It made no device changes. [Ordered paired capture](fidelity-capture-r630.md) · [Build and device receipt](../testing/builds/311.json)
