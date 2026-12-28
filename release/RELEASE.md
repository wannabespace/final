# Releasing Final

One release is one DMG and one zip of Final.app for Apple silicon, their checksums, a tag and a
GitHub release. `./marrow` ([MarrowKit](https://github.com/wannabespace/marrowkit)'s) makes them in
`dist/` from `ship.blood`, which says what the app is.

`release/build.sh`, which made them before, stays until its bundle and marrow's have been compared
file by file; then it goes.

## Before

1. Merge what goes in to `main`; `git status` is clean.
2. Bump `version` in `package.blood` (the one place it is written: the app's
   CFBundleShortVersionString and the files' names come from it; the build number is the count of
   commits). Add its section to `CHANGELOG.md`.
3. The gate: `blood test && blood check && blood lint && blood build`.

MarrowKit is private: Blood fetches it with `git`, whose credential helper has to know an account
that reads it (`gh auth setup-git`).

## Build, sign, notarize

    ./marrow release                                 # signed ad hoc: for this Mac
    ./marrow release --identity "Developer ID Application: Valerii Strilets (TJGVC434UQ)" --profile final-notary

The second needs the certificate in the login keychain and a notarytool profile, stored once
(`xcrun notarytool store-credentials final-notary --apple-id … --team-id …`). Both sign with the
hardened runtime and no entitlements. The Linux servers are built first when a source of theirs is
newer (`headless/build.sh`, which fetches musl's and gcc's files once, by their SHA-256); they lie in
Resources, unsigned and sealed by the bundle's signature. Check a notarized one:

    spctl --assess --type execute -vv dist/Final.app        # accepted, source=Notarized Developer ID
    spctl --assess --type open --context context:primary-signature -vv dist/Final-<version>-arm64.dmg

Keep `dist/Final.app.dSYM` with the release (not uploaded): it symbolicates crash reports.

### On GitHub

`.github/workflows/build.yml` runs the same command: by hand (`gh workflow run build.yml`, with
`-f sign=true` signed and `-f publish=true` a draft release) or by a tag `v*` (signed, a draft). It
needs the repository secret `KIT_TOKEN` (a fine-grained token, Contents: read on MarrowKit alone), and
a signed run the five secrets its first lines name, in the environment `release`. The symbols are the
run's artifact `mac-arm64-symbols`.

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

1. `git tag v<version> && git push origin v<version>`: the workflow signs it and makes a draft release.
2. On the draft's page: the CHANGELOG section as notes, then publish it.
3. The cask: put the version and the DMG's SHA-256 in `release/final.rb` and submit it to a tap
   (your own, or homebrew/cask once the app is notarized and the repository is public).

## Updates

A Final.app signed with Developer ID reads its feed at `https://dl.marrowkit.com/d/wannabespace/final/`
(`base_url` in `ship.blood`) and takes what is newer there (AGENTS.md, Updates). `marrow release` makes the
feed beside the files and signs it with the identity that signs the app: no other key, so the five secrets
suffice. Whoever holds that certificate can sign an update; keep its `.p12` nowhere but the secret and a safe.

A build started from MarrowKit Cloud passes `upload`, and the workflow's last job, `give`, hands it the
run's files (`release/give-files.sh`, the cloud's own script; it signs in with the run's OpenID token and
holds no secret). The signed step makes the feed for each share of a slow release too (`--rollout steps`),
so the cloud changes the share with no key of ours.

An update changes places with the app only if both are the same maker's: a new certificate has to be the same
team's (TJGVC434UQ). Before a release, on this Mac and with nothing of yours (a scratch HOME, a feed on
127.0.0.1, a certificate made for it):

    blood build && node release/update_proof.mjs

What it cannot hold, since its stand-in is not notarized, is the first real update between two signed releases:
install one, release the next, press Restart.

## What marrow lacks

Found making Final with MarrowKit at f1f6154; each is a change to propose there, and what Final does
until then.

- **A resource a hook makes.** marrow looks for `resources` before it runs the before-build hook, so in a
  fresh clone `servers/` would be refused. Here `release/bundle.sh` puts the servers in after the bundle is
  laid out. Proposed: look for the files after that hook.
- **An icon drawn by size.** `icon` is one PNG, scaled; Final's 16, 32 and 64 are drawn by hand.
  `release/bundle.sh` puts `Final.icns` over marrow's. Proposed: `icon` takes an `.icns` too.
- **Link-time optimization.** `release/build.sh` built with `--lto full`; marrow's build has no way to say it.
  Proposed: a field for `blood build`'s `--lto`.
- **`marrow ci` in an app that exists.** The workflow reads Blood's version from `package.blood` alone, though a
  workspace pins it in `workspace.blood`, and runs `.github/install-blood.sh`, which only `marrow new` writes.
  Changed by hand here. Proposed: read either, and have `ci` write the installer.
- **A slow release and the cloud in `marrow ci`.** Its workflow releases without `--rollout steps`, so the cloud could
  not change a release's share, and has no job that gives the files to the cloud. Both by hand here. Proposed: `ci`
  writes both.
- **Symbols on GitHub.** The run throws the dSYM away. Kept by hand here. Proposed: an artifact of its own.
- **The runner's SDK.** `macos-15` links the SDK before the current look of windows; `macos-26` by hand here.
- **A hook's compiler.** Hooks inherit `BLOOD_TOOLCHAIN_ACTIVE`, so a `blood` they start does not switch to the pinned
  one; `headless/build.sh` unsets it. Proposed: unset it for hooks, as marrow does for its own builds.
- **`doctor` and the keychain.** With no flag it lists the login keychain's signing identities. Proposed: only when
  `--profile` or `--identity` asks.
