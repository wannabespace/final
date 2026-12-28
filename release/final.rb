# A draft Homebrew cask for Final. Fill in the repository and the DMG's SHA-256 from
# dist/SHA256SUMS.txt for each release; homebrew/cask takes only notarized apps.
cask "final" do
  version "0.1.0"
  sha256 "<sha256 of Final-#{version}-arm64.dmg>"

  url "https://github.com/<owner>/final/releases/download/v#{version}/Final-#{version}-arm64.dmg"
  name "Final"
  desc "Native chat client for coding CLIs"
  homepage "https://github.com/<owner>/final"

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
