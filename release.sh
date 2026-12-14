#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
build="${BUILD_DIR:-$PWD/.build}"
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
base="myspace-$version-universal.zip"
app="$build/myspace.app"
repo="lschomaker1/myspace"
if [[ -n "${NOTARY_PROFILE:-}" && -z "${SIGN_IDENTITY:-}" ]]; then
    echo "Set SIGN_IDENTITY to a Developer ID Application identity before notarizing." >&2
    exit 1
fi
./test.sh
./build.sh --universal
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    ditto -c -k --keepParent --norsrc "$app" "$build/submission.zip"
    xcrun notarytool submit "$build/submission.zip" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    spctl --assess --type execute "$app"
else
    echo "Local build only. No Apple notarization ticket." >&2
fi
ditto -c -k --keepParent --norsrc "$app" "$build/$base"
(cd "$build" && shasum -a 256 "$base" > "$base.sha256")
hash=$(awk '{print $1}' "$build/$base.sha256")
mkdir -p Casks
cat > Casks/myspace.rb <<CASK
cask "myspace" do
  version "$version"
  sha256 "$hash"

  url "https://github.com/$repo/releases/download/v#{version}/myspace-#{version}-universal.zip"
  name "myspace"
  desc "Custom names for macOS Spaces and a banner when you switch desktops"
  homepage "https://github.com/$repo"

  depends_on macos: :sonoma

  app "myspace.app"

  uninstall quit: "io.github.lschomaker1.myspace"

  zap trash: "~/Library/Preferences/io.github.lschomaker1.myspace.plist"
end
CASK
echo "Prepared $build/$base, checksum and Casks/myspace.rb"
