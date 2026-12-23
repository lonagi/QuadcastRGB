#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
#
# Starts a copy of QuadCast Light.app in demo mode and checks that it stays up. The copy runs from another folder,
# so an app that only finds its files on the Mac that built it fails here and not at a user's desk.
#
#   scripts/check-app.sh [path to QuadCast Light.app]       default: dist/QuadCast Light.app

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

app="${1:-$APP_ROOT/dist/$APP_NAME.app}"
seconds=5
[[ -d "$app" ]] || die "No app at $app"

codesign --verify --strict --deep "$app"

elsewhere="$(mktemp -d)"
pid=""
finish() {
    if [[ -n "$pid" ]]; then kill "$pid" 2> /dev/null || true; wait "$pid" 2> /dev/null || true; fi
    rm -rf "$elsewhere"
}
trap finish EXIT

mkdir "$elsewhere/Another folder"
ditto "$app" "$elsewhere/Another folder/$APP_NAME.app"
say "Starting the demo from another folder"
"$elsewhere/Another folder/$APP_NAME.app/Contents/MacOS/$EXECUTABLE" --demo > "$elsewhere/output.txt" 2>&1 &
pid=$!

for ((i = 0; i < seconds * 2; i++)); do
    sleep 0.5
    if ! kill -0 "$pid" 2> /dev/null; then
        cat "$elsewhere/output.txt" >&2
        pid=""
        die "The app quit by itself within $seconds seconds"
    fi
done
say "The app starts and finds its resources"
