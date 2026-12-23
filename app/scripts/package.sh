#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
#
# Makes every file of a release: app, disk image, ZIP and checksums. Used by release.sh and by GitHub Actions.
#
#   scripts/package.sh [output folder]       default: dist
#
#   SIGN_IDENTITY and NOTARY_PROFILE turn on signing and notarisation. Without them the files end in -unsigned.

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

output="${1:-$APP_ROOT/dist}"
version="$(read_version)"
scripts="$APP_ROOT/scripts"

if [[ -n "${NOTARY_PROFILE:-}" && -z "${SIGN_IDENTITY:-}" ]]; then die "NOTARY_PROFILE needs SIGN_IDENTITY"; fi

"$scripts/build-app.sh" "$output"
"$scripts/check-app.sh" "$output/$APP_NAME.app"
# The app gets its own ticket first, so the copy in the ZIP and the one dragged out of the disk image
# also open on a Mac without internet.
if [[ -n "${NOTARY_PROFILE:-}" ]]; then "$scripts/notarise.sh" "$output/$APP_NAME.app"; fi

rm -f "$output/$FILE_NAME-$version"*
"$scripts/make-dmg.sh" "$output"

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    "$scripts/notarise.sh" "$output/$FILE_NAME-$version.dmg"
    write_checksums "$output" "$FILE_NAME-$version" # the ticket changed the disk image
    say "Checking the way Gatekeeper does"
    spctl --assess --type execute --verbose=2 "$output/$APP_NAME.app"
    spctl --assess --type open --context context:primary-signature --verbose=2 "$output/$FILE_NAME-$version.dmg"
fi
