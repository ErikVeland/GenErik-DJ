# Traktor DJ 1.x iPad gesture fidelity

Scope reviewed on 30 October 2026: this document records original-product requirements or dated reference research. It does not certify current replica implementation. See [current shared implementation and verification](../../Replica/Status.md). Original evidence dates and unresolved fidelity requirements are retained.

The performer explicitly requires **all original iPad gestures to work 1:1**, including selection, gridding, zoom and two-dimensional filter control. This is a completion requirement, not an optional polish pass. [R5, 25 October 2026]

The target remains **1.6.8 / 1.6.8.67**. Historical sources establish capabilities within their recorded scope. They do not settle every target-build contact, release or timing rule. Source IDs resolve in [Sources and evidence](06-sources-and-evidence.md).

## Current result: incomplete

The 26 October implementation adds native contact tracking, cue slots, timed jumps, two-finger loop creation/movement/resize, Freeze and Loop Slicer, Flux, filter locks, touch faders and three FX slots. Ten focused engine/workflow tests pass. See [implementation and limits](../../Replica/Gestures.md). Original-app comparisons and physical iPad acceptance remain outstanding. Functional development workflows do not establish 1:1 fidelity.

The 28 October update restores the flag-opened cue drawer, three FX tabs sharing one XY pad, separate Equalizer/Filter tabs and vertical EQ/volume faders. All eight base and three named DLC effects have independent DSP implementations. Grid markers, preview return, contact-mode cancellation and blank Freeze regions have additional regression checks. Original Mac Z1 filter/FX routing has synthetic report tests. The machine-readable contract records these routes and supporting checks while retaining unverified fidelity status.

A button, menu, mouse interaction, keyboard shortcut or controller mapping does not replace the original iPad gesture. A two-dimensional filter must reproduce both cutoff and resonance, activation, release, lock and persistence, as well as their audible response. Similar appearance alone is insufficient.

## Gesture coverage and acceptance

The [machine-readable contract](contracts/gesture-fidelity.json) retains source IDs, inventory links, implementation gaps and reference trials for each row. `partial` means a development route exists, not verified fidelity. `unresolved` identifies missing reference rules, not permission to omit the behavior. This checklist supplements the full inventory and must expand when further original gestures are recovered.

| ID | Gesture family | Implementation | Required comparison |
| --- | --- | --- | --- |
| G01 | Browser access | partial | Swipe from original eligible regions; compare threshold, direction, cancellation and drawer animation. |
| G02 | Selection and directional loading | partial | Select without loading; drag each way; reverse, abandon and repeat; test stopped, playing and queued destinations. |
| G03 | Browser navigation and playlist selection | partial | Compare scrolling, selection retention, search, sort, edit ticks, playlist creation and dismissal without disturbing playback. |
| G04 | Artwork suggestions entry | partial | Tap each destination artwork while either or both decks play; compare context and return selection. |
| G05 | Tempo wheel | partial | Rotate through angle wrap in both directions; lift, recontact and use the other deck simultaneously. |
| G06 | Stripe inspection | partial | Move the window during playback, release, then dismiss; compare audible position and restored viewport. |
| G07 | Stripe pinch zoom | partial | Pinch and spread the red window; compare anchor, bounds, navigation side effects and scale after mode changes. |
| G08 | Beat-tap timed jump | partial | Inspect another region and tap a beat; compare acceptance, quantisation, audible jump and view follow. |
| G09 | Waveform scrub and paused seek | partial | Drag while playing and paused; compare source motion, sound, snap and release with Flux on/off. |
| G10 | Grid entry, phase and exit | partial | Enter grid edit, move waveform against grid, release and leave; compare phase, viewport, playback and saved state. |
| G11 | Downbeat and tempo correction | partial | Select each downbeat and correct tempo; compare bar origin, tap timing, precision and cue/loop effects after reload. |
| G12 | Grid pinch, snapping and four-beat inspection | partial | Establish presence and touch mapping on target build; distinguish viewport zoom from BPM/grid-spacing changes. |
| G13 | Hotcue create, recall, delete and stored loops | partial | Compare all slots, empty/occupied taps, deletion entry, cue types, quantisation, paused triggering and loop recall after reload. |
| G14 | Two-finger loop creation | partial | Touch two beat positions in both contact orders; compare endpoints, snapping, minimum separation and preset-loop interaction. |
| G15 | Two-finger loop movement | partial | Hold both fingers and translate forward/back; compare retained length, movement steps, sound and file boundaries. |
| G16 | Loop pinch resize | partial | Pinch/spread an active loop; compare discrete lengths, retained anchor and transition into translation. |
| G17 | Loop release and boundary behavior | unresolved | Resolve dismissal contacts and timing; compare exit with Flux on/off and loops near track boundaries. |
| G18 | Freeze and Loop Slicer | partial | Freeze while playing, tap/hold slices, vary zoom and move region; repeat inside a loop with each quantise setting and Freeze on Load. |
| G19 | Flux and overlapping releases | partial | Overlap scrub, cue, slice and loop holds; release in both orders and compare audible and continuing positions. |
| G20 | SuperSlicer modes | partial | Establish installed modes/unlock state; compare Scratch, Brake, Reverse, Slice and Pitch-shift zones, contacts and release. |
| G21 | EQ drawer, reset and multitouch | partial | Open original drawer; drag bands and volume independently, tap centres, and test second-finger temporary values/release against reference. |
| G22 | Two-dimensional filter | partial | Sweep X and Y separately/together; compare centre, edges, sound, initial contact, lift, bypass and restart. |
| G23 | Filter lock and hidden drawer | partial | Lock during a held gesture; lift, hide/reopen drawer, unlock and recontact; compare sound and retained coordinates. |
| G24 | FX drawer, selection, XY and locks | partial | Open drawer, tap effect, hold/drag selector down, shape XY, lock/release and hide; compare slots, tail and persisted Y. |
| G25 | Crossfader and headphone touch | partial | Move fader while touching EQ/filter on either deck; compare cue toggles, monitor blend and control ownership. |
| G26 | Hardware and touch coexistence | partial | Move Z1 filter X while touching Y; compare feedback, takeover, mode changes and retained Y. |
| G27 | Recording, settings and help routes | partial | Compare recording start/stop, saved-set selection/loading/export and gesture help entry/dismissal on target build. |
| G28 | Multitouch arbitration and interruption | partial | Exercise both decks and overlapping controls; add/remove contacts, leave bounds, cancel touches, interrupt app and rotate during a hold. Compare reference outcomes without stuck controls or unintended actions. |

