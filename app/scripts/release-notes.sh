#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
#
# Prints the release notes of one version, taken from CHANGELOG.md.
#
#   scripts/release-notes.sh [version] [--unsigned]       default: the version in Resources/VERSION
#
#   --unsigned   adds how to open an app that Apple has not checked

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

version="" unsigned=no
for argument in "$@"; do
    case "$argument" in
        --unsigned) unsigned=yes ;;
        *) version="$argument" ;;
    esac
done
version="${version:-$(read_version)}"

notes="$(awk -v heading="## $version" '
    /^## / { inside = ($0 == heading || index($0, heading " ") == 1); next }
    inside { print }
' "$REPO_ROOT/CHANGELOG.md")"
[[ -n "${notes//[[:space:]]/}" ]] || die "CHANGELOG.md has no section '## $version'"
file="$FILE_NAME-$version.dmg"
if [[ "$unsigned" == yes ]]; then file="$FILE_NAME-$version-unsigned.dmg"; fi
cat << NOTE
<img src="https://raw.githubusercontent.com/lonagi/QuadcastRGB/v$version/docs/images/cover.webp" alt="QuadCast Light">

**To install, download [$file](https://github.com/lonagi/QuadcastRGB/releases/download/v$version/$file), open it and drag the app to Applications.**

Unofficial, free and open source (GPL-2.0-only). Not made by or affiliated with HyperX or HP. Based on the work of [Ors1mer](https://gitlab.com/Ors1mer/QuadcastRGB).

NOTE

# Before the changelog: whoever comes for the download has to see it first.
if [[ "$unsigned" == yes ]]; then
    cat << 'NOTE'
### The first time, macOS will warn you

This build has not been checked by Apple, so macOS refuses to open it once. To open it anyway:

1. Open QuadCast Light and close the warning. Do not move the app to the Trash.
2. Open System Settings, then Privacy & Security, and scroll down.
3. Next to the line about QuadCast Light click Open Anyway and confirm. macOS says the app may cause harm and asks for your Mac password, this is expected.

You need to do this once per version. macOS may also ask for microphone access again after an update.

NOTE
fi

printf '## What is new\n\n'
printf '%s\n' "$notes" | sed '/./,$!d'
