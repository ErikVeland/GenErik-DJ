# Full Fidelity 2.0 Implementation Plan

> **For agentic workers:** Use `superpowers:executing-plans` to implement this plan task by task. Use checkbox steps for tracking.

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

## Serial plan sequence

| Order | Plan | Completion evidence |
| ---: | --- | --- |
| 1 | [Shared sync core](2026-12-10-sync-core-plan.md) | Three-way merge, versioned history, coordinated writes, idle gating and fake-adapter tests pass. |
| 2 | [rekordbox](2026-12-10-rekordbox-plan.md) | The same rekordbox entries update in both directions after restart, with unknown XML retained. |
| 3 | [Traktor Pro](2026-12-10-traktor-pro-plan.md) | The qualified Traktor Pro version updates the same NML entries in both directions after restart. |
| 4 | [Serato](2026-12-10-serato-plan.md) | The qualified Serato version updates the same tracks and crates in both directions after restart. |
| 5 | [TDJ1 fidelity and release](2026-12-10-tdj1-release-plan.md) | Current-source fidelity evidence, explicit difference decisions and A10X release acceptance are recorded. |

Complete each plan in order. The shared sync-core plan must add a durable journalled multi-file transaction before the Serato writer. Do not parallelise connector work. The repository rules keep the iPad as the active target and Erik as the acceptance tester. Each code change uses a short-lived feature branch in the project folder. Merge verified changes to `main` before a build or handover.

The formats for Traktor Pro and current Serato are not qualified yet. Their plans start with version-specific evidence gates. If either vendor path cannot safely update existing entries, stop before its writer and return with the evidence. Do not mark that library supported or substitute a one-way transfer.
