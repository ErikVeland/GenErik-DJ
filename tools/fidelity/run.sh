#!/bin/bash
set -euo pipefail

if [[ $# -lt 2 || $# -gt 3 ]]; then
    echo "Usage: $0 TDJ1_ARMV7_EXECUTABLE NEW_RESULT_DIRECTORY [ORIGINAL_COLLECTION_NML_OR_GZIP]" >&2
    exit 2
fi

FidelityRoot="$(cd "$(dirname "$0")/../.." && pwd)"
python="${GENERIK_FIDELITY_PYTHON:-python3}"
absolute() {
    "$python" -c 'import sys; from pathlib import Path; print(Path(sys.argv[1]).resolve())' "$1"
}
reference="$(absolute "$1")"
output="$(absolute "$2")"
collection=""
if [[ $# == 3 ]]; then collection="$(absolute "$3")"; fi
cd "$FidelityRoot"

source="$(git rev-parse main)"
if ! git diff --quiet "$source" -- Replica/Sources Replica/Package.swift; then
    echo "Run the benchmark with application sources from main." >&2
    exit 2
fi
"$python" - "$reference" <<'PY'
import hashlib
import json
import sys
from pathlib import Path

import capstone
import unicorn

rubric = json.loads(Path("tools/fidelity/rubric.json").read_text())
with Path(sys.argv[1]).open("rb") as archive:
    if hashlib.file_digest(archive, "sha256").hexdigest() != rubric["reference_sha256"]:
        raise SystemExit("Use the TDJ1 1.6.8.67 ARMv7 executable from the rubric.")
PY

mkdir -p "$(dirname "$output")"
mkdir "$output"
printf '%s\n' "$source" > "$output/app-source.txt"
shasum -a 256 tools/fidelity/rubric.json > "$output/rubric.sha256"
"$python" tools/fidelity/arm_loader.py "$reference" > "$output/arm-loader.json"
export CLANG_MODULE_CACHE_PATH="$FidelityRoot/Replica/.cache/clang"
export SWIFTPM_MODULECACHE_OVERRIDE="$FidelityRoot/Replica/.cache/swift"
export GENERIK_FIDELITY_LOADER_INPUT="$output/arm-loader.json"
export GENERIK_FIDELITY_LOADER_OUTPUT="$output/host-loader.json"
export GENERIK_FIDELITY_RECOMMENDATIONS_INPUT="$FidelityRoot/tools/fidelity/recommendation_catalogue.json"
export GENERIK_FIDELITY_RECOMMENDATIONS_OUTPUT="$output/host-recommendations.jsonl"
export GENERIK_EXPORT_EVIDENCE="$output/exports"

build_flags=(--package-path Replica --build-system native --scratch-path .build)
swift build "${build_flags[@]}" --build-tests -j 2 --disable-index-store -debug-info-format none -Xswiftc -gnone     > "$output/host-build.log" 2>&1
products="$(swift build "${build_flags[@]}" --show-bin-path 2> "$output/products-path.log")"
xcrun clang++ -dynamiclib "$products"/CTDJTransport.build/*.o -framework Accelerate -o "$output/transport.dylib"     > "$output/transport-build.log" 2>&1

host_cases=(
    offlineFidelityLoader
    offlineFidelityRecommendations
    fixedRateSlicerColdRowsKeepAudioUntilReadyAndCancelSafely
    superSlicerFluxReleaseKeepsOtherDeckSamplesAndClockExact
    superSlicerPitchRateFollowsTheRowAndStaysFixedWithinIt
    stripePinchKeepsTheCentreAndHandsOffEitherFinger
    stripePinchEndsTogetherAndCancellationRestoresFollowing
    stripePreviewJumpUsesSyncAndQuantizeSizeDuringTheFirstBeat
    ipadRecommendationPartnerBoostAndPlayedWindowChangeOrder
    ipadRecommendationMixRequiresSustainedCentredPlayback
    offlineFidelityHistoryTimerOverlap
    ipadRecommendationRecencyRequiresMasterAndUsesLoadTime
    verticalEQTapsCentreButDragsThroughIt
    RecordingExportTests
    traktorPreparationPreservesEditsReanalysisAndDeletedCuesAcrossRestart
    detectedTraktorPreparationBypassesMusicalAnalysisForExactNativeIdentity
    extendedRecordingRolloverRetainsIncompleteAudioOnOpenFailure
    faderLiveInputRestoresAnAcceptedValueWhileTheNativeQueueIsFull
    performanceCuesAndPreferencesSurviveRestart
    twoFingerLoopRetainsTouchUpWhileMixing
    dismissingAStreamedLoopResumesTheFluxSelectedPlayhead
    queuedLoopPreparesTheExactStreamedEntryDuringKeyLockChange
    reliableControlWaveformReleaseSurvivesQueuePressure
    effectDisplayKeepsHardwareXLockAndCancellationAcrossSlotChanges
)
filter="$(IFS='|'; printf '%s' "${host_cases[*]}")"
host_status=0
swift test "${build_flags[@]}" --skip-build --filter "$filter" > "$output/host-cases.log" 2> "$output/host-cases.stderr.log" || host_status=$?
printf '%s\n' "$host_status" > "$output/host-test-status.txt"
score_args=(--reference "$reference" --transport "$output/transport.dylib"
    --tool "$products/tdj-tool" --output "$output" --source "$source")
if [[ -n "$collection" ]]; then score_args+=(--collection "$collection"); fi
"$python" tools/fidelity/benchmark.py "${score_args[@]}"
exit "$host_status"
