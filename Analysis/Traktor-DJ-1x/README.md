# Traktor DJ 1.x reconstruction research

Scope reviewed on 30 October 2026: this document records original-product requirements or dated reference research. It does not certify current replica implementation. See [current shared implementation and verification](../../Replica/Status.md). Original evidence dates and unresolved fidelity requirements are retained.

Reference date: 21 October 2026, Australia/Brisbane.

The target is the original Native Instruments Traktor DJ for iPad. The installed reference is **1.6.8, build 1.6.8.67**, bundle `com.native-instruments.traktordj`. Traktor DJ for iPhone, Traktor DJ 2, Traktor Pro, and the older desktop Traktor DJ Studio are separate products.

The next-track suggestion engine is a core performer feature, supported by analysis and gridding. Current development prioritises analysis accuracy across BPM, key, energy and downbeat before further feature work; runtime audio and live controls retain scheduling precedence. The performer reports genre-aware suggestions and observed rankings that adapt with previous mixes. Direct waveform control and a shared musical timeline connect track choice to entry, loops, jumps, Freeze and Flux. Preserve that complete experience, including early Play for a synced bar boundary. [R1–R3]

**Fidelity is the governing requirement.** Reproduce everything as it is, including ordinary functions and original quirks. The performer's 13 years of TDJ1 use is reference evidence. Unknown behaviour stays open. Existing **P** proposals are non-normative hypotheses, not authorisation to change the product. Start with the [performer fidelity specification](15-performer-fidelity-specification.md) and [next-track suggestion contract](16-next-track-suggestion-fidelity.md).

**Jailbreak and device modification are parked until after the next gig.** This research used public material and existing local evidence. It did not operate the iPad, change its setup, or run acquisition tools. No automatic resumption has been scheduled.

## Binary evidence for startup and recall

