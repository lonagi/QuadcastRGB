#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
#
# Makes a signed and notarised release on this Mac. Publishes nothing: at the end it prints the command that would.
#
#   SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" NOTARY_PROFILE=quadcastlight scripts/release.sh
#
# docs/RELEASING.md explains both variables.

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

[[ "${SIGN_IDENTITY:-}" == "Developer ID Application: "* ]] || die "Set SIGN_IDENTITY to a Developer ID Application certificate"
[[ -n "${NOTARY_PROFILE:-}" ]] || die "Set NOTARY_PROFILE to credentials saved with xcrun notarytool store-credentials"

version="$(read_version)"
tag="v$version"
output="$APP_ROOT/dist"
cd "$REPO_ROOT"

[[ -z "$(git status --porcelain)" ]] || die "There are uncommitted changes. A release must match a commit"
[[ "$(git rev-parse --quiet --verify "refs/tags/$tag^{commit}")" == "$(git rev-parse HEAD)" ]] \
    || die "The current commit is not tagged $tag. Tag it, or change Resources/VERSION"
mkdir -p "$output"
"$APP_ROOT/scripts/release-notes.sh" "$version" > "$output/notes.md"

say "Running the tests"
swift test --package-path "$APP_ROOT"

"$APP_ROOT/scripts/package.sh" "$output"

say "Done. Nothing has been published. To make a draft release on GitHub:"
printf '\n    git push origin %s\n' "$tag"
printf '    gh release create %s --draft --verify-tag --title "HyperX QuadCast Light %s, unofficial macOS port" --notes-file %q' "$tag" "$version" "$output/notes.md"
for file in "$output/$FILE_NAME-$version.dmg" "$output/$FILE_NAME-$version.zip" "$output/$FILE_NAME-$version-sha256.txt"; do printf ' %q' "$file"; done
printf '\n\n'
say "Run both right after each other. The tag also starts the release workflow, which leaves an existing release alone: its last job turns red, that is expected."
