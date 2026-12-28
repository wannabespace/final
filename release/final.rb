# A draft Homebrew cask for Final: the version and the DMG's SHA-256 are the released build's (its
# SHA256SUMS.txt); homebrew/cask takes only notarized apps.
cask "final" do
  version "0.1.0"
  sha256 "db7c84a796b5a8b49f6f2534e96fa77cf4951cb1add202ef2cdc3bd13029b84d"

  url "https://dl.marrowkit.com/d/wannabespace/final/Final-#{version}-arm64.dmg"
  name "Final"
  desc "Native chat client for coding CLIs"
  homepage "https://github.com/<owner>/final"

  auto_updates true
  depends_on arch: :arm64
  depends_on macos: ">= :sequoia"

  app "Final.app"

  # ~/.final holds the user's chats and the models' memory: only --zap removes it.
  zap trash: [
    "~/.final",
    "~/.local/bin/final",
    "~/Library/Preferences/com.wannabespace.final.plist",
  ]
end
