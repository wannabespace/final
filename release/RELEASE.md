# Releasing Final

GitHub compiles Final, on this repository's own minutes, and [MarrowKit Release](https://release.marrowkit.com) signs it,
has Apple notarize it and gives it to people: a DMG and a zip of Final.app for Apple silicon, and the signed feed by which
copies update themselves. The certificate is kept there and nowhere here. `marrow.json` says what the app is, and an
editor shows what each of its fields does; [why it says what it says](#why-marrowjson-says-what-it-says) is below.

## Once, before the first release

At MarrowKit Release, in the organisation Wannabe Space:

1. Apps, Add an app: name `Final`. It is there, and its id at MarrowKit Release is `wchq0tw3ykrv`.
2. That id is `release` in `marrow.json`, and nowhere else: a build that names another app's is refused before it is signed.
3. Send a build, GitHub Actions: the repository, `wannabespace/final`. The build file is here already: nothing to add.
4. Signing: a **Developer ID Application** certificate as a `.p12` with its password, and an App Store
   Connect **team** key (`.p8`, role Developer) for Apple's notary. Without both no build is taken.
   The team is TJGVC434UQ, and this is the one place that says it. **Settle it before the first public release**: a copy takes updates
   of the team that signed it and of no other, so after a change everybody who has Final downloads it once more by hand.

## A release

1. Raise `version` in `package.blood` (the one place it is written; a version goes out once; the build
   number of a release is MarrowKit Release's own count, one more each time, and only a build made here has the count of commits), then `swift ios/gen.swift && swift android/gen.swift`. Head its section in `CHANGELOG.md`
   with it and the day.
2. The gate, on GitHub: `gh workflow run gate.yml --ref <branch>`. Its `pack` compiles what a release does.
3. Push `main`.
4. Actions, MarrowKit Release, Run workflow, on `main`. It needs the secret `MARROW_TOKEN` of this repository: the app's page
   there makes one, for this app alone, and it ends after 90 days.
5. On the build's page: Release, to everybody or to a few. Copies of Final find it within six hours, or at
   Check for Updates…. First downloads: `https://dl.marrowkit.com/d/wchq0tw3ykrv/latest/mac-arm64/dmg`.
   Taking a release back is on the same page; copies that have it keep it until a newer one.
6. Install it from the DMG and go through the smoke test below.
7. Nothing for Homebrew: [wannabespace/homebrew-tap](https://github.com/wannabespace/homebrew-tap) reads the feed every hour
   and takes the new version into its cask by itself. `brew install --cask wannabespace/tap/final` installs it, `brew upgrade`
   updates it.

## The build

`.github/workflows/marrowkit.yml` is what the app's page there, or `marrow ci`, writes; nothing in it is changed by hand. It
installs the newest `marrow`, packs the app unsigned (`./marrow pack`) and sends it, let in by the secret
`MARROW_TOKEN`. `./marrow workflow` writes another one, for who signs with a certificate in the repository's secrets: not for Final. What is Final's
own is in `marrow.json`: the Linux servers and the hook that builds them. `.github/install-blood.sh` is the gate's.

On a Mac, `./marrow build --ad-hoc` makes the same in `dist/`, signed for that Mac alone; without the word it takes the
Developer ID of the keychain, where there is one. It is signed with the hardened runtime and one entitlement, the
microphone's, which the app and `final-dictation` in it have for dictation (`chat/dictation/build.sh`, which
fetches it built, by its SHA-256, from this repository's release `dictation-helper-<n>`; once `chat/dictation/helper.m` or tinyasr's
commit changes it is built there with `cargo` 1.85 or newer, and its header says how the new one is kept). The
Linux servers are built first when a source of theirs is newer (`headless/build.sh`, which fetches musl's and
gcc's files once, by their SHA-256); they lie in Resources, unsigned and sealed by the bundle's signature. Check
a notarized one:

    spctl --assess --type execute -vv Final.app        # accepted, source=Notarized Developer ID
    spctl --assess --type open --context context:primary-signature -vv Final-<version>-arm64.dmg

## Why marrow.json says what it says

A change to it is a change to the build: review it as code.

- `id` and `release` are signed into every copy people have: where it asks for updates, and what macOS knows it by. Neither
  ever changes.
- The microphone is asked for twice, by the app and by `final-dictation`, the program that listens
  (`chat/dictation/helper.m`): macOS holds the app to answer for it.
- `servers/` is what another machine runs, made by the hook `headless/build.sh`; `chat/dictation/build.sh` puts the listener there.
- The last hook lays the login item into the bundle (`window/login_item.blood`): marrow has no field for an agent of the
  bundle's own.

## Smoke test, from the DMG

With a fresh HOME so your own chats are not touched (`open -n -a Final.app --env HOME=/tmp/f
--args <folder>`, after linking `~/.claude`, `~/.claude.json` and `~/Library/Keychains` into it):

- the first launch plays; the Dock and the app switcher show the Flag F icon;
- a folder opens; one short turn on the cheapest model answers and its meter shows;
- the model list, the place list, and the machine list (its Add Machine…: providers, a provider's machines or its sign-in step) open; a folder with uncommitted work shows its lines added and removed beside the branch;
- quit during a turn, open again: the turn finished and the chat is there;
- the first message sent asks for permission to show banners; with Final behind another app a
  turn's end shows one (the chat's title and the reply's first line), and a click on it opens that chat;
- ⌘D asks for a language and downloads its model; pressed again, macOS asks for the microphone by Final's name, and
  what is said comes into the draft; Escape stops it and macOS's orange dot goes out;
- the menu bar ends with Help, whose search field finds the window's commands ("model" lists Choose Model…);
- About Final shows the version.

## Updates

A Final.app signed with Developer ID reads its feed at `https://dl.marrowkit.com/d/wchq0tw3ykrv/`
(`release` in `marrow.json`, of which marrow makes that address) and takes what is newer there. `marrow build` makes the
feed, and MarrowKit Release signs it with the identity that signs the app: no other key. Whoever holds that certificate can sign
an update; keep its `.p12` nowhere but there and in a safe. The feed is signed for each share of a slow release too.

An update changes places with the app only if both are the same maker's: a new certificate has to be the same
team's. Two proofs, on this Mac and with nothing of yours (a scratch HOME, hidden windows, no usage
events):

    blood build && node release/update_proof.mjs    # before a release: stand-ins, a feed on 127.0.0.1
    node release/update_proof.mjs live <version> <the SHA-256 of its zip>    # after the second: that release takes the newest

How each device gets a new Final is `settings/fleet.blood`. Two are not updated by anything, for want of a source:

- **`final update` on a Linux machine used alone.** The feed has the Mac's files only; the Linux servers travel
  sealed in the app's Resources and have no signature of their own. It needs, of MarrowKit Release: `final-linux-arm64` and
  `final-linux-x86_64` as files of a release, with a feed for each (`latest-linux-<arch>.json`) signed by a key Linux can
  check without Apple (MarrowKit's `key`, ed25519, whose `updater` takes only an AppImage today). Then the
  command, on a press, fetches, checks against the public half built into it, and replaces `~/.final/bin/final`,
  `version` and `build` as `install_script` does. Until then such a machine is updated by a Mac that connects to it.
- **A phone's word that a newer app is out.** Neither app is in a store, so nothing can say what is. Once the
  iPhone's is, Apple's lookup (`itunes.apple.com/lookup?bundleId=`) says the version on sale, and once Android's is,
  Play's in-app updates do; the phone itself asks. This Mac's version is no such source: the stores lag behind it.

## Not used yet

`marrow.json` can ask for link-time optimization (`lto`). Final's is without it: no release has been built and
tried with it.
