#!/bin/sh
# Builds build/djilink.app. Env: DJILINK_SIGN_IDENTITY (codesign identity; "-" for ad hoc).
set -eu
cd "$(dirname "$0")/.."

# SwiftPM records the deployment target as the SDK version, which makes AppKit draw the window in
# compatibility mode. Record the real SDK.
swift build -c release --product DjilinkApp \
  -Xlinker -platform_version -Xlinker macos -Xlinker 15.0 -Xlinker "$(xcrun --show-sdk-version)"
bin="$(swift build -c release --show-bin-path)"

app=build/djilink.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/DjilinkApp" "$app/Contents/MacOS/"
cp scripts/Info.plist "$app/Contents/"
# Optional picture of the device, kept out of git. Without it the app draws its own.
[ -f Local/device.png ] && cp Local/device.png "$app/Contents/Resources/"

identity="${DJILINK_SIGN_IDENTITY:-}"
if [ -z "$identity" ]; then
  # The certificate hash, so that no name is printed.
  identity="$(security find-identity -v -p codesigning | awk '/"Apple Development:/ { print $2; exit }')"
fi
codesign --force --timestamp=none --sign "${identity:--}" "$app"
codesign --verify --strict "$app"
if [ -n "$identity" ] && [ "$identity" != "-" ]; then kind="a developer identity"; else kind="an ad hoc signature"; fi
echo "Built $app (signed with $kind)"
