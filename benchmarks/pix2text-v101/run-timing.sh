#!/bin/bash
set -euo pipefail

directory="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$directory/../.." && pwd)"
runtime="${LATEXSHOT_RECOGNITION_PYTHON:?Set the pinned runtime Python path}"
model="${LATEXSHOT_MODEL_DIRECTORY:?Set the pinned model directory}"
scratch="$(mktemp -d /tmp/latexshot-capture-timing.XXXXXX)"
echo "Scratch workspace $scratch"

cp -R "$root/Package.swift" "$root/Package.resolved" "$root/Sources" "$root/Tests" "$scratch"
cp "$directory/CaptureTiming.swift" "$scratch/Tests/LaTeXShotAppTests/"
swiftc -swift-version 6 "$directory/FixtureWindow.swift" -o "$scratch/fixtures"
swift build --package-path "$scratch" --build-tests

"$scratch/fixtures" "$root/benchmarks" "$scratch/cases.json" &
fixture_pid=$!
trap 'kill "$fixture_pid" 2>/dev/null || true; wait "$fixture_pid" 2>/dev/null || true' EXIT
for attempt in {1..100}; do
    if [[ -s "$scratch/cases.json" ]]; then break; fi
    kill -0 "$fixture_pid"
    sleep 0.05
done
test -s "$scratch/cases.json"

LATEXSHOT_TIMING_CASES="$scratch/cases.json" \
    LATEXSHOT_RECOGNITION_PYTHON="$runtime" \
    LATEXSHOT_MODEL_DIRECTORY="$model" \
    swift test --package-path "$scratch" --skip-build --filter CaptureTiming
