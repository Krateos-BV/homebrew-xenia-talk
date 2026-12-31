# homebrew-xenia-talk

Homebrew tap for the Xenia desktop clients:

- [Xenia Talk](https://github.com/Krateos-BV/talk-desktop), based on Nextcloud Talk Desktop (cask `xenia-talk`)
- [Xenia Files](https://github.com/Krateos-BV/files-desktop), based on the Nextcloud desktop sync client (cask `xenia-files`, Apple silicon only)

## Install

```sh
brew tap Krateos-BV/xenia-talk
brew trust krateos-bv/xenia-talk
brew install --cask xenia-talk
```

Current Homebrew refuses to load casks from a third-party tap until you trust it
(`brew trust`), once per tap.

Or in one step (the tap still has to be trusted first):

```sh
brew trust krateos-bv/xenia-talk
brew install --cask krateos-bv/xenia-talk/xenia-talk
brew install --cask krateos-bv/xenia-talk/xenia-files
```

### If the app is already installed from the DMG

If Xenia Talk or Xenia Files is already in `/Applications` from a manual DMG
install, the first `brew install` stops with "It seems there is already an App
at ...". Let Homebrew take over the existing app instead.

When the installed version matches the cask version, adopt it:

```sh
brew install --cask --adopt krateos-bv/xenia-talk/xenia-files
```

Otherwise use `--force`. It replaces only the app bundle. Settings, login and
synced files in `~/Library` stay in place:

```sh
brew install --cask --force krateos-bv/xenia-talk/xenia-files
```

Use `xenia-talk` in place of `xenia-files` for Xenia Talk.

## Updating the cask for a new release

The `sha256` in each cask is tied to one release artifact and must be bumped
every release. A stale checksum is the most common way a cask breaks.

### Xenia Talk

Xenia Talk ships a signed and notarised universal build, so no quarantine step
is needed. Take the checksum from the release's `SHA256SUMS`, cross-check it
against the download and check the app inside is stapled:

```sh
VERSION=yy.m.d.n
curl -fL -o /tmp/xenia-talk.zip \
  "https://github.com/Krateos-BV/talk-desktop/releases/download/v${VERSION}/Xenia.Talk-macos-universal.zip"
shasum -a 256 /tmp/xenia-talk.zip
ditto -x -k /tmp/xenia-talk.zip /tmp/xenia-talk
xcrun stapler validate "/tmp/xenia-talk/Xenia Talk.app"
brew style Casks/xenia-talk.rb
brew audit --cask --online krateos-bv/xenia-talk/xenia-talk
```

### Xenia Files

Xenia Files ships a signed, notarised and stapled DMG, so no quarantine step is
needed. The macOS build is arm64 only. Release tags have three or four parts
(`v26.11.19`, `v26.11.11.2`); set `VERSION` to the tag without the leading `v`. Take the checksum from the
release's `SHA256SUMS` and cross-check it against the download:

```sh
VERSION=yy.m.d[.n]
curl -fL -o /tmp/xenia-files.dmg \
  "https://github.com/Krateos-BV/files-desktop/releases/download/v${VERSION}/Xenia-Files-v${VERSION}-macos-arm64-signed.dmg"
shasum -a 256 /tmp/xenia-files.dmg
xcrun stapler validate /tmp/xenia-files.dmg
brew style Casks/xenia-files.rb
brew audit --cask --online krateos-bv/xenia-talk/xenia-files
```

## Licence

Xenia Talk is distributed under the AGPLv3 and Xenia Files under the GPLv2 or later.
Neither is affiliated with, or endorsed by, Nextcloud GmbH.

## How the casks stay current

The `Bump casks` workflow (hourly, or run it by hand) checks the latest published
release of files-desktop and talk-desktop. When it is newer than the cask, it opens
a PR that changes only `version` and `sha256` (the digest GitHub stored for the
asset, cross-checked against the release's `SHA256SUMS`) and starts `Cask check` on
it. Unsigned or incomplete releases and anything older than the cask are skipped.

`Cask check` then merges the PR itself (XEN-690). It merges only a bot PR that
changes nothing but `version` and `sha256`, after that cask's Mac job passed, and
while that version is still the latest release. If the check fails or gets no Mac
runner, it runs once more and then opens an issue.

To hold back a release, mark it as pre-release before its bump PR merges. To undo
a merged bump, revert the merge; the bot does not reopen it.

The check installs the app but does not sign in.

If the branch is pushed but the PR cannot be opened, every run fails until it can.
If a bump PR is closed without merging, the workflow warns and does not reopen it;
delete its `bump/...` branch to get a new one.

GitHub disables scheduled workflows in a public repository after 60 days without
repository activity, which would stop `Bump casks` without a failed run. If a
release has no bump PR after a few hours, open the workflow under Actions and press
"Enable workflow" if it is shown, then "Run workflow". The same from a terminal:

```
gh workflow enable bump-casks.yml -R Krateos-BV/homebrew-xenia-talk
gh workflow run bump-casks.yml -R Krateos-BV/homebrew-xenia-talk
```
