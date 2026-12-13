# Full Fidelity 2.0 Implementation Plan

> **For agentic workers:** Use the workflow order below to choose the next task. Use the linked plans for implementation and evidence.

**Goal:** Ship iPad support for two-way sync with rekordbox, Traktor Pro and Serato while meeting the approved TDJ1 and A10X release gates.

**Architecture:** Build a shared, format-independent sync model and coordinated file transaction. Add one tested adapter for each DJ library. Keep synchronization outside the live surface and defer it during playback, loading and recording.

**Tech Stack:** Swift 6, SwiftUI, Foundation, FoundationXML, Swift Testing and the existing native audio engine. Add no package dependency without a reviewed need.

**Spec:** [Full fidelity 2.0 design](../specs/2026-12-10-full-fidelity-2-0-design.md)

## Global Constraints

- The active application target is iPadOS 17 or later. Do not add a companion target without a project-rule change.
- Sync work must defer while GenErik DJ plays, loads or records.
- Do not copy, move or rename audio files. Approved Serato metadata tag writes may change tag bytes only; the encoded audio sample payload must remain byte-for-byte identical, with no re-encoding.
- Preserve manual edits, deliberate clears and fields that the connector does not support.
- Do not claim support from a parser test alone. Verify each connector against the same existing entry after the DJ app restarts.
- Do not claim TDJ1 fidelity or gig readiness from host tests or build success alone.
- Do not claim 2.0 release readiness until all three library round trips and the A10X and TDJ1 gates pass.

## Review Focus

- A missing field can mean unknown data, not a deliberate clear. Test that it leaves the target unchanged in the sync-core plan.
- Duplicate or ambiguous track IDs can point to the wrong audio. Test that the adapter blocks writes in the owning connector plan.
- A provider file can change after the proposal is built. Test that the transaction detects the new revision and leaves it untouched in the sync-core plan.
- Playback can start during sync preparation. Test that the sync worker yields before it reads or writes in the sync-core plan.
- An exchange file can update a detached library. Test that the vendor app changes the existing entry after restart in each connector plan.

## Start with complete workflows

Start from the latest signed iPad candidate and record its build and source. Use existing evidence to mark each workflow as passed, failed or unverified. Record host results separately from A10X and vendor acceptance.

| Priority | Run this workflow | What decides the next change |
| ---: | --- | --- |
| 1 | Play deck A through the original Z1. Browse, load a long uncached track on B, cue it in headphones, Sync and mix it in. Start with the [existing A10X baseline](../../coordination/completion-programme.md#first-test-on-the-a10x). | Identify the first reproducible interruption to audio, touch, or the mix. |
| 2 | Repeat the mix with TDJ1 gestures: waveform and stripe navigation, a saved-loop recall and release, and overlapping touch controls. Bring the same tracks and preparation to both apps where possible. | Identify the first audible or observable difference that affects the DJ's action. Record any conflict with an explicit GenErik behaviour for Erik to decide. Use the [TDJ1 plan](2026-12-10-tdj1-release-plan.md) to isolate it. |
| 3 | For each vendor in order, prove one round trip on an existing track in a disposable collection. Start with a cue or grid edit. Verify the same entry after the exact vendor app restarts, then verify the reverse edit. Check writable access through the iPad file provider. | If the route fails or required inputs are missing, record the failed step or missing input. Prove the route before expanding field and playlist coverage. |

Map the available evidence across all three priorities before deepening any one case. While device testing is deferred, record what host evidence covers and prepare the workflow for Erik's handover. Continue with the highest priority workflow that can move forward.

Investigate a narrow case when a workflow exposes a failure or an existing release gate needs specific evidence. Make the smallest safe change, then repeat the whole affected workflow. Group remaining rates, formats and timing variants by risk. Keep their open evidence visible. Use the frozen rubric and existing release gates for qualification.

Report progress as a workflow outcome, its first blocker and the next check. Include the build, source and test environment. Count a workflow as passed only when the required end-to-end evidence exists.

## Implementation plans and dependencies

| Plan | Completion evidence |
| --- | --- |
| [Shared sync core](2026-12-10-sync-core-plan.md) | Three-way merge, versioned history, coordinated writes, idle gating and fake-adapter tests pass. |
| [rekordbox](2026-12-10-rekordbox-plan.md) | The same rekordbox entries update in both directions after restart, with unknown XML retained. |
| [Traktor Pro](2026-12-10-traktor-pro-plan.md) | The qualified Traktor Pro version updates the same NML entries in both directions after restart. |
| [Serato](2026-12-10-serato-plan.md) | The qualified Serato version updates the same tracks and crates in both directions after restart. |
| [TDJ1 fidelity and release](2026-12-10-tdj1-release-plan.md) | Current-source fidelity evidence, explicit difference decisions and A10X release acceptance are recorded. |

Qualify the connectors serially in the order shown. The shared sync-core plan must add a durable journalled multi-file transaction before the Serato writer. Use the workflow priorities above to schedule TDJ1 work and prepare the A10X handover. The repository rules keep the iPad as the active target and Erik as the acceptance tester. Each code change uses a short-lived feature branch in the project folder. Merge verified changes to `main` before a build or handover.

The formats for Traktor Pro and current Serato are not qualified yet. Their plans start with version-specific evidence gates. If either vendor path cannot safely update existing entries, stop before its writer and return with the evidence. Do not mark that library supported or substitute a one-way transfer.
