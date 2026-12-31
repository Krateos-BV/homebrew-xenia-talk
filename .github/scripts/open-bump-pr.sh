#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# XEN-480, XEN-533: make sure the bump made by bump-cask.sh ends up in a pull request.
#
# Environment: BRANCH, VERSION, SHA, CASK, SOURCE (owner/repo of the release),
# GITHUB_REPOSITORY, GH_TOKEN. Run from the checkout of main that holds the bumped cask.
#
#   open PR for BRANCH                  -> nothing to do
#   BRANCH exists, PR was closed        -> a person's decision: warn, do nothing
#   BRANCH exists, no PR at all         -> open it (an earlier run could not), or fail
#   no BRANCH                           -> commit, push, open the PR
#
# A pushed branch without a PR must never end green: the bump would be lost silently.

set -euo pipefail

: "${BRANCH:?}" "${VERSION:?}" "${SHA:?}" "${CASK:?}" "${SOURCE:?}" "${GITHUB_REPOSITORY:?}"
file="Casks/${CASK}.rb"
owner="${GITHUB_REPOSITORY%%/*}"

die() { echo "::error::$*"; exit 1; }

rc=0
git ls-remote --exit-code --heads origin "refs/heads/${BRANCH}" >/dev/null || rc=$?
case "${rc}" in
	0) branch_exists=true ;;
	2) branch_exists=false ;;
	*) die "git ls-remote failed (exit ${rc}); cannot tell whether ${BRANCH} exists" ;;
esac

prs="$(gh api "repos/${GITHUB_REPOSITORY}/pulls?head=${owner}:${BRANCH}&base=main&state=all&per_page=100")"
open_url="$(jq -r '[.[] | select(.state == "open")][0].html_url // ""' <<<"${prs}")"
closed_url="$(jq -r '[.[] | select(.state == "closed")][0].html_url // ""' <<<"${prs}")"

if [ -n "${open_url}" ]; then
	echo "Bump PR already open: ${open_url}"
	exit 0
fi

if [ "${branch_exists}" = true ]; then
	if [ -n "${closed_url}" ]; then
		echo "::warning::${CASK} ${VERSION} is not on main, but its PR was closed: ${closed_url}. Not reopening it. To get a new PR, delete the branch ${BRANCH}."
		exit 0
	fi
	echo "Branch ${BRANCH} exists without a PR; opening it."
	git fetch --quiet --depth=1 origin "refs/heads/${BRANCH}"
	pushed="$(git show "FETCH_HEAD:${file}")"
	if ! grep -qF "version \"${VERSION}\"" <<<"${pushed}" || ! grep -qF "sha256 \"${SHA}\"" <<<"${pushed}"; then
		die "${file} on ${BRANCH} does not match release ${VERSION} (sha256 ${SHA}). Delete the branch so the next run rebuilds it."
	fi
else
	git config user.name "github-actions[bot]"
	git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
	git checkout -b "${BRANCH}"
	git add "${file}"
	git commit -m "${CASK}: bump to ${VERSION} (XEN-480)"
	git push origin "${BRANCH}"
fi

body="Automatic bump of \`${CASK}\` to ${VERSION}, opened by the Bump casks workflow (XEN-480).

- Release: https://github.com/${SOURCE}/releases/tag/v${VERSION}
- sha256 \`${SHA}\` is the digest GitHub stored for the asset and equals the release's SHA256SUMS line.
- cask-check is started on this branch by the workflow; it reports on this PR's head commit. cask-check merges this PR when it passes, and opens an issue if it does not (XEN-690)."

if ! gh api "repos/${GITHUB_REPOSITORY}/pulls" -f title="${CASK}: bump to ${VERSION}" \
	-f head="${BRANCH}" -f base=main -f body="${body}" --jq .html_url; then
	die "Could not open the PR. If the message says Actions may not create pull requests, turn on 'Allow GitHub Actions to create and approve pull requests' in this repository's Actions settings; the next run then opens it. The branch is pushed: https://github.com/${GITHUB_REPOSITORY}/compare/main...${BRANCH}"
fi
gh api -X POST "repos/${GITHUB_REPOSITORY}/actions/workflows/cask-check.yml/dispatches" -f ref="${BRANCH}"
