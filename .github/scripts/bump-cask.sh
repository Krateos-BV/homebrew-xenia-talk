#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# XEN-480: bump one cask to the latest published release of its source repo.
#
#   bump-cask.sh <cask-name> <source-owner/repo> <asset-name-template>
#
# <asset-name-template> may contain {version}, which becomes the release version
# (tag without the leading v). Reads the latest published, non-prerelease release
# (drafts and prereleases are never "latest"), takes the asset's sha256 from the
# digest GitHub stored on upload, cross-checks it against the release's SHA256SUMS,
# and rewrites `version` and `sha256` in Casks/<cask-name>.rb. Writes to
# $GITHUB_OUTPUT: bumped=true|false, version=<new>, reason=<why not>.
#
# Never downgrades. Any inconsistency exits non-zero without touching the cask.
#
# Test hooks (no network): RELEASE_JSON=<file with the releases/latest JSON>,
# SUMS_FILE=<file with the release SHA256SUMS>.

set -euo pipefail

cask="${1:?cask name}"; repo="${2:?source repo}"; template="${3:?asset template}"
file="Casks/${cask}.rb"
out="${GITHUB_OUTPUT:-/dev/null}"

die() { echo "::error::$*" >&2; exit 1; }
skip() { echo "bumped=false" >> "$out"; echo "reason=$1" >> "$out"; echo "$cask: no bump ($1)"; exit 0; }

[ -f "$file" ] || die "No such cask file: $file"
current=$(sed -nE '0,/^[[:space:]]*version "([^"]+)"/s//\1/p' "$file")
[ -n "$current" ] || die "Cannot read the current version from $file"

if [ -n "${RELEASE_JSON:-}" ]; then
	release=$(cat "$RELEASE_JSON")
else
	release=$(gh api "repos/${repo}/releases/latest")
fi
tag=$(jq -r '.tag_name' <<<"$release")
[ "$(jq -r '.draft' <<<"$release")" = "false" ] && [ "$(jq -r '.prerelease' <<<"$release")" = "false" ] \
	|| skip "latest release $tag is a draft or prerelease"
printf '%s' "$tag" | grep -Eq '^v2[6-9]\.[0-9]+\.[0-9]+(\.[0-9]+)?$' || die "Unexpected tag format: '$tag'"
new="${tag#v}"

[ "$new" != "$current" ] || skip "already at $current"
newest=$(printf '%s\n%s\n' "$current" "$new" | sort -V | tail -1)
[ "$newest" = "$new" ] || skip "release $new is older than the cask's $current"

asset="${template//\{version\}/$new}"
digest=$(jq -r --arg a "$asset" '.assets[] | select(.name == $a) | .digest // ""' <<<"$release")
[ -n "$digest" ] || skip "release $tag has no asset $asset (unsigned or incomplete build)"
sha="${digest#sha256:}"
printf '%s' "$sha" | grep -Eq '^[0-9a-f]{64}$' || die "Malformed digest for $asset: '$digest'"

# Cross-check against the release's own SHA256SUMS.
if [ -n "${SUMS_FILE:-}" ]; then
	sums=$(cat "$SUMS_FILE")
else
	sums_id=$(jq -r '.assets[] | select(.name == "SHA256SUMS") | .id' <<<"$release")
	[ -n "$sums_id" ] || die "Release $tag has no SHA256SUMS asset"
	sums=$(gh api -H 'Accept: application/octet-stream' "repos/${repo}/releases/assets/${sums_id}")
fi
want=$(awk -v n="$asset" '$2 == n || $2 == "*" n { print $1 }' <<<"$sums")
[ "$(wc -w <<<"$want")" -eq 1 ] || die "SHA256SUMS must list $asset exactly once"
[ "$want" = "$sha" ] || die "$asset: GitHub digest $sha differs from SHA256SUMS $want"

# Rewrite exactly the first version and sha256 lines.
sed -E -i.bak \
	-e "0,/^([[:space:]]*)version \"[^\"]+\"/s//\1version \"${new}\"/" \
	-e "0,/^([[:space:]]*)sha256 \"[0-9a-f]+\"/s//\1sha256 \"${sha}\"/" "$file"
rm -f "${file}.bak"
changed=$(git diff --numstat -- "$file" 2>/dev/null | awk '{print $1+$2}' || true)
if [ -n "$changed" ] && [ "$changed" -ne 4 ]; then die "Expected a 2-line change in $file, diff has $((changed/2)) lines"; fi
grep -q "version \"${new}\"" "$file" && grep -q "sha256 \"${sha}\"" "$file" || die "Cask rewrite did not apply"

{ echo "bumped=true"; echo "version=$new"; echo "sha=$sha"; } >> "$out"
echo "$cask: $current -> $new ($sha)"
