#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
build="${BUILD_DIR:-$PWD/.build}"
mkdir -p "$build/cache"
swiftc -module-cache-path "$build/cache" Sources/{Spaces,Banner,StripOverlay,LabelAccess,StripGeometry}.swift Tests/main.swift -o "$build/tests"
"$build/tests" "$@"
