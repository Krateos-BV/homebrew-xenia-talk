cask "xenia-files" do
  version "26.12.31"
  sha256 "b29e1566713bdead6655e05106f6dad8ced7fbf5f05bd60247af57e53d9cfcb6"

  url "https://github.com/Krateos-BV/files-desktop/releases/download/v#{version}/Xenia-Files-v#{version}-macos-arm64-signed.dmg"
  name "Xenia Files"
  desc "Independently maintained Files sync client, not affiliated with Nextcloud GmbH"
  homepage "https://xeniacloud.eu/"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on arch: :arm64
  depends_on macos: :ventura

  app "Xenia Files.app"

  uninstall quit: "eu.xeniacloud.desktopclient"

  # The app and its extensions are sandboxed, so their settings live in containers
  # named after the bundle identifiers: the main app's is the bare reverse domain,
  # and the Finder broker's starts with the team ID. Synced files are not listed.
  zap trash: [
    "~/Library/Application Scripts/eu.xeniacloud.desktopclient*",
    "~/Library/Application Scripts/HKHX362RBY.eu.xeniacloud.desktopclient*",
    "~/Library/Application Support/Xenia Files",
    "~/Library/Caches/Xenia Files",
    "~/Library/Containers/eu.xeniacloud.desktopclient*",
    "~/Library/Containers/HKHX362RBY.eu.xeniacloud.desktopclient*",
    "~/Library/Group Containers/HKHX362RBY.eu.xeniacloud.desktopclient",
    "~/Library/Preferences/eu.xeniacloud.desktopclient.plist",
    "~/Library/Preferences/Xenia Files",
  ]

  caveats <<~EOS
    Xenia Files is a fork of the Nextcloud desktop client, distributed under the
    GPLv2 or later. Corresponding source: https://github.com/Krateos-BV/files-desktop

    Xenia Files is not affiliated with, or endorsed by, Nextcloud GmbH.
  EOS
end
