# R1456 · Consolidate verified rhythm and waveform recovery

The [R1452 workspace](r1452-retained-caf-waveforms.md) had full saved rhythm for 6,017 of 6,036 recordings. It already held the rebuilt waveforms for 17 earlier recordings outside the saved Music catalogue. The matching rhythm replies were still in the [R1230 archive](r1230-unlisted-audio.md).

The Mac verified the 17 payload digests against the private transfer manifest. The production reader checked each full audio identity, generation 14 profile and coverage. It rejected each payload when checked against a different recording in this batch.

The production save reopened with full rhythm for 6,034 of 6,036 recordings. All 17 added results cover the complete source, for a total of 1,779,125,177 frames. The same 17 recordings retained their grids and complete waveform bins. Fifteen have a selected key. Applying the same replies again kept the same revision.

The Mac compared file digests before and after the save. All 167 waveform files, all 1,896 arrangement files and the performance state matched. The protected preparation also passed the production readback.

The two unresolved identities matched none of the 93,624 keys in the original plan. The 92,672 retained R156 outbox records and the available export receipts also supplied no exact match. The current iPad downloads and physical A10X acceptance remain open.

The verified workspace and its evidence are local under `TestBuilds/r1456`. The evidence includes `consolidated.json`, `workspace-inventory.json`, the archive reply digests and the source commit.

## Completed offline arrangement readback

The app reopened all 17 recovered recordings through its usual deck arrangement reader. The Mac used a temporary copy and disabled network access. The deck opened no audio. All 17 full waveforms and saved grids reopened. The deck loaded 1,593 sections and 136 eligible cues.

The first probe checked the field for accepted rhythm. These recordings store their recovered profile in the saved rhythm field. The recheck used that field and also passed the production arrangement checks.

The completed batch kept the library, all 1,896 existing arrangements and 167 waveforms byte for byte. Shutdown encoded the performance file again. Every parsed performance value matched the original. The final readback and both file checks are in `TestBuilds/r1470`.
