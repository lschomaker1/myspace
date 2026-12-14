#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
build="${BUILD_DIR:-$PWD/.build}"
app="$build/myspace.app"
mkdir -p "$build/cache" "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
architectures=("$(uname -m)")
if [[ ${1:-} == --universal ]]; then architectures=(arm64 x86_64); fi
slices=()
for arch in "${architectures[@]}"; do
    slice="$build/myspace-$arch"
    xcrun swiftc -swift-version 5 -target "$arch-apple-macosx14.0" -module-cache-path "$build/cache" \
        -O Sources/*.swift -o "$slice"
    slices+=("$slice")
done
xcrun lipo -create "${slices[@]}" -output "$app/Contents/MacOS/myspace"
if [[ -n "${SIGN_IDENTITY:-}" ]]; then
    codesign --force --sign "$SIGN_IDENTITY" --options runtime --timestamp "$app"
else
    codesign --force --sign - --timestamp=none "$app"
fi
codesign --verify --strict "$app"
echo "Built $app"
