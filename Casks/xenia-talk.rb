cask "xenia-talk" do
  version "26.12.30.0"
  sha256 "0b37aa66b4fdc7c31c38795a812f9123c711a8dc5a773c47e295f073e320fda6"

  url "https://github.com/Krateos-BV/talk-desktop/releases/download/v#{version}/Xenia.Talk-macos-universal.zip"
  name "Xenia Talk"
  desc "Independently maintained Talk client, not affiliated with Nextcloud GmbH"
  homepage "https://xeniacloud.eu/"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: :ventura

  app "Xenia Talk.app"

  zap trash: [
    "~/Library/Application Support/Xenia Talk",
    "~/Library/Preferences/eu.xeniacloud.talk.mac.plist",
  ]

  caveats <<~EOS
    Xenia Talk is a fork of Nextcloud Talk Desktop, distributed under the
    AGPLv3. Corresponding source: https://github.com/Krateos-BV/talk-desktop

    Xenia Talk is not affiliated with, or endorsed by, Nextcloud GmbH.
  EOS
end
