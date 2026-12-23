# SPDX-License-Identifier: GPL-2.0-only
# Shared by the other scripts. Source it, do not run it.

set -euo pipefail

APP_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$APP_ROOT/.." && pwd)"

APP_NAME="QuadCast Light"     # the app in Finder and the disk image
EXECUTABLE="QuadCastLight"    # the product in Package.swift and the program inside the app
FILE_NAME="QuadCast-Light"    # downloads. GitHub does not allow spaces there

say() { printf '==> %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

read_version() {
    local version
    version="$(tr -d '[:space:]' < "$APP_ROOT/Resources/VERSION")"
    [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "Resources/VERSION must look like 1.2.3, found '$version'"
    printf '%s' "$version"
}

# No "codesign | grep -q" here: grep leaves early, codesign dies of a broken pipe and pipefail reports a failure.
is_ad_hoc() {
    local details
    details="$(codesign --display --verbose=2 "$1" 2>&1)" || true
    [[ "$details" == *$'\nSignature=adhoc'* ]]
}

# A notarised app carries its ticket in this file.
has_ticket() { [[ -f "$1/Contents/CodeResources" ]]; }

# The end of the file name says what a download is, so an unsigned build cannot pass for a signed one.
name_suffix() {
    if is_ad_hoc "$1"; then printf -- '-unsigned'
    elif ! has_ticket "$1"; then printf -- '-not-notarised'
    fi
}

write_checksums() {
    local folder="$1" base="$2"
    (cd "$folder" && shasum -a 256 "$base.dmg" "$base.zip" > "$base-sha256.txt")
}
