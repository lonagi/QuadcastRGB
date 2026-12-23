#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
#
# Builds QuadCast Light.app for Apple silicon and Intel, signs it and checks the result.
#
#   scripts/build-app.sh [output folder]       default: dist
#
#   SIGN_IDENTITY   for example "Developer ID Application: Name (TEAMID)". Default: ad hoc signature
#   BUILD_NUMBER    default: number of commits
#   SCRATCH_PATH    where SwiftPM keeps its files. Default: .build
#
# The app appears in the output folder only when every check has passed.

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

output="${1:-$APP_ROOT/dist}"
identity="${SIGN_IDENTITY:--}"
version="$(read_version)"
build_number="${BUILD_NUMBER:-$(git -C "$REPO_ROOT" rev-list --count HEAD 2>/dev/null || echo 1)}"
[[ "$build_number" =~ ^[0-9]+$ ]] || die "BUILD_NUMBER must be a whole number, found '$build_number'"

mkdir -p "$output"
output="$(cd "$output" && pwd)"
workshop="$(mktemp -d "$output/.building.XXXXXX")"
trap 'rm -rf "$workshop"' EXIT

say "Building $APP_NAME $version ($build_number)"
swift_flags=(
    --package-path "$APP_ROOT" --scratch-path "${SCRATCH_PATH:-$APP_ROOT/.build}"
    --configuration release --product "$EXECUTABLE" --arch arm64 --arch x86_64
)
swift build "${swift_flags[@]}"
products="$(swift build "${swift_flags[@]}" --show-bin-path)"

app="$workshop/$APP_NAME.app"
binary="$app/Contents/MacOS/$EXECUTABLE"
resources="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$resources"
cp "$products/$EXECUTABLE" "$binary"
cp "$APP_ROOT/Resources/Info.plist" "$app/Contents/Info.plist"
cp "$APP_ROOT/Resources/AppIcon.icns" "$resources/"
cp -R "$APP_ROOT/Resources/en.lproj" "$APP_ROOT/Resources/ru.lproj" "$resources/"
cp "$REPO_ROOT/LICENSE" "$resources/LICENSE.txt"

# Bundle.module looks in Contents/Resources. The root of the .app would work too, but codesign rejects it.
[[ -d "$products/QuadCastLight_GlowUI.bundle" ]] || die "SwiftPM made no resource bundle for GlowUI"
cp -R "$products/QuadCastLight_GlowUI.bundle" "$resources/"

plutil -replace CFBundleShortVersionString -string "$version" "$app/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$build_number" "$app/Contents/Info.plist"

say "Cleaning the binary"
minimum="$(plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist")"
sdk="$(xcrun --sdk macosx --show-sdk-version)"
codesign --remove-signature "$binary" # the tools below warn about the linker's own signature
# Debug entries hold paths of this Mac. Function names stay: they make crash reports readable.
strip -S "$binary"
# SwiftPM adds a search path inside Xcode. Users do not have it, and the app must not load code from there.
otool -l "$binary" | sed -n 's/^ *path \(.*\.xctoolchain.*\) (offset [0-9]*)$/\1/p' | sort -u | while IFS= read -r path; do
    install_name_tool -delete_rpath "$path" "$binary"
done
# SwiftPM writes the oldest supported system as the SDK version, and macOS would then run the app in
# compatibility mode. Apps built by Xcode carry the real SDK version, so do the same.
vtool -set-build-version macos "$minimum" "$sdk" -replace -output "$binary.new" "$binary"
mv "$binary.new" "$binary"
chmod 755 "$binary"

xattr -cr "$app"
if [[ "$identity" == - ]]; then
    say "Signing without a developer certificate (ad hoc)"
    timestamp=--timestamp=none
else
    say "Signing as $identity"
    timestamp=--timestamp
fi
codesign --force --options runtime "$timestamp" --entitlements "$APP_ROOT/Resources/App.entitlements" --sign "$identity" "$app"

say "Checking"
plutil -lint -s "$app/Contents/Info.plist"
[[ "$(lipo -archs "$binary" | tr " " "\n" | sort | xargs)" == "arm64 x86_64" ]] || die "The binary is not universal"
[[ "$(vtool -show-build "$binary" | awk '$1 == "minos" { print $2 }' | sort -u)" == "$minimum" ]] \
    || die "The binary and Info.plist disagree about the oldest supported macOS"
foreign="$(otool -L "$binary" | awk '/^\t/ && $1 !~ "^(/usr/lib/|/System/Library/)" { print $1 }' | sort -u)"
[[ -z "$foreign" ]] || die "The app needs libraries that other Macs do not have: $foreign"
# Some SwiftPM versions hard-code the build folder as the place of the resource bundle. That works only on this Mac.
if grep -qaF "$products" "$binary"; then die "The binary refers to the build folder $products"; fi
codesign --verify --strict --deep --verbose=1 "$app"
entitlements="$(codesign --display --entitlements - --xml "$app" 2> /dev/null)"
[[ "$entitlements" == *com.apple.security.device.audio-input* ]] || die "The microphone entitlement is missing"

rm -rf "$output/$APP_NAME.app"
mv "$app" "$output/$APP_NAME.app"
say "Ready: $output/$APP_NAME.app"