On 5 December 2026, static inspection traced the original iPad app’s ARMv7 build 1.6.8.67. Addresses below refer to the [iOS 8.2 archive](https://archive.org/details/Traktor_DJ_1.6.8_ios_8.2).

| Area | Evidence |
| --- | --- |
| Deck recall | The startup routine at `0x3f04c` opens `session.xml` and calls the parser at `0x218ee0`. The parser reads clip IDs, deck slots, Sync, Key Lock, loop bounds, gain and effects. The launch path applies the snapshots to deck objects. R860 confirms that `deckpos` is the deck slot and that the session parser clears the active loop flag. Separate playhead persistence remains unverified. |
| Prepared library data | The library startup routine at `0x1c51bc` loads the asset list from `Documents/.Private/catalog.xml` into memory. The reader at `0x1ae4f8` restores IDs, titles, artists, BPM, downbeats, key and cues. The app also sets up `Library/Caches/Media/SongData` and separate metadata and playlist directories. |
| Track loading | The deck setup path calls an asset lookup and a separate loader. Some local sources use a bounds-checked lookup by slot in an in-memory asset table at `0x1b8c66`. The loader at `0x4e8b4` has a branch for a saved quick profile. Another branch logs that it queued an asset. |
| Display updates | The controller sets up a display link at `0x1ddf0`. Its update method calls the GL draw path and checks for UI stalls. The app delegate reactivates GL rendering on foreground entry. |

The archive establishes that TDJ1 can rebuild deck state from local records and reuse prepared track metadata. Cold-launch timings, the point at which the catalogue first becomes visible, and the amount of audio or waveform data that a quick profile supplies remain open. The gig iPad was untouched.

R994 traced the `session.xml` writer on the supplied archive. It stores loop bounds with the active flag clear and omits the playhead in the tested saves. A separate playhead persistence path remains unverified. [Save and recall evidence](../../docs/coordination/fidelity-1.5.1.md#r994-session-save-and-recall)

## Binary evidence for scrolling waveform tiles

Static inspection of ARMv7 build 1.6.8.67 traced the tile builder at `0xe0fc8`. It checks five cached entries at `0xe11ca–0xe121c`. A hit updates the reuse counter. A miss selects the least recently used entry and fills it.

The separate waveform reducer at `0x1721c` accepts mono sample values and emits four signed 16-bit values per record. The 60 Hz, 1 kHz and 6 kHz fixtures show distinct low, mid and high lanes. A 2,048-sample block has six resolutions from 64 to 2,048 samples per record. The coarser band values include processing beyond taking the maximum of their children. The original decoder input scale remains open. [Reducer replay](../../tools/fidelity/arm_waveform_reducer.py) · [GenErik comparison](../../docs/coordination/tdj1-performance-2.0.md#waveform-signal-before-drawing)

At `0x3126f0`, the detail plot selects a level with `floor(log2(framesPerRasterPixel / 32))` and clamps the level to the six available resolutions. The three drawing routines interpolate adjacent records and emit geometry on a two-raster-pixel interval. The archive replay captures the vertices before OpenGL for 168 impulses across zoom and viewport offsets. [Viewport replay](../../tools/fidelity/arm_waveform_viewport.py) · [Paired geometry](../../docs/coordination/tdj1-performance-2.0.md#waveform-detail-during-zoom)

## Binary evidence for the display update loop

In ARMv7 build 1.6.8.67, `startAnimation` at `0x1ddf0` registers one display link on the controller's run loop. Its `update:` callback at `0x1dc88` calls `drawFrame`, checks for a UI stall, then calls `updateEngine`. The OpenGL view submits the renderbuffer at `0x3c7092` after drawing the view.

UIKit calls the view's touch handlers separately. Touch move enters at `0x3c72c0` and touch release at `0x3c7534`. These paths process touch events outside the display callback. The archive establishes this call structure. Frame pacing and touch latency remain unmeasured.

## Binary evidence for waveform overlays

The ARMv7 scrolling plot in TDJ1 1.6.8.67 retains cue flag objects. The cue update routine adds a flag at `0xe4638`. The tile builder matches an existing flag to its cue ID at `0xe14c2–0xe14d8` and positions it against the current plot range. The range setter at `0xe3416` stores two source endpoints. The draw path subtracts the viewport origin from those endpoints at `0xe1ef4–0xe1f20`.

The archived `Stripe.xml` layout creates separate items for the playhead, jump-back markers, loop and viewport. The archive establishes how the plot positions retained marks. Physical frame pacing and all cursor states remain open.

## Binary evidence for overview stripe scrub and release

The TDJ1 stripe positions the audible playhead and two optional jump-back markers from separate source values at `0xd0074–0xd01ae`. The transport writes the continuing position at `0x17f55a` and can also supply a loop-local position at `0x17f5aa–0x17f5d2`. The viewport uses its own start and end range at `0xd01ba` and `0xcf9b6`. Its centre can stay separate from the audible position.

The stripe delegates contact, movement and release separately at `0xd0410`, `0xd050a` and `0xd065c`. The single-contact drag and release handlers send distinct navigation messages at `0xf626e` and `0xf6448`. NI demonstrates dragging the window, lifting, then tapping the detail waveform to commit the jump. The separate controller exit also restores following without a seek. [NI Browsing tutorial](https://www.youtube.com/watch?v=U2exstE0GmQ&t=139s) · [NI controller manual, page 73](https://www.native-instruments.com/fileadmin/ni_media/downloads/manuals/traktor/traktor_kontrol_s2_mk2_manual_english.pdf#page=73)

GenErik projects the audible or provisional stopped playhead separately from the viewport using the existing playback monitor. Its jump-back markers use the continuing track during Flux or loop roll, and the parent-loop return during a held Flux slice. The audible playhead has priority when markers overlap. Physical frame pacing and all original marker colours remain open.

## Binary evidence for stripe pinch and first lift

In TDJ1 1.6.8.67, the stripe uses the ratio of the current horizontal contact spacing to the starting spacing at `0xf6134–0xf6162`. The plot bounds getter at `0xe4b98` places the visible range around the stored source position. The default anchor is halfway across the plot (`0xe04aa–0xe04b6`). The pinch message carries the scale ratio.

The first lift finalises the last tracked ratio at `0xf6312–0xf635a`. It gives control to the surviving contact and saves that contact's last tracked point at `0xf636c–0xf63a2`. It then saves the centre of the zoomed plot at `0xf63a6–0xf642a`. The next horizontal move adds the finger delta to that centre at `0xf61e2–0xf6256`. The deck divides the delta by 200 touch-coordinate units before scaling it by the visible source span (`0xe9f24`, `0xf6232`). [NI Browsing tutorial](https://www.youtube.com/watch?v=U2exstE0GmQ&t=159s)

GenErik keeps the existing zoom bounds. Either remaining finger can pan the view from the saved centre while the transport stays at its current position. Physical touch feel and frame pacing on the A10X remain open.

## Binary evidence for the stripe preview jump

NI shows a stripe drag and lift followed by a tap on the detailed waveform. The stripe drag changes the view while the deck keeps playing. The tap commits the jump and playback scrolling resumes. [NI Browsing tutorial](https://www.youtube.com/watch?v=U2exstE0GmQ&t=139s)

The TDJ1 1.6.8.67 detail contact handler sends event `0x8a` with the touched source position and contact ID at `0xf5120–0xf513e`. The navigation handler reads both fields at `0x2e47a–0x2e494`. It sends the selected source position onward at `0x2e498–0x2e504` and changes state at `0x2e532–0x2e53c`. The release routine compares the contact ID at `0x3463c–0x3467c` and bypasses its ordinary release seek for the recorded ID.

GenErik submits one jump when the finger lands. The preview stays visible until the audio engine reaches the destination.

## Binary evidence for stripe preview jump timing

In TDJ1 1.6.8.67, the main event dispatcher sends the navigation response `0xa3` to `0x4d490` through `0x58578`. The response sets the source interval to four beats at `0x2e4be–0x2e4c6`. The source helper at `0x1808fe–0x180b58` uses it to select the start of the tapped bar.

The Quantize Size preference writes to `0x858/0x85c` at `0x3fa66–0x3fa6c`. The jump handler reads those fields at `0x4d554–0x4d560`. At `0x4d60a–0x4d624`, it sets the effective size to zero if Sync is off. Playback jumps at the current clock position in that case.

With Sync on, the four-beat case takes the bar-clock branch at `0x4d8f0–0x4d918`. The code advances to the next downbeat if the current clock is past the bar start. Quarter-, half- and one-beat settings pass the current clock to the deck scheduler at `0x4dc1c–0x4dc38`. That scheduler applies the one-beat threshold at `0x181546–0x1815ac`. During the first beat of the bar, it jumps immediately to the matching phase in the tapped bar. From exactly one beat onward, it schedules the start of the tapped bar for the next downbeat.

GenErik uses this timing for stripe preview jumps. If the beat grid or playable range cannot supply the scheduled destination, GenErik uses the selected frame. Physical touch-to-audio timing on the A10X remains open.

An off-device ARM instruction replay matched the GenErik planner in 560 comparisons. Seven tapped positions and ten clock phases cover exact bar and beat boundaries, all four Quantize Sizes and both Sync states. The replay uses an identity map for the source-to-beat conversion and compares the selected beat and execution beat.

## Read the research

| File | Purpose |
| --- | --- |
| [Product and technical specification](01-product-and-technical-specification.md) | What made the app distinctive, version boundaries, UI structure, audio and data requirements, rebuild architecture |
| [Feature and interaction inventory](02-feature-and-interaction-inventory.md) | A numbered inventory of capabilities and behaviours, with evidence and remaining checks |
| [Transport sync and queued starts](03-transport-sync-and-queued-starts.md) | Master tempo, keylock, beat phase, bar phase, early Play, cancellation, Flux, and a proposed event model |
| [User journeys and acceptance criteria](04-user-journeys-and-acceptance-criteria.md) | Workflows from music preparation through a live set, recording, recovery, and hardware operation |
| [Reference capture and open questions](05-reference-capture-and-open-questions.md) | A later capture protocol, exact unresolved details, measurement methods, and a completion gate |
| [Sources and evidence](06-sources-and-evidence.md) | Primary documentation, local evidence, historical leads, source conflicts, and reading scope |
| [Original NI tutorial video findings](07-ni-tutorial-video-findings.md) | Timestamped findings, confirmed touch workflows, master-tempo wheel, launch-scene limits, and evidence frames |
| [Period reviews and quantised Play](08-period-reviews-and-quantised-play.md) | Original iPad quantise menu/default, separate Slicer Quantize switch, and explicit period support for deferred Play |
| [Later 1.x Play and cancellation review](09-later-1x-play-and-cancellation.md) | 2017–2019 source checks, later menu evidence, and remaining Play-policy/cancellation gaps |
| [Archived forums and original in-app help](10-archived-forums-and-in-app-help.md) | Recovered NI help screenshots, period Freeze report, archive access limits and unresolved Play rules |
| [Non-English walkthroughs](11-non-english-walkthroughs.md) | French version-labelled quantise change, Spanish/German video coverage, Japanese guide and remaining timing gaps |
| [French and Spanish frame review](12-french-spanish-frame-review.md) | Adjacent preference transitions, ordinary Play scenes, Spanish moving lead-in marker and cancellation limits |
| [Search for a controlled Play test](13-search-for-a-controlled-play-test.md) | New public count-in example, course access limits, candidate coverage and the still-missing paired test |
| [Hollin Jones count-in frame review](14-hollin-jones-count-in-frame-review.md) | Adjacent Play/marker/scroll transitions, one continuous orange indicator event and limits on identifying a second press |
| [Performer fidelity specification](15-performer-fidelity-specification.md) | Governing exact-replication rules and specialised performer contracts, led by suggestions, analysis and gridding |
| [Next-track suggestion fidelity](16-next-track-suggestion-fidelity.md) | Tempo, key, timbre, reported genre/history inputs, observed adaptive rankings and exact-output comparisons |
| [Complete iPad gesture fidelity](17-gesture-fidelity.md) | Required gesture coverage, source audit, unresolved mechanics and paired iPad acceptance |
| [Music analysis fidelity](18-music-analysis-fidelity.md) | Exact BPM, key, energy and automatic downbeat acceptance, current engine and historical baseline scope |
| [Machine-readable gesture contract](contracts/gesture-fidelity.json) | Gesture implementation gaps and reference trials; parity remains incomplete |
| [Machine-readable performer contracts](contracts/performer-fidelity.json) | Behavioural contracts and complete mapping of the full feature inventory |
| [Machine-readable suggestion contract](contracts/next-track-suggestions.json) | Required original inputs, unresolved policies, history evidence and reference comparisons |
| [Source manifest](sources/manifest.json) | Provenance, sizes, and SHA-256 hashes of downloaded NI manuals |
| [Tutorial manifest](sources/tutorial-manifest.json) | Video identity, caption provenance, review coverage, frame timestamps and hashes |
| [Period-review manifest](sources/period-review-manifest.json) | Firsthand period sources, platform scope and evidence-frame provenance |
| [Later 1.x manifest](sources/later-1x-manifest.json) | Later video coverage, rejected candidates and frame provenance |
| [Forum/help manifest](sources/forum-help-manifest.json) | Original help screenshots, forum coverage and archive retrieval limits |
| [Non-English manifest](sources/non-english-manifest.json) | Language and review scope, visible version label, caption hashes and evidence frames |
| [Frame-review manifest](sources/frame-review-manifest.json) | Single-frame inspection ranges, event brackets, exclusions and image hashes |
| [Controlled-Play search manifest](sources/controlled-play-search-manifest.json) | New walkthrough coverage, caption/frame provenance, duplicate exclusion and unresolved test criteria |
| [Hollin frame-review manifest](sources/hollin-frame-review-manifest.json) | Retained native captures, contact sheets, event brackets and excluded initial capture pass |
| [Performer fidelity provenance](sources/performer-fidelity-manifest.json) | NI timbre announcement, direct performer observations and contract scope |
| [Performer fidelity validation](sources/performer-fidelity-validation.json) | Contract, inventory, source and local-link consistency checks |

## Evidence labels

- **D — documented:** stated or visibly shown in NI documentation or an identified firsthand period walkthrough. Historical evidence does not by itself prove identical behaviour in the installed build.
- **L — local evidence:** supported by existing device metadata or copied exports. No new live test was performed.
- **R — performer report or requirement:** supplied by the user, including observed behaviour from long-term use. Preserve it as reference evidence and required fidelity. Do not invent unreported internal mechanics.
- **P — proposed:** an original implementation or acceptance requirement for the rebuild. This is not a claim about NI's internal code.
- **V — verify:** a candidate feature or exact interaction still needs direct observation or stronger primary evidence.

Source keys such as `S1 §5.2.3` resolve in [Sources and evidence](06-sources-and-evidence.md). The inventories distinguish capability evidence from gesture evidence. A hardware mapping does not establish an identical touch gesture.

## The important findings

1. Next-track suggestions are the lead performer requirement. NI names tempo, key and timbre. The performer reports genre/history contributions and directly observed ranking adaptation. Preserve the original ordered results and adaptation. [S1, S15, S41, R2]
2. Background analysis, direct grid-phase correction, downbeat selection and BPM half/double/tap operations provide the original musical coordinates. Their response and downstream effects require fidelity. [S11, S15, S1]
3. The original has a central tempo workflow. NI's Browsing tutorial explicitly shows tapping master BPM and rotating a tempo wheel. [S15 2:08–2:19]
4. Tempo matching, phase alignment, quantised execution, downbeat selection, and keylock are different functions.
5. NI documents a **half-sync** state: tempos match but beat phase does not. The app shows red Sync, and a controller's Sync button flashes. A Sync press restores alignment. [S1 §5.2.3]
6. **Freeze** and **Loop Slicer** are different. Freeze can let the playhead leave the frozen region. Loop Slicer operates inside a loop. Zoom determines slice scale. [S1 §§5.2.6–5.2.7]
7. **Flux** preserves a continuing musical position while the audible playhead is temporarily manipulated. [S1 §5.2.4, S5]
8. The 2013 manuals describe three effect slots with eight choices per slot. Later 1.x material adds effects and SuperSlicer. Do not read “three banks of eight” as 24 distinct effects. [S1 §5.3, S10, historical leads H1–H3]
9. The user's **early Play press and next-bar launch** now has explicit period support. Exact queue rules remain open. [R1, S20]
10. The historical iPad quantise menu/default is now captured. See the period review for settings and scope. [S21]

The follow-up video review adds direct support for the load slider, browser search/sort, artwork-to-recommendations flow, eight cues, playlist creation, stripe navigation/zoom, touch loop manipulation, EQ reset, filter lock and delay tails. It distinguishes complete caption review from selected visual inspection. The gig iPad was not accessed.

The forum/help pass recovers original NI help screenshots and a period report about Freeze quantisation. Neither settles Quantize Size's relationship to ordinary Play or pending-start cancellation. Archive retrieval was limited by HTTP 429 and reader failures. No archived NI timing post was recovered.

The non-English pass adds an exact early version label, **1.0.3.182**, to the four-value quantise menu. French footage shows its selection changing from half a beat to one beat. The mapping to ordinary Play and pending-start cancellation remain unresolved.

The adjacent-frame follow-up recovers the intermediate French selections and a Spanish incoming-deck lead-in. Play appears green while a pale marker advances toward the source start, before waveform scrolling. This adds a concrete UI requirement. It does not settle the quantise mapping or second-press policy.

The controlled-test search adds Hollin Jones's public original-iPad beat-matching lesson. It explicitly labels an automatic count-in. No reviewed candidate demonstrates both a Quantize Size comparison and a second Play press during the lead-in. The course's locked preferences/playback lessons remain unreviewed leads.

The Hollin frame follow-up inspects 120 adjacent captures. It finds one uninterrupted orange Play-indicator event and about 1.93 video-UI seconds between first clear green Play and source-waveform scrolling. No distinct second activation is identifiable. The indicator appears after the button changes, so it cannot supply a calibrated input timestamp. Cancellation and quantise mapping remain unresolved.

## What this enables

This is a substantial research baseline for an independent implementation. It supplies a scope, behavioural model, journey catalogue, and a reference test programme. It does **not** establish that every interaction has been observed, that the exact NI audio algorithms are known, or that a faithful clone is already specified down to every sample and pixel.

The main remaining evidence is ordinary reference use: screen and audio captures, installed-build settings, exact gestures, and edge cases. The first sessions should settle queued Play's precise rules, the master clock, installed quantise differences, touch arbitration, effect latching, and persistence. See the capture protocol for the sequence. No decompilation is required to observe those behaviours.
