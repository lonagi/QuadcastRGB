#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
#
# Packs QuadCast Light.app into a disk image and a ZIP and writes their SHA-256 sums.
#
#   scripts/make-dmg.sh [folder with QuadCast Light.app]       default: dist
#
#   SIGN_IDENTITY   signs the disk image too. Default: no signature
#
# The files are called QuadCast-Light-1.2.3.dmg when the app is notarised. Otherwise the name ends in
# -unsigned or -not-notarised.

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

folder="$(cd "${1:-$APP_ROOT/dist}" && pwd)"
app="$folder/$APP_NAME.app"
[[ -d "$app" ]] || die "No $APP_NAME.app in $folder. Run scripts/build-app.sh first"
codesign --verify --strict --deep "$app"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
base="$FILE_NAME-$version$(name_suffix "$app")"

width=640 height=400 icon=128
left=170 right=470 row=165
title_bar=32

workshop="$(mktemp -d "$folder/.packing.XXXXXX")"
# The window layout remembers where the image was made, so that must be a place that says nothing about this Mac.
draft_folder="$(mktemp -d /private/tmp/quadcastlight-dmg.XXXXXX)"
volume=""
eject() {
    [[ -n "$volume" ]] || return 0
    for _ in 1 2 3 4 5; do
        if hdiutil detach -quiet "$volume"; then volume=""; return 0; fi
        sleep 1 # Spotlight may still be looking at it
    done
    hdiutil detach -quiet -force "$volume" && volume=""
}
trap 'eject || true; rm -rf "$workshop" "$draft_folder"' EXIT

# GitHub's Macs sometimes answer "Resource busy". It passes, so try again. No -quiet: it would hide the reason.
retry() {
    local try
    for try in 1 2 3 4 5; do
        "$@" && return 0
        warn "$1 $2 failed, try $try of 5"
        if ((try < 5)); then sleep $((try * 5)); fi
    done
    return 1
}
attach() { hdiutil attach -nobrowse -noautoopen -noverify -plist "$@" > "$workshop/mounted.plist"; }

# Mounts an image without showing it in Finder and sets $volume.
mount_image() {
    local info="$workshop/mounted.plist" i=0
    retry attach "$@"
    volume=""
    while plutil -extract "system-entities.$i" xml1 -o /dev/null "$info" 2> /dev/null; do
        volume="$(plutil -extract "system-entities.$i.mount-point" raw "$info" 2> /dev/null)" && break
        volume=""
        i=$((i + 1))
    done
    [[ -n "$volume" ]] || die "The disk image did not mount"
}

# A nicer window. The disk image is complete without it, so a failure here is only a warning.
lay_out_window() {
    mkdir "$volume/.background" \
        && xcrun swiftc -O "$APP_ROOT/scripts/make-dmg-background.swift" -o "$workshop/make-dmg-background" \
        && "$workshop/make-dmg-background" "$volume/.background/background.tiff" $width $height $left $right $row \
        && xcrun clang -fobjc-arc -Wno-deprecated-declarations -framework Foundation -framework CoreServices \
            "$APP_ROOT/scripts/make-dmg-layout.m" -o "$workshop/make-dmg-layout" \
        && "$workshop/make-dmg-layout" "$volume" .background/background.tiff $width $((height + title_bar)) $icon \
            "$APP_NAME.app" $left $row Applications $right $row \
        && cp "$APP_ROOT/Resources/AppIcon.icns" "$volume/.VolumeIcon.icns" \
        && xattr -wx com.apple.FinderInfo "$(printf '0%.0s' {1..16})0400$(printf '0%.0s' {1..44})" "$volume" # "has a custom icon"
}

say "Packing $base.dmg"
mkdir "$workshop/content"
ditto "$app" "$workshop/content/$APP_NAME.app"
ln -s /Applications "$workshop/content/Applications"
megabytes=$(($(du -sm "$workshop/content" | cut -f1) + 20))
retry hdiutil create -ov -volname "$APP_NAME" -srcfolder "$workshop/content" -fs HFS+ -format UDRW -size "${megabytes}m" "$draft_folder/draft.dmg" > /dev/null

mount_image -readwrite "$draft_folder/draft.dmg"
lay_out_window || warn "The disk image will open as a plain window"
rm -rf "$volume/.fseventsd" "$volume/.Trashes"
eject
retry hdiutil convert "$draft_folder/draft.dmg" -ov -format ULFO -o "$workshop/$base.dmg" > /dev/null
if [[ -n "${SIGN_IDENTITY:-}" && "$SIGN_IDENTITY" != - ]]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$workshop/$base.dmg"
fi

say "Packing $base.zip"
ditto -c -k --sequesterRsrc --keepParent "$app" "$workshop/$base.zip"

say "Checking"
hdiutil verify -quiet "$workshop/$base.dmg"
mount_image -readonly "$workshop/$base.dmg"
codesign --verify --strict --deep "$volume/$APP_NAME.app"
[[ "$(readlink "$volume/Applications")" == /Applications ]] || die "The Applications link is missing"
if [[ -f "$volume/.DS_Store" ]] && grep -qaF "${HOME#/}" "$volume/.DS_Store"; then die "The disk image holds a path of this Mac"; fi
eject
mkdir "$workshop/unzipped"
ditto -x -k "$workshop/$base.zip" "$workshop/unzipped"
codesign --verify --strict --deep "$workshop/unzipped/$APP_NAME.app"

mv -f "$workshop/$base.dmg" "$workshop/$base.zip" "$folder/"
write_checksums "$folder" "$base"
say "Ready: $folder/$base.dmg"
