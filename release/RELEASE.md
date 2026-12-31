# Releasing Final

GitHub compiles Final, on this repository's own minutes, and [MarrowKit Cloud](https://cloud.marrowkit.com) signs it,
has Apple notarize it and gives it to people: a DMG and a zip of Final.app for Apple silicon, and the signed feed by which
copies update themselves. The certificate is in the cloud and nowhere here. `ship.blood` says what the app is.

## A release

1. Raise `version` in `package.blood` (the one place it is written; a version goes out once; the build
   number is the count of commits). Head its section in `CHANGELOG.md` with it and the day.
2. The gate: `blood check && blood test && blood lint && blood build && sh kit.sh check && sh headless/build.sh`.
3. Push `main`.
4. Run `.github/workflows/marrowkit.yml` (Actions, marrowkit, Run workflow), which Final's page in the cloud links to. The
   first run of a repository is asked about on that page: is it yours?
5. On the build's page: Release, to everybody or to a few. Copies of Final find it within six hours, or at
   Check for Updates…. First downloads: `https://dl.marrowkit.com/d/wannabespace/final/latest/mac-arm64/dmg`.
   Taking a release back is on the same page; copies that have it keep it until a newer one.
6. Install it from the DMG and go through the smoke test below.
7. In [wannabespace/homebrew-tap](https://github.com/wannabespace/homebrew-tap) put the version and the DMG's SHA-256, both
   in the feed, in `Casks/final.rb`: `brew install --cask wannabespace/tap/final` installs it.

## The build

`.github/workflows/marrowkit.yml` is the cloud's: Final's page there writes it (Set up, Add to GitHub), and nothing in it
is changed by hand. It packs the app unsigned (`./marrow pack`) and sends it by GitHub's own word for the run, with no
secret. What is Final's own is in `ship.blood`: the Linux servers and the hook that builds them. `.github/install-blood.sh`
is the gate's.

On a Mac, `./marrow build` makes the same in `dist/`, signed ad hoc for that Mac. It is signed with the hardened runtime and one entitlement, the
microphone's, which the app and `final-dictation` in it have for dictation (`chat/dictation/build.sh`, which
fetches it built, by its SHA-256, from this repository's release `dictation-helper-<n>`; once `chat/dictation/helper.m` or tinyasr's
commit changes it is built there with `cargo` 1.85 or newer, and its header says how the new one is kept). The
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
- ⌘D asks for a language and downloads its model; pressed again, macOS asks for the microphone by Final's name, and
  what is said comes into the draft; Escape stops it and macOS's orange dot goes out;
- the menu bar ends with Help, whose search field finds the window's commands ("model" lists Choose Model…);
- About Final shows the version.

## Updates

A Final.app signed with Developer ID reads its feed at `https://dl.marrowkit.com/d/wannabespace/final/`
(`base_url` in `ship.blood`) and takes what is newer there. `marrow build` makes the
feed, and the cloud signs it with the identity that signs the app: no other key. Whoever holds that certificate can sign
an update; keep its `.p12` nowhere but the cloud and a safe. The feed is signed for each share of a slow release too.

An update changes places with the app only if both are the same maker's: a new certificate has to be the same
team's (TJGVC434UQ). Two proofs, on this Mac and with nothing of yours (a scratch HOME, hidden windows, no usage
events):

    blood build && node release/update_proof.mjs    # before a release: stand-ins, a feed on 127.0.0.1
    node release/update_proof.mjs live              # after one: the released 0.1.0 takes it from dl.marrowkit.com

How each device gets a new Final is `settings/fleet.blood`. Two are not updated by anything, for want of a source:

- **`final update` on a Linux machine used alone.** The feed has the Mac's files only; the Linux servers travel
  sealed in the app's Resources and have no signature of their own. It needs, of the cloud: `final-linux-arm64` and
  `final-linux-x86_64` as files of a release, with a feed for each (`latest-linux-<arch>.json`) signed by a key Linux can
  check without Apple (MarrowKit's `linux.key`, ed25519, whose `update` takes only an AppImage today). Then the
  command, on a press, fetches, checks against the public half built into it, and replaces `~/.final/bin/final`,
  `version` and `build` as `install_script` does. Until then such a machine is updated by a Mac that connects to it.
- **A phone's word that a newer app is out.** Neither app is in a store, so nothing can say what is. Once the
  iPhone's is, Apple's lookup (`itunes.apple.com/lookup?bundleId=`) says the version on sale, and once Android's is,
  Play's in-app updates do; the phone itself asks. This Mac's version is no such source: the stores lag behind it.

## Not used yet

`ship.blood` can ask for link-time optimization (`lto`). Final's is without it: no release has been built and
tried with it.
