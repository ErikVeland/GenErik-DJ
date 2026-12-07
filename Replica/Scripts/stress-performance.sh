#!/bin/bash
set -euo pipefail
TDJ_PERFORMANCE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$TDJ_PERFORMANCE_ROOT"
TDJ_PERFORMANCE_OUTPUT="${1:?Supply a fresh output directory}"
if [[ -e "$TDJ_PERFORMANCE_OUTPUT" ]]; then echo 'Output already exists; preserve earlier evidence.' >&2; exit 2; fi
mkdir -p "$TDJ_PERFORMANCE_OUTPUT"
{
  find Sources/CTDJTransport -type f | LC_ALL=C sort
  printf '%s\n' Scripts/performance-render-stress.cpp Scripts/stress-performance.sh
} | while IFS= read -r source; do
  shasum -a 256 "$source"
done > "$TDJ_PERFORMANCE_OUTPUT/sources.sha256"
objects=()
for unit in TDJTransport TDJStreaming TDJRecording TDJCallbackMetrics TDJKeylockDiagnostics; do
  object="$TDJ_PERFORMANCE_OUTPUT/$unit.o"
  xcrun clang -O3 -std=c11 -I Sources/CTDJTransport/include -c "Sources/CTDJTransport/$unit.c" -o "$object"
  objects+=("$object")
done
xcrun clang++ -O3 -std=c++17 -I Sources/CTDJTransport/include -I Sources/CTDJTransport/Vendor \
  Sources/CTDJTransport/TDJKeylock.cpp Scripts/performance-render-stress.cpp "${objects[@]}" \
  -framework Accelerate -o "$TDJ_PERFORMANCE_OUTPUT/check"
"$TDJ_PERFORMANCE_OUTPUT/check" "$TDJ_PERFORMANCE_OUTPUT/result.json" "${2:-30}" "${3:-0}" "${4:-0}" "${5:-0}"
