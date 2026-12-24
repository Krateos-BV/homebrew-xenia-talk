cask "xenia-files" do
  version "26.12.23"
  sha256 "1d2530e1668ed717b672e556b67dd4f22832befcab30971ba1397f8b221a0189"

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

  # Paths derived from APPLICATION_NAME, APPLICATION_REV_DOMAIN and DEVELOPMENT_TEAM
  # in files-desktop NEXTCLOUD.cmake. Not yet checked against a signed-in install
  # (CI only zaps a clean runner); confirm with `brew uninstall --zap` on one.
  zap trash: [
    "~/Library/Application Scripts/eu.xeniacloud.desktopclient.*",
    "~/Library/Application Scripts/HKHX362RBY.eu.xeniacloud.desktopclient",
    "~/Library/Application Support/Xenia Files",
    "~/Library/Caches/Xenia Files",
    "~/Library/Containers/eu.xeniacloud.desktopclient.*",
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
