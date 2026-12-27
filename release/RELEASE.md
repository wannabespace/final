# Releasing Final

One release is one DMG and one zip of Final.app for Apple silicon, their checksums, a tag and a
GitHub release. `release/build.sh` makes them in `dist/` from a clean checkout.

## Before

1. Merge what goes in to `main`; `git status` is clean.
2. Bump `version` in `package.blood` (the one place it is written: the app's
   CFBundleShortVersionString and the files' names come from it; the build number is the count of
   commits). Add its section to `CHANGELOG.md`.
3. The gate: `blood test && blood check && blood lint && blood build`.
4. If the server's files changed, the OrbStack machines `final-build-arm64` and `final-build-amd64`
   (`headless/build.sh` says how to make them) are up; the script builds the Linux servers when any
   of their sources is newer than `servers/`.

## Build, sign, notarize

Unsigned for a smoke test (signed ad hoc, so it runs on this Mac):

    release/build.sh

Signed and notarized, once a Developer ID Application certificate is in the login keychain and a
notarytool profile is stored (`xcrun notarytool store-credentials final-notary --apple-id … --team-id …`):

    release/build.sh "Developer ID Application: <Name> (<TEAM ID>)" final-notary

It signs with the hardened runtime, with no entitlements (Final needs no exception to it),
notarizes the app and staples it, makes the zip and the DMG, signs, notarizes and staples the DMG,
and prints the files with their sizes and SHA-256 sums (also in `dist/SHA256SUMS.txt`). Check:

    spctl --assess --type execute -vv dist/Final.app        # accepted, source=Notarized Developer ID
    spctl --assess --type open --context context:primary-signature -vv dist/Final-<version>.dmg

Keep `dist/Final.app.dSYM` with the release (not uploaded): it symbolicates crash reports.

## Smoke test, from the DMG

With a fresh HOME so your own chats are not touched (`open -n -a dist/Final.app --env HOME=/tmp/f
--args <folder>`, after linking `~/.claude`, `~/.claude.json` and `~/Library/Keychains` into it):

- the first launch plays; the Dock and the app switcher show the Flag F icon;
- a folder opens; one short turn on the cheapest model answers and its meter shows;
- the model list, the place list, and the machine list (its Add Machine…: providers, a provider's machines or its sign-in step) open; a folder with uncommitted work shows its lines added and removed beside the branch;
- quit during a turn, open again: the turn finished and the chat is there;
- the first message sent asks for permission to show banners; with Final behind another app a
  turn's end shows one (the chat's title and the reply's first line), and a click on it opens that chat;
- the menu bar ends with Help, whose search field finds the window's commands ("model" lists Choose Model…);
- About Final shows the version.

## Publish

1. `git tag v<version> && git push origin v<version>`.
2. A GitHub release for the tag: the DMG, the zip and `SHA256SUMS.txt`, the CHANGELOG section as notes.
3. The cask: put the version and the DMG's SHA-256 in `release/final.rb` and submit it to a tap
   (your own, or homebrew/cask once the app is notarized and the repository is public).
