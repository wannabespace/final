# Final for iOS

Final on an iPhone: a window onto the Final server on your machines (a Mac, a Linux box, a tailnet device, an OrbStack or Boat machine reached through its Mac), to watch and steer agents that run there.

## Build and run

Needs Xcode 26 or later and xcodegen.

```sh
swift ios/gen.swift                 # tokens from theme.blood, pixel.blood and view/motion.blood, the version from package.blood
cd ios && xcodegen generate         # Final.xcodeproj from project.yml (not checked in)
open Final.xcodeproj                # or build from the command line:
xcodebuild -project Final.xcodeproj -scheme Final -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build
(cd FinalKit && swift test)         # the protocol, the model, the readers, the sprite
```

Launch arguments open screens with seeded state, as the Mac's inject file does: `-demo YES` (a machine with sample chats and no server), `-open ssh://user@host:port/path`, `-chat <id>`, `-pick <model>`, `-send <text>` (sent once the link is up), `-sheet models|place|changes|meter`, `-hello NO` (skips the first launch), `-list all` (All Chats: every chat of every machine kept), `-quiet YES` (no notification prompt). Debug builds also take `-trust YES` (a new host key without the tap), `-FinalKeyFile <path>` (an unencrypted OpenSSH ed25519 key file in place of the Keychain's, for a simulator that must sign in as the Mac does) and `-bridge <port>`: every command goes to `ios/bridge.py` on 127.0.0.1 in place of ssh (`python3 -I ios/bridge.py <port> <scratch home> <PATH first>`, which runs each with `sh -c` under that home), so a simulator works against a scratch server on this Mac with no sshd (`-open ssh://me@bridge/<folder>`). A debug build also reads `Documents/inject` in its container, a line at a time as the Mac's inject file: `top` and `end` (the transcript), `sheet agents|folders|schedules|meter|changes|models|place`, `where <folder>` (a new chat or bot moved there, as a pick in its Place sheet), `botfolder first|add|remove <path>` and `unschedule <n>` (as the Mac's inject lines), `openpicture <alt>` (a tap on the picture of that alt text), `back`, `chat <id>`, `search <text>`, and the composer's: `draft <text>` (a backslash-n a new line), `slashtake <name>` (a row of the / list, as a tap), `recall up|down` (a keyboard's Up and Down through what was sent), `quote <text>`, `again <text>` (an earlier message back in the draft, as its bubble's Edit as New Message) and `selecttext <text>` (the Select Text sheet a reply's menu opens). `final://demo` and `final://open?address=<address>&chat=<id>` do the same as links.

To try it against a real server on the simulator, the machine must take this device's key: tap the key button on the Machines screen and add the line to `~/.ssh/authorized_keys` there, then add the machine as `user@host`.

## Architecture

The phone cannot run the agents, so it is one more window. The Mac window reaches a server elsewhere by running `final --attach` over `ssh` and speaking the server's line protocol on that pipe; the phone does the same over its own SSH client (Apple's [swift-nio-ssh](https://github.com/apple/swift-nio-ssh), the only dependency). So:

- it works with every machine the Mac works with, and the server needs no listener, no pairing and no new protocol;
- ssh stays the boundary: the phone makes an ed25519 key on first use and keeps it in the Keychain (this device only, after first unlock), shows its public line to add to `authorized_keys`, trusts a host key once (its fingerprint shown), and never asks for or keeps a password;
- what the Mac runs as scripts over ssh (the Changes diff, the @ file list, the folder browser, worktrees, the jobs a chat left running and stopping them, a sent image) the phone runs as commands on a second channel of the same connection.

Rejected: a TCP or WebSocket listener on the server (a new network surface to secure, TLS, pairing codes, and still no reach through NAT) and a relay (a service to run and trust with every chat). Real push would need one of those: a small service holding an APNs key that the server tells when a turn ends. Without it the phone notifies while it is connected or in the background time iOS gives it.

`FinalKit` (a Swift package) holds what is not a view: `Protocol` (records, fields, JSON strings), `Events` (Claude Code's stream-json, which every agent's stream becomes on the server), `Chat` (records into a chat, as `server/chat.blood`), `Context` (the meter's breakdown), `Machines` (addresses, providers, the scripts and their readers), `Diff`, `Markdown`, `Sprite` (a bot's avatar, the same cells as `lib/sprite.blood`), `SSH`, `Store` (the Keychain key, known hosts, drafts) and `Session` (a machine and a project's link: join, replay, settle, send, stop, and the messages a dropped link must send again). `App` holds the views: `Pixel` (the dither and pixel primitives), `Kit` (the components on them), `Theme` and the generated `Tokens`, and one file a screen.

The composer's / list is the Mac's (`view/slash.blood`, ported in `FinalKit/Slash.swift`) with only the commands the phone can do, each an action it has elsewhere, and the person's own from `~/.final/commands` on the chat's machine, read over the second channel as the list first opens. Until a server lists its agents' models the model list is the Mac's starting one (Claude Code's default and its three series), so a new chat always has a model.

The phone says `lazy` and `pages` as the Mac does: the server sends each chat's row (`list`), the log of the chat on screen when it opens (`open` .. `shown`, its last 30 turns and `earlier`), the turns before as its transcript nears its top (`page` .. `paged`), what the search finds in transcripts it does not hold (`find`, `found`), and what its start did to its store (`store`, closed with `store\tseen`). So the first screen is rows, and nothing else crosses a mobile link until a chat opens. A reply's pictures come the same way, one at a time as they show, over the connection's second channel (`Script.picture`, the Mac's `PICTURE_SCRIPT`), and are kept in the app's images folder.

What is unseen is the server's, as on the Mac: the phone sends `read` when it shows a chat whose turn ended, so the done dot is the same on every window and after every restart, and `news` after `hello`, so the server also tells it of the machine's other folders (`brief` lines: what works there or ended unseen). The machine screen ends each folder's row with what is there (the spinner and how many work, else the done dot or the failed mark and how many ended unseen) and the app's badge counts them. A bot's meter sheet offers Start Fresh (`fresh`: a new agent session, its transcript, totals, board and notes kept, a draft to send). Its banners follow the Mac's rule: none for a chat another chat started or for a bot whose chats still work, and the text is the reply's first line.

## Glass and dither

Liquid Glass is for what floats over content and belongs to iOS: the navigation bars, the composer, the jump-to-end button, sheets, the search field. Dither is for what is drawn inside content: fills, picked rows, section rules, gauges, the spinner and status marks, the sunrise. Never glass inside the transcript's flow, and never dither on glass.

## Release

`ios/release.sh` archives for devices: with no team an unsigned archive (proof it builds for arm64 devices); with `--team` a signed archive and `Final.ipa`; with `--validate` or `--upload` it hands it to App Store Connect. The bundle identifier is `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml` (proposed `com.wannabespace.final`), the team `DEVELOPMENT_TEAM`. `TestFlight.md` has what TestFlight asks for beyond the build.
