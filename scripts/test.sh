#!/bin/bash
# Runs the tests. With only the Command Line Tools installed, SwiftPM doesn't
# find Swift Testing by itself, so point it at the copy they ship.
set -euo pipefail
cd "$(dirname "$0")/.."
DEV="$(xcode-select -p)"
FLAGS=()
if [[ "$DEV" == *CommandLineTools* ]]; then
    FW="$DEV/Library/Developer/Frameworks"
    LIB="$DEV/Library/Developer/usr/lib"
    FLAGS=(-Xswiftc -F -Xswiftc "$FW" -Xlinker -F -Xlinker "$FW"
           -Xlinker -rpath -Xlinker "$FW" -Xlinker -rpath -Xlinker "$LIB")
fi
exec swift test --scratch-path .build/tests ${FLAGS[@]+"${FLAGS[@]}"} "$@"
