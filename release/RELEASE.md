# Releasing Final

Final is built, signed and notarized on GitHub, started from [MarrowKit Cloud](https://cloud.marrowkit.com),
which then gives it to people: a DMG and a zip of Final.app for Apple silicon, and the signed feed by which
copies update themselves. `./marrow` ([MarrowKit](https://github.com/wannabespace/marrowkit)'s) makes the
files from `ship.blood`, which says what the app is. 0.1.0 (build 264) went out this way.

## A release

1. Raise `version` in `package.blood` (the one place it is written; a version goes out once; the build
   number is the count of commits). Head its section in `CHANGELOG.md` with it and the day.
2. The gate: `blood check && blood test && blood lint && blood build && sh pkg/check.sh && sh headless/build.sh`.
3. Push `main`.
4. On Final's page in the cloud: Build, with Sign and notarize on. It starts `.github/workflows/build.yml`,
   whose last job gives the files back.
5. On the build's page: Release, to everybody or to a few. Copies of Final find it within six hours, or at
   Check for Updates…. First downloads: `https://dl.marrowkit.com/d/wannabespace/final/latest/mac-arm64/dmg`.
   Taking a release back is on the same page; copies that have it keep it until a newer one.
6. Install it from the DMG and go through the smoke test below.

`release/final.rb` is a draft of a Homebrew cask, submitted nowhere yet.

## The build

`.github/workflows/build.yml` runs without the cloud too: `gh workflow run build.yml`, with `-f sign=true`
signed; its files are the run's artifact `mac-arm64`, its symbols `mac-arm64-symbols` (they symbolicate crash
reports: keep them with the release). It needs the repository secret `KIT_TOKEN` (a fine-grained token,
Contents: read on MarrowKit alone), and a signed run the five secrets its first lines name, in the environment
`release`. A tag `v*` makes a signed draft release on GitHub, which updates nobody.

On a Mac, `./marrow release` makes the same in `dist/`, signed ad hoc for that Mac (MarrowKit is private:
`gh auth setup-git` lets Blood fetch it). It is signed with the hardened runtime and no entitlements. The
Linux servers are built first when a source of theirs is newer (`headless/build.sh`, which fetches musl's and
gcc's files once, by their SHA-256); they lie in Resources, unsigned and sealed by the bundle's signature. Check
a notarized one:

    spctl --assess --type execute -vv Final.app        # accepted, source=Notarized Developer ID
    spctl --assess --type open --context context:primary-signature -vv Final-<version>-arm64.dmg

## Smoke test, from the DMG

With a fresh HOME so your own chats are not touched (`open -n -a Final.app --env HOME=/tmp/f
--args <folder>`, after linking `~/.claude`, `~/.claude.json` and `~/Library/Keychains` into it):

- the first launch plays; the Dock and the app switcher show the Flag F icon;
- a folder opens; one short turn on the cheapest model answers and its meter shows;
- the model list, the place list, and the machine list (its Add Machine…: providers, a provider's machines or its sign-in step) open; a folder with uncommitted work shows its lines added and removed beside the branch;
- quit during a turn, open again: the turn finished and the chat is there;
- the first message sent asks for permission to show banners; with Final behind another app a
  turn's end shows one (the chat's title and the reply's first line), and a click on it opens that chat;
- the menu bar ends with Help, whose search field finds the window's commands ("model" lists Choose Model…);
- About Final shows the version.

## Updates

A Final.app signed with Developer ID reads its feed at `https://dl.marrowkit.com/d/wannabespace/final/`
(`base_url` in `ship.blood`) and takes what is newer there (AGENTS.md, Updates). `marrow release` makes the
feed beside the files and signs it with the identity that signs the app: no other key, so the five secrets
suffice. Whoever holds that certificate can sign an update; keep its `.p12` nowhere but the secret and a safe.
The feed is signed for each share of a slow release too (`--rollout steps`), so the cloud changes the share
with no key of ours. The job `give` runs only the cloud's own script (`release/give-files.sh`), which signs in
with the run's OpenID token and holds no secret.

An update changes places with the app only if both are the same maker's: a new certificate has to be the same
team's (TJGVC434UQ). Two proofs, on this Mac and with nothing of yours (a scratch HOME, hidden windows, no usage
events):

    blood build && node release/update_proof.mjs    # before a release: stand-ins, a feed on 127.0.0.1
    node release/update_proof.mjs live              # after one: the released 0.1.0 takes it from dl.marrowkit.com

## What marrow lacks

Found making Final with MarrowKit at f1f6154; each is a change to propose there, and what Final does
until then.

- **A resource a hook makes.** marrow looks for `resources` before it runs the before-build hook, so in a
  fresh clone `servers/` would be refused. Here `release/bundle.sh` puts the servers in after the bundle is
  laid out. Proposed: look for the files after that hook.
- **An icon drawn by size.** `icon` is one PNG, scaled; Final's 16, 32 and 64 are drawn by hand.
  `release/bundle.sh` puts `Final.icns` over marrow's. Proposed: `icon` takes an `.icns` too.
- **Link-time optimization.** marrow's build has no way to say `--lto full`, so Final's is without it.
  Proposed: a field for `blood build`'s `--lto`.
- **`marrow ci` in an app that exists.** The workflow reads Blood's version from `package.blood` alone, though a
  workspace pins it in `workspace.blood`, and runs `.github/install-blood.sh`, which only `marrow new` writes.
  Changed by hand here. Proposed: read either, and have `ci` write the installer.
- **A slow release and the cloud in `marrow ci`.** Its workflow releases without `--rollout steps`, so the cloud could
  not change a release's share, and has no job that gives the files to the cloud. Both by hand here. Proposed: `ci`
  writes both.
- **Symbols on GitHub.** The run throws the dSYM away. Kept by hand here. Proposed: an artifact of its own.
- **A machine new to the packages.** The workflow runs `./marrow` before anything fetched them, and blood runs nothing
  without. `blood pkg fetch` comes first by hand here. Proposed: `ci` writes that step.
- **The run's keychain.** `codesign` found no identity in the keychain made for the run until it was in the search list;
  put there by hand here. Proposed: `ci` writes it.
- **The runner's SDK.** `macos-15` links the SDK before the current look of windows; `macos-26` by hand here.
- **A hook's compiler.** Hooks inherit `BLOOD_TOOLCHAIN_ACTIVE`, so a `blood` they start does not switch to the pinned
  one; `headless/build.sh` unsets it. Proposed: unset it for hooks, as marrow does for its own builds.
- **`doctor` and the keychain.** With no flag it lists the login keychain's signing identities. Proposed: only when
  `--profile` or `--identity` asks.
