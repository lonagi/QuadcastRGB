#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
#
# Sends an app or a disk image to Apple for notarisation, waits, and attaches the ticket to it.
#
#   scripts/notarise.sh <QuadCast Light.app or .dmg>
#
#   NOTARY_PROFILE    name of the saved credentials, see docs/RELEASING.md. Required
#   NOTARY_KEYCHAIN   keychain file that holds them. Default: the login keychain

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

item="${1:-}"
[[ -e "$item" ]] || die "usage: scripts/notarise.sh <$APP_NAME.app or .dmg>"
[[ -n "${NOTARY_PROFILE:-}" ]] || die "Set NOTARY_PROFILE, see docs/RELEASING.md"
is_ad_hoc "$item" && die "$item has no Developer ID signature, Apple would reject it"

credentials=(--keychain-profile "$NOTARY_PROFILE")
[[ -z "${NOTARY_KEYCHAIN:-}" ]] || credentials+=(--keychain "$NOTARY_KEYCHAIN")

workshop="$(mktemp -d)"
trap 'rm -rf "$workshop"' EXIT
upload="$item"
if [[ -d "$item" ]]; then
    upload="$workshop/$(basename "$item").zip" # the service does not take folders
    ditto -c -k --sequesterRsrc --keepParent "$item" "$upload"
fi

say "Waiting for Apple to check $(basename "$item")"
xcrun notarytool submit "$upload" "${credentials[@]}" --wait --timeout 30m --output-format json > "$workshop/answer.json" \
    || { cat "$workshop/answer.json" >&2; die "notarytool failed"; }
status="$(plutil -extract status raw "$workshop/answer.json")"
if [[ "$status" != Accepted ]]; then
    xcrun notarytool log "$(plutil -extract id raw "$workshop/answer.json")" "${credentials[@]}" >&2 || true
    die "Apple answered: $status"
fi
xcrun stapler staple -q "$item"
xcrun stapler validate -q "$item"
say "Notarised: $(basename "$item")"
