#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
compiler=(swiftc -O -target arm64-apple-macos14.0 -module-cache-path "$TMPDIR/AlterEgoModules")
"${compiler[@]}" Audio.swift Stream.swift Tests/main.swift -o "$work/pitch"
"$work/pitch"
# Compile the AppKit delegate as a library alongside the comparison test entry point.
sed 's/^@main @MainActor$/@MainActor/' AlterEgo.swift > "$work/Studio.swift"
"${compiler[@]}" "$work/Studio.swift" Audio.swift Interface.swift LiveCheck.swift Monitor.swift Recorder.swift Stream.swift Tests/Comparison/Check.swift -o "$work/compare"
"$work/compare"
cd "$work"
"$root/AlterEgo.app/Contents/MacOS/AlterEgo" --test-controls