## Input and state comparison protocol

For each trial, retain the reference build, hardware, track, grid, source position, playing/paused/queued state, Sync, Flux, loop/slice mode, zoom, settings, drawer state and existing contacts. Record finger identities and positions, contact order, movement, lift order and cancellation. Distinguish touch acceptance, visual feedback, scheduled execution and audible result.

Compare intermediate states as well as the final result. Include original hit regions, movement thresholds, axis curves, snapping, anchors, bounds, touch-down/up action edges and timing. Measure tolerances from the reference rather than inventing equivalence thresholds. Test both decks independently and together. Retain reference and replica video/audio and event traces where available.

Run each applicable trial while stopped, playing and awaiting a synced launch. Include recontact, extra fingers, reverse direction, out-of-bounds movement, interrupted touches, overlay transitions, rotation and restart. Investigate unsupported combinations against the original rather than assigning preferred behavior.

Period reviews describe the temporary second-finger EQ value. The [EQ release findings](#eq-centre-taps-and-two-finger-release--6-december-2026) trace that behaviour in the target build. Grid pinch must be resolved separately from stripe zoom. Loop dismissal finger count remains unresolved in the recovered tutorial evidence. Do not silently promote these details to facts.

## Initial source-audit findings — 25 October 2026

These findings record the pre-implementation state. The updated machine-readable contract and implementation notes describe the changes made on 26 October.

- `ReplicaView.swift`, `ReplicaView`: a simultaneous upward drag on the deck stack can observe gestures from child surfaces. Check filter, grid, stripe and loop interactions before accepting browser gesture ownership.
- `ReplicaView.swift`, `StripeView`: navigation drag and magnification run simultaneously. Compare pinch anchoring and unintended viewport movement on iPad.
- `ReplicaView.swift`, `DeckView`: waveform drag only edits grids. There is no beat-tap jump, scrub, two-finger loop or Freeze handler. The mixer overlay adds a high-priority no-op drag whose runtime arbitration is unverified.
- `ReplicaView.swift`, `LoadSlider`: the 22-point release threshold is a development choice, not a recovered original measurement.
- `MixerView.swift`, `DeckMixerView`: X and Y update independently through the shared mixer. Release persists preferences, but the filter enable button does not implement original lock/release behavior. Generic EQ sliders and a Reset EQ button do not establish original centre-tap or multi-finger support.
- `ReplicaModel.swift`: filter Y is retained and persisted, but this does not prove original per-deck defaults, pickup, bypass or shutdown semantics.

These are source findings and runtime risks, not observed iPad failures. This pass made no speculative gesture-policy changes and did not operate a device.

## Completion gate

1. Resolve each original gesture's presence and version using evidence. Retain justified absence where applicable.
2. Implement the confirmed touch sequence and its sound, timing, feedback and state transitions.
3. Pass the same sequence on the replica on an authorised multitouch iPad, with reference results retained.
4. Pass overlap, cancellation and persistence checks. Desktop tests and simulator compilation are supporting checks only.
5. Keep the overall status incomplete while any required behavior is missing or unmatched.

The gig iPad remains untouched. This requirement does not authorise acquisition, deployment, jailbreak work or live trials on that device.

## Pending gesture evidence review — 28 October 2026

**Grid pinch:** The publisher's 1.5 App Store notes list pinch-to-zoom and magnetic snapping. The 1.6.8 trace below resolves when the pinch changes the grid. [Archived release notes](https://djworx.com/traktor-dj-1-5-superslicer-beyond/).

**Loop dismissal:** the [29 October primary-frame review](sources/loop-dismissal-primary-frames-2026-10-29/review.json) corrects the earlier grouping of S16 and S24. Official S16 narration describes a two-finger tap; its obscured contacts do not establish a downward swipe. Historical S24 shows downward hand motion and the loop indicator changing from green to gray after withdrawal, supporting that motion beyond its narration. Finger count, exact release sequence and recognition thresholds remain obscured. Screenshot compositor lag prevents frame-exact timing conclusions. Neither 2013 demonstration establishes 1.6.8 parity. Keep the current two-contact development route distinct from verified target behaviour; G17 remains open. Sources: [S16 official tutorial](https://www.youtube.com/watch?v=B_8eahCGr1k), [S24 original follow-up](https://www.youtube.com/watch?v=kc99WythujM).

**SuperSlicer:** direct review of NI's 1.5 announcement now confirms three stacked family selectors and three vertical action regions. The 21-second frame reads Brake, Scratch and Reverse from top to bottom; the 32-second frame reads Pitch Up, Slice and Pitch Down. The first selector's loop-stutter association follows the adjacent demonstration and remains a contextual inference. The [archived primary frames and hashes](sources/superslicer-primary-frames-2026-10-29/review.json) record the observations and resolution limits. Source: [NI's SuperSlicer announcement](https://www.youtube.com/watch?v=oRNAV-GlH18).

The 29 October reconstruction replaces the flat mode menu with that family/region structure. Nine focused software checks pass, including streamed cold-action cancellation, action changes at a fixed horizontal position, overlapping contacts and deck isolation. Two actual-view offscreen previews were inspected. Equal-third hit boundaries, icon spacing, the initial family and existing rate laws remain development choices. The user later authorised an educated guess for unresolved Loop Stutter lengths. The implemented development policy repeats the full, half or quarter playable slice in the top, middle or bottom region, with at least one frame and no pitch change. Twelve private offline checks passed before guarded integration, including clipped slices, row changes, cancellation, Flux and exact other-deck output. The repeat lengths remain provisional rather than verified original behavior. Original scratch/brake/pitch sound, release ownership, unlock/default/persistence rules and target 1.6.8 equivalence remain open; G20 stays partial. See [implementation and validation](../../Replica/Gestures.md).

## Two-finger loop move, resize and release — 5 December 2026

NI's tutorial shows two fingers moving a loop together and pinching to change its length. A later segment shows multitouch on mixer sliders and XY pads. The clips leave simultaneous loop and mixer contact, the loop's resize steps and its release rule open. [Loop demonstration](https://www.youtube.com/watch?v=B_8eahCGr1k&t=78s) · [Mixer demonstration](https://www.youtube.com/watch?v=B_8eahCGr1k&t=211s)

In the archived ARMv7 build 1.6.8.67, `EAGLView` enables multitouch at `0x3c68d8`. Its release handler at `0x3c7534` reads the release location and the previous location and passes both to the input dispatcher. It then checks whether the event has any contacts outside the ending set before calling the view-wide cleanup path at `0x3c7788`. The release handlers for `UIDeckFrameTablet` at `0x8df30`, `UIEQPane` at `0x94f9c` and `UIXFadeStrip` at `0xfaaf8` each look up the ending contact in their own list. This supports separate contact ownership for the deck, EQ and crossfader. The exact loop-specific lift order, pinch thresholds and audible response during simultaneous use remain open. [Archive](https://archive.org/details/Traktor_DJ_1.6.8_ios_8.2)

GenErik DJ applies the final adjustment when the first loop finger lifts. It keeps the edit when the second finger lifts and ignores other waveform contacts until they lift. Cancellation before both loop fingers lift restores the prior bounds. The existing downward dismissal takes effect after both loop fingers lift. A move keeps the loop's beat length at the file edges. A centred pinch keeps the start fixed. Returning to the old bounds supersedes a move that is still preparing streamed audio. On iPad, the crossfader owns a separate contact and retains its final position on release.

Host tests cover both lift orders and interleaved EQ and crossfader changes with both decks playing. They also cover file edges, Flex Grid, cancellation of a pending streamed move and the existing dismissal. The physical comparison of simultaneous contacts and the audible transition remains open for the next device review.

## Loop exit with Flux on and off — 5 December 2026

The early iPad demonstration shows the loop turning off as the deck advances through the same waveform passage. The elapsed display reads 1:20 in both frames. Matching the blue waveform shapes shows forward movement of about 91 pixels. The edit and frame capture limit the comparison to the local passage. They leave the exact release sample open. [Endo's demonstration](https://www.youtube.com/watch?v=kc99WythujM&t=629s) · [Saved frames and capture limits](sources/loop-dismissal-primary-frames-2026-10-29/review.json)

NI's iPad controller tutorial explains that Flux keeps the track running in musical time during a loop and resumes from where uninterrupted playback would have reached. The iOS chapter of the S4 MK2 manual confirms the phrasing behaviour. In the archived ARMv7 build 1.6.8.67, the loop-end routine at `0x1790e8` handles two deck stream states. The recovered path leaves the exact Sync phase correction on touch dismissal open. [NI Flux demonstration](https://www.youtube.com/watch?v=3U7LqCkYeWc&t=262s) · [NI manual, page 85](https://www.native-instruments.com/fileadmin/ni_media/downloads/manuals/traktor/traktor_kontrol_s4_mk2_manual_english.pdf#page=85) · [1.6.8 archive](https://archive.org/details/Traktor_DJ_1.6.8_ios_8.2)

GenErik DJ exits an ordinary loop at the audible playhead with Flux off or at the continuing playhead with Flux on. R625 adds TDJ1's small phase correction to the [synced Flux exit](#flux-return-after-a-synced-beatgrid-edit--7-december-2026). If the Flux position has reached the end of the file, the deck ends there. The audio planner uses the same destination. The ordinary loop ends after both dismissal fingers lift.

The host checks cover both settings with Sync enabled, exact release frames, Flex Grid, and end-of-file playback. They also exercise the two-finger dismissal on streamed audio. The older saved-loop recall fixture now starts playback before it moves the playhead to the tail. The separate Sync gesture and reload assertion also fails on the previous renderer because its phase query returns no value.

## Freeze and Loop Slicer release — 5 December 2026

NI's iPad tutorial shows Freeze holding the waveform while audio keeps playing. It shows Loop Slicer dividing a running loop into slices for taps and holds. The iOS chapter of the S4 MK2 manual describes ordinary Freeze as cue-point playback that can continue past the visible region. NI's later tutorial explains the continuing track in Flux and uses Flux in its Loop Slicer demonstration. [Freeze and Loop Slicer demonstration](https://www.youtube.com/watch?v=B_8eahCGr1k&t=49s) · [NI Flux demonstration](https://www.youtube.com/watch?v=3U7LqCkYeWc&t=262s) · [Loop Slicer with Flux](https://www.youtube.com/watch?v=4Gu9yFE5-Oo&t=70s) · [NI iOS manual, pages 87–90](https://www.native-instruments.com/fileadmin/ni_media/downloads/manuals/traktor/traktor_kontrol_s4_mk2_manual_english.pdf#page=87)

The 1.6.8.67 archive has separate Freeze and Loop Slicer help entries. Its ARMv7 build also has distinct references for the cold-cue and slicer paths. These sources establish the mode distinction and the purpose of Flux. The four exact touch-up positions, including how TDJ1 chooses the phase inside a running loop, still need a paired capture. [Archived build](https://archive.org/details/Traktor_DJ_1.6.8_ios_8.2) · [Original in-app help](10-archived-forums-and-in-app-help.md)

| Mode while playing | GenErik DJ with Flux off | GenErik DJ with Flux on |
| --- | --- | --- |
| Freeze | Continue from the slice's audible frame and play through the track. | Resume at the continuing track position. If it has reached the end, end playback there. |
| Loop Slicer | Keep the full loop active and continue it from the audible frame within its bounds. | Keep the full loop active and resume from the position it would have reached without the slice hold. |

The host checks use the last held slice, both Flux settings, streamed audio and a Flex Grid with a tempo change. They check that the slice release keeps Freeze armed and preserves Sync. The parent loop playhead and the continuing track position advance separately during the hold. This is the chosen GenErik interpretation of the original workflow. The exact TDJ1 touch-up clock and physical listening remain open.

Two older host checks set their test viewport before they enabled Freeze. The previous renderer also missed those touches. The checks now set the viewport after Freeze opens.

## SuperSlicer touch and release — 5 December 2026

NI’s demonstration and the archived 1.6.8.67 iPad layout agree on the first selector’s rows. Brake is at the top, Scratch in the middle and Reverse at the bottom. The second selector shows Pitch Up, Slice and Pitch Down. The archived ARMv7 code loads the `slicerrow` field at `0xf3256` when the deck UI builds a command. A separate scratch-return helper at `0x34618` supports a return path for scratch gestures. These excerpts leave the exact timing and the effect-specific Flux conditions open. [NI SuperSlicer demonstration](https://www.youtube.com/watch?v=oRNAV-GlH18&t=20s) · [Saved frames](sources/superslicer-primary-frames-2026-10-29/review.json) · [1.6.8 archive](https://archive.org/details/Traktor_DJ_1.6.8_ios_8.2)

NI’s iPad Flux tutorial explains that the track keeps its place during a scratch or loop. A period hands-on account describes an automatic baby scratch and reports faster playback with Pitch Up and slower playback with Pitch Down. The available sources leave the original Scratch movement, Brake curve, Pitch rates and per-effect release frames open. [NI Flux demonstration](https://www.youtube.com/watch?v=3U7LqCkYeWc&t=262s) · [DJWORX hands-on report](https://djworx.com/traktor-dj-1-5-superslicer-beyond/)

| Effect | GenErik DJ while held |
| --- | --- |
| Scratch | Follow the drag in either direction. A stationary touch event sets the scratch speed to zero. Keep the same Flux clock when Scratch takes over from another row. |
| Brake | Slow forward playback as the finger moves down through the Brake row. The bottom of the row holds the audible playhead still. |
| Reverse | Enter from the last playable sample of the chosen slice and move backwards. A quantised touch uses that same entry at the scheduled beat. |
| Pitch | Use the Pitch Up or Pitch Down rate while the row is held. R630 replaces the earlier finger-height curve with the [archived row coefficients](../../docs/coordination/fidelity-capture-r630.md#2-effects-and-overlapping-gestures). |

On lift, all four effects restore forward playback at the deck's ordinary rate. With Flux off, playback continues from the audible frame. With Flux on, it resumes at the track position it would have reached. If a parent loop is still active, Flux resumes at the continuing position inside that loop. Release retains Sync without a second phase jump. The Scratch drag and Brake stop follow the earlier touch acceptance in [the gesture guide](../../Replica/Gestures.md).

The host checks cover touches and lifts with both Flux settings, Sync enabled, a running parent loop, and no parent loop. They also cover row changes into Scratch, quantised Reverse, resumed audio and the other deck's audio and clock. The touch-up rules are verified in GenErik DJ. A paired TDJ1 capture would be needed to verify the four effects at sample level.

## Loop Stutter touch, release and feedback — 6 December 2026

The iPad layout in TDJ1 1.6.8.67 places the Loop Stutter labels in this order from top to bottom. The archived image files read `1/3`, `1/2` and `Slice`. NI's launch video also shows the loop selector and demonstrates three actions per slice. The supplied Pitch screenshot shows how the selected action is marked on the waveform. [1.6.8 archive](https://archive.org/details/Traktor_DJ_1.6.8_ios_8.2) · [NI demonstration](https://www.youtube.com/watch?v=oRNAV-GlH18&t=42s)

The ARMv7 initializer at `0x32cda6` names the Loop bank and loads row mode IDs 1, 2 and 5 in bottom-to-top order from `0x32d2a0`. The mode table initialized at `0x17d322` gives those modes divisors of 4096, 8192 and 12288 in Q12 units. The slicer code at `0x177210` derives a slice length from the bounds and slice count. The mode lookup and division at `0x177410–0x17743a` use the divisors 1, 2 and 3 for the repeating length. These paths establish slice-relative fractions.

| Row | Repeat while held in GenErik DJ |
| --- | --- |
| Top · ⅓ | The first third of the selected slice |
| Middle · ½ | The first half of the selected slice |
| Bottom · Slice | The full selected slice |

The original dispatcher at `0x3606a–0x36088` takes the release path when no slice contacts remain. NI's Flux tutorial explains that a loop can release into the position the track would have reached while the loop was held. GenErik continues from the audible frame with Flux off. With Flux on, it resumes the continuing track or the continuing position inside an active parent loop. The source evidence leaves the exact original release frame and all multi-contact combinations open. [NI Flux tutorial](https://www.youtube.com/watch?v=3U7LqCkYeWc&t=262s)

GenErik highlights the touched row in its own waveform overlay and outlines the repeat currently playing. The row responds on contact, including while a repeat waits for the next quantise boundary. The outline follows the bounds the audio engine has applied. The highlight clears on lift or cancellation. Ordinary Freeze uses the full slice when SuperSlicer is off. Host checks cover all three repeat lengths and release frames, both Flux settings, a running parent loop, streamed audio, row changes, and cancellation. The host preview shows the active Loop Stutter and Pitch rows.

## EQ centre taps and two-finger release — 6 December 2026

The archived iPad layout gives Low, Mid, High and Volume separate faders. The EQ pane tracks each touch by ID and forwards movement and release to the fader assigned on contact. In build 1.6.8.67, the pane sets the three bands to a normalised centre of 0.5 at `0x93554–0x93564`. The fader tests the handle first. Its track-touch path at `0x3b74b0–0x3b7504` sets the neutral value within 7.5% of the centre on either side. The movement path maps the drag continuously. A period hands-on review describes tapping the centre line to reset one band. [TDJ1 archive](https://archive.org/details/Traktor_DJ_1.6.8_ios_8.2) · [Digital DJ Tips hands-on review](https://www.digitaldjtips.com/reviews/traktor-dj-ipad/)

The pane enables the second contact on EQ and Volume. The movement handler saves each contact's position before deciding which contact controls the fader. The release handler at `0x3b796a–0x3b79d6` removes the ending contact and recalculates the value of the remaining contact. This lets one finger retain a setting while the other makes a temporary cut or boost. [NI performing tutorial](https://www.youtube.com/watch?v=B_8eahCGr1k&t=211s) · [Resident Advisor hands-on review](https://ra.co/reviews/12524)

| Contact | GenErik DJ response |
| --- | --- |
| Tap the centre line on Low, Mid or High | Set that band to unity. |
| Grab and drag the handle | Keep the grab point and move smoothly through centre. |
| Hold one finger and add a second on the same fader | Use the second finger's position while the first finger can still move. |
| Lift the second finger first | Return to the first finger's latest position. |
| Lift the first finger first | Keep the second finger in control. Its final value stays on lift. |

A simultaneous lift or cancellation restores the latest primary value in GenErik DJ. The archive processes individual releases. Exact simultaneous event ordering and physical feel remain open. The host checks cover native mixer values, a full command queue, drawer cancellation and the other deck's rendered stereo output.

## Beatgrid pinch, phase and downbeat — 7 December 2026

The iPad layout in TDJ1 1.6.8.67 has a stationary four-beat guide. The waveform pinch maps the midpoint of the two contact positions to the midpoint of their original source frames. The waveform scale follows their horizontal separation. The BPM preview uses the span between the first and last guide lines. The release handler passes those guide endpoints to the grid engine, which uses their distance to fit four beats. When one contact remains, the handler copies its current position into the next gesture's baseline. [Archived TDJ1 1.6.8](https://archive.org/details/Traktor_DJ_1.6.8_ios_8.2).

| Path | ARMv7 evidence |
| --- | --- |
| Editor entry | `0xf1800–0xf1ad4` places the bar containing the current waveform center between the guide lines. [Guide entry replay](../../docs/coordination/fidelity-1.5.1.md#four-beat-guide-when-the-editor-opens). |
| Pinch preview | `0xf6800–0xf69ee`, `0xf7560–0xf773a`. The editor uses the midpoint and separation. Guide bounds correspond to 40–250 BPM in `0xf2304–0xf234e`. The renderer stores whole 100 ns ticks per waveform column, and the tempo preview reads that scale. [Pinch scale and limits](../../docs/coordination/fidelity-1.5.1.md#beat-fix-pinch-scale-and-limits). |
| Second contact | `0xf51b6–0xf5360` stores the new touch's source position and keeps the first touch's original source timestamp. At `0xf5c50`, the first lift promotes the second contact if the original first contact lifts. [Contact handoff replay](../../docs/coordination/fidelity-1.5.1.md#second-contact-during-a-beat-fix-drag). |
| Final lift after a pinch | The original primary contact retains its start point. A promoted second contact starts from its last moved point. The outgoing `0x93` uses this stored start and the last moved position, including when there is no move after the pinch. [Move and final lift replay](../../docs/coordination/fidelity-1.5.1.md#final-release-of-the-surviving-beat-fix-contact). |
| Pinch release | `0xf5980–0xf5a02` sends the guide frames. Event `0x95` becomes `0x3f` at `0x331c6`. The engine derives the period at `0x58590–0x58644` and calls the four-beat fit at `0x586f2`. GenErik maps both visible guide edges before it starts the fit. [Guide marks and fitted grids](../../docs/coordination/fidelity-1.5.1.md#magnetic-fit-marks-from-the-displayed-guide). |
| Phase release | Single-contact release `0x93` at `0xf5b96` becomes grid command `0x37` at `0x33066`. In the engine, `0x58162–0x581a4` compares the absolute phase delta with 15% of a beat from the displayed guide timestamps. Larger moves can use the four-beat fit at `0x5828a`. The short path clears both guides at `0x587f0` and writes the signed interval with the 44.1 kHz record writer at `0x5b030`. [Guide cutoff replay](../../docs/coordination/fidelity-1.5.1.md#magnetic-cutoff-from-the-displayed-guide). |
| Numbered downbeat | Selection event `0xa9` becomes grid command `0x37` with an index from 0 to 3 at `0x335b0–0x3361e`. The engine dispatches indices 1 through 3 at `0x586fa–0x5871e`. The worker at `0x5b5f0` rounds one output beat before it advances the origin. Done has its own close event `0x9f` at `0xf2618`. [Numbered origin replay](../../docs/coordination/fidelity-1.5.1.md#numbered-downbeat-selection-writes-the-bar-origin). |
| Waveform tap | Event `0x94` sends the release timestamp and signed beat interval. The translator at `0x3324c` forwards only the interval and deck ID. The direct grid writer adds the interval and writes the origin in 44.1 kHz record units at `0x5b154–0x5b1ac`. GenErik applies this edit on release in the fixed-grid editor. [Waveform record replay](../../docs/coordination/fidelity-1.5.1.md#waveform-tap-record-conversion). |
| View after the grid write | The notification from `0x61058` refits the open editor at `0xeed08–0xeed24`. The display tick at `0xf6d90` interpolates centre and scale for 150 ms. [Viewport replay](../../docs/coordination/fidelity-1.5.1.md#viewport-after-an-accepted-fixed-grid-edit). |

GenErik DJ previews beat spacing during the pinch, applies the edit at first lift and rebases any remaining finger. A stationary pair of contacts leaves the grid as it was. A fixed-grid phase drag uses whole waveform points on release before it checks the magnetic cutoff. A numbered beat tap applies the downbeat. Done closes the editor. Locked grids can still scroll and zoom. [Guide coordinates and phase release](../../docs/coordination/fidelity-1.5.1.md#four-beat-guide-coordinates-and-phase-release).

The editor commits the grid. The playback engine decides whether that edit moves the playhead. [Synced beatgrid edits](#synced-beatgrid-edits--7-december-2026).

GenErik's fixed-grid editor uses the prepared transient events for magnetic fitting when they are ready. It keeps the preview visible until it can commit the result. If those events are unavailable, it uses the archived empty-event fit. Flex Grid keeps its map update and safety rules. R756 through R765 recovered the fit, event detection and cache path. R766 connects them to grid release. R768 matches the missing-cache path. Physical touch, guide placement and audible transitions still need a paired check. [Magnetic fit before the cache is ready](../../docs/coordination/fidelity-1.5.1.md#magnetic-grid-release-before-the-cache-is-ready).

Twelve Mac host checks passed for source `015108bf3`. They cover stationary and moving pinches, release, cancellation, the remaining contact, phase and downbeat timing, saved state, and the magnetic fit with consistent, sparse or conflicting attacks.

## Synced beatgrid edits — 7 December 2026

TDJ1 1.6.8.67 applies grid edits at a transport update. Depending on the edit and the active decks, it can move the audio position or move the shared clock to the edited grid.

| Deck state and edit | Observed engine rule |
| --- | --- |
| Stopped with Sync on | Accept the grid and retain the source position. |
| Two linked decks playing, phase or downbeat edit | Match the Sync clock's position within a four-beat bar. Choose the matching bar nearest the old source position on the new grid. |
| Only one eligible synced deck playing outside a loop, phase or downbeat edit | Keep the audio position and align the clock to the edited grid. See the [stopped follower trace](#stopped-synced-deck-after-a-master-grid-edit--7-december-2026). |
| Synced deck playing, tempo fit | The paired deck handler uses the nearest matching four-beat bar. The Beat Fix Apply writer uses a separate clock update when the edited deck is the sole eligible synced deck. |

The phase and downbeat handler at `0x5b030` checks for a sole eligible deck at `0x43c5c` and passes the edited grid to `0x17ecd0`. The engine projects the existing position to the update time at `0x17edec–0x17ee70`. The paired path selects the new beat at `0x17ef0e–0x17efca`, and the sole-deck path skips that bar selection at `0x17eefa–0x17ef0c`. The tempo-fit path at `0x17e948` selects the beat at `0x17eb82–0x17ec46`. Both paths re-anchor playback through `0x1791e0` or the loop-aware handler `0x179638`. The render handoff at `0x1793be–0x1793e2` passes a source sample position and update time.

GenErik DJ applies these rules to edits of an existing fixed grid. Audio preparation uses the same source target as the render path. R624 covers the [active-loop case](#synced-beatgrid-edits-with-an-active-loop--7-december-2026). R627 corrects the original reading of the solo phase and downbeat path outside a loop.

ARMv7 replay matched GenErik's bar selection for 1,049 inputs in each of the two archive routines. The inputs included positions before beat one and ties half a bar away. Nine native playback checks passed on `40db7fb38`. Six of the same checks failed on the previous engine at `879a52577`. The other three cover a stopped deck, playback with Sync off, and a grid update outside the editor.

Ten focused Swift tests passed across 17 cases. They check that audio preparation and playback select the same frame, that the other deck keeps its position and speed, and that the one-beat rule and queued-start cancellation still work. Two older queued-start assertions failed in the wider check. A replay against `879a52577` reproduced both values. The queued position was frame 0 and playback began at output frame 467.

## Synced beatgrid edits with an active loop — 7 December 2026

TDJ1 keeps Loop In and Loop Out anchored to the same source audio. It chooses the synced target and then uses the loop length to handle Loop Out. This also works if a short loop contains no full-bar phase match.

| Target | Playback in the archive |
| --- | --- |
| Before Loop In | The scheduler plays the lead-in from the target. The clock projects the equivalent position inside the loop. They meet at Loop In. |
| At Loop In or inside the loop | Playback starts at the target and repeats at Loop Out. |
| Exactly at Loop Out | The clock can report the end at the boundary. The next playable sample comes from Loop In. |
| Past Loop Out | Retain the overshoot modulo the loop length. A target a quarter beat past Loop Out resumes a quarter beat after Loop In. |

The change paths convert both saved loop edges through source time before using the new grid at `0x17ee82–0x17eeb8` and `0x17eaf8–0x17eb2e`. They pass both edges and the selected target to `0x179638`. The voice stores the loop span at `0x17978a–0x1797ac`. The clock normalises the position around the loop at `0x17679e–0x176b78`. The scheduler sets the first interval and advances repeats at `0x17b13e–0x17b236` and `0x17b2d6–0x17b318`. An interval ends at Loop Out. A target before Loop In can start the first interval earlier.

GenErik prepares the audio for the resulting source position and projects the waveform into the loop during a lead-in. It limits a lead-in that would start before the file to the first audio frame. The render position uses Loop In at an exact wrap. The grid edit keeps the loop edges, Sync intent and Flux clock. [Flux return after an edit](#flux-return-after-a-synced-beatgrid-edit--7-december-2026).

The GenErik audio target and loop clock model matched 270 archive replays. Fourteen detailed replays also traced scheduled source offsets at and around both edges. Eleven native playback checks passed on `f18ecb17b`. They include phase, paired downbeat and tempo edits. The streamed lead-in produced zero missing output frames with Key Lock on and off. Four focused edge cases failed on the previous transport at `df2c8297a`.

Eight focused Swift tests passed across 32 cases. They cover both edges with Key Lock on and off, the waveform during a lead-in, source preparation, Flux continuation and stream recovery. The one-beat rule and queued-start cancellation also passed.

## Flux return after a synced beatgrid edit — 7 December 2026

TDJ1 keeps the continuing Flux clock in musical time while the loop plays. A phase edit, downbeat change or tempo fit can move the frame for that beat. On release, TDJ1 takes the continuing beat and resolves it to a source position with the edited grid. The loop position and its wraps use a separate clock.

The Flux clock anchor is stored by `0x20c0ba`. The phase and tempo edit paths update the voice grid and apply the active loop through `0x179638`. The ordinary loop release at `0x183100` reads the continuing beat at `0x183228` through `0x20c160`. With Sync on, `0x20c160` finds the nearest matching half-beat phase of the master clock. It applies the correction only when the distance is less than 0.0125 beats. The selected beat goes to `0x1790e8` and `0x1791e0`, which converts it to the edited grid's audio frame at `0x1785f0`.

GenErik applies the new grid to the continuing beat as soon as the edit commits. That keeps the Flux marker and the streamed audio preparation in agreement. Selecting beat one across a bar boundary applies the forward downbeat shift. The ordinary synced Flux exit applies the same small phase correction. GenErik resumes at the first audio frame if the target is before the file and ends playback if it reaches the file end. Physical transition sound remains open.

The archive replay matched 1,090 release-phase selections. The original routine corrects an offset of 51 ticks in either direction and keeps an offset of 52 ticks. A second replay verified that the exit passes the selected beat through to the voice and that changing the grid changes the source sample for that beat.

On `723848a48`, 10 native cases and 33 focused Swift cases passed. They cover phase, tempo and downbeat edits, the correction cutoff, Flux off, the file edges, and preservation of the other deck's playback position. Both streamed tempo-fit checks returned at the expected frame with zero missing output frames, with Key Lock on and off. Five of six focused native cases failed on `d0d874428` before the change.

## The other synced deck during a beatgrid edit · 7 December 2026

When two synced decks play different tracks, a phase, downbeat or tempo edit applies to the edited track. The other track continues from its current position at the same rate. The edit gives the other deck no new phase target to follow.

TDJ1 1.6.8.67 sends phase edits and tempo fits through the deck list. The phase handler at `0x17ecd0` and tempo handler at `0x17e948` each compare both words of the loaded track ID with the grid's track ID. A mismatch skips the grid and playhead update. The shared-clock check at `0x43c5c` skips the clock re-anchor when another eligible synced deck is playing. The paired tempo-fit path reads the current shared BPM at `0x05bd40` for the rate update. It uses the edited BPM as the source tempo of the edited track.

The ARMv7 replay passed 16 track-ID routing checks and seven clock eligibility checks. A second voice with the same track ID also reaches the grid update. The replay checked that routing decision. The full playback response with two copies of the same track remains open. R627 covers the [stopped follower on a different track](#stopped-synced-deck-after-a-master-grid-edit--7-december-2026).

GenErik DJ already matches the different-track case on app source `31f74163f`. The Mac render regression compared the follower's output sample for sample over 16 blocks after each edit, including loop wraps with Flux enabled. All six combinations of phase, downbeat and tempo fit with Key Lock on and off produced identical follower audio and transport state to an unedited run.

The 31 focused transport cases and three interface cases passed. The tempo fit checks used A and B in turn to set the shared clock. The existing unsynced copy check now targets only the two decks its fixture loads. The separate `gridEditsPersistWithoutChangingDeckIdentityOrDetectedTempo` test stopped at file import because its library stayed empty.

## Stopped synced deck after a master grid edit · 7 December 2026

TDJ1 keeps the stopped deck on the selected audio frame when the playing deck uses a different track. A phase or downbeat edit on the sole playing synced deck keeps its audio in place outside a loop. The shared clock moves forward to the phase of the edited grid. Synced Play reads that phase when you press Play, so an edit can change the start frame or turn an immediate start into a queued start. The earlier tempo probe measured the deck handler. R932 follows Beat Fix Apply through the writer and verifies the solo shared BPM change. [Beat Fix writer replay](../../docs/coordination/fidelity-1.5.1.md#beat-fix-tap-collection-and-apply)

At `0x17edf2–0x17ee24`, TDJ1 projects the playing deck's position in source time. At `0x17eeea–0x17ef0c`, it converts that position using the new grid and skips the paired bar selector. The clock update at `0x181ca8` routes a clock offset to the stopped deck at `0x181f90`. This leaves the stopped source beat at deck offset `0x3c` intact. Play reads that beat at `0x181352` and uses the latest shared clock position for the one-beat rule. The tempo-fit route at `0x40bf6` reads the playing voice's effective BPM separately from the grid's source BPM.

GenErik keeps the reference audio in place and updates the clock at the render boundary for this phase and downbeat case. It preserves the shared phase for an existing launch queue, the active loop recorder or a playing pattern. The stopped deck keeps its original frame until Play. A second Play cancels a queue and restores the unrounded frame. Beat Lock off starts there immediately.

The archive replay passed 54 clock, cue and Play comparisons, 12 source position checks and one effective BPM check. The four new phase and downbeat cases failed on `9a2a7eaeb` before the fix. All 50 focused Swift transport cases and three interface cases passed on `058c67f84`. With streamed audio, the test cue stayed at frame 16,500 until Play, queued frame 16,000 and started at output frame 12,500. Both Key Lock settings had zero missing output frames. Same-track copies and physical touch and audio remain open.

## The same track on both decks · 7 December 2026

TDJ1 applies a fixed-grid phase, downbeat or tempo change to each voice with the edited track ID. The ARMv7 replay covered a playing copy and a stopped copy for each edit. Six different-ID controls left the other voice alone. A 150 BPM fit gave the second playing voice a rate of 0.8 with the reference clock at 120 BPM. In the parked cue case with a saved source timestamp, a phase change kept the cue within one fixture sample. The next Play used the edited grid and queued the new launch. The replay stops before sound output.

GenErik DJ sends one command for an explicit fixed-grid edit when the same track is already loaded more than once. The renderer checks each load generation and prepares each change before it updates any deck. It checks the combined streaming capacity when the copies share a source. Once the renderer accepts the edit, the app updates the live copies' preparation and saves the track's grid. The stopped copy retains its exact source frame. Its next Play uses the new grid. A separate load or unrelated track keeps its own playback state.

Actual touch-to-audio timing, listening and extended A10X performance remain open. See the [fidelity work record](../../docs/coordination/fidelity-1.5.1.md).
