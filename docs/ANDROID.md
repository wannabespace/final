# Final for Android

One more window onto a Final server, never a server itself: it opens an SSH connection to a machine, runs `final --attach` there and speaks the server's own lines on that pipe, as the iPhone app does. A machine gets Final the first time the Mac opens a folder there; the phone cannot put it on one.

## Build and run

JDK 17 or newer, Gradle 9.6 or newer, and the Android SDK with Platform 37.2, Build-Tools 36.0.0 and Platform-Tools (`ANDROID_HOME`, or `sdk.dir` in `android/local.properties`). There is no Gradle wrapper yet: `gradle wrapper` makes one.

```sh
swift android/gen.swift            # from the repo's root: tokens, marks and version from the Mac's sources
cd android
gradle :kit:test                   # the logic's tests, on the JVM
gradle :app:installDebug           # onto a device or an emulator
gradle :app:bundleRelease          # unsigned; the store's key signs it
```

Without a server, sample chats: `adb shell am start -a android.intent.action.VIEW -d final://demo`. `final://open?address=<address>&chat=<id>` opens a place.

## What is where

- `kit/` is the logic, plain Kotlin with no Android in it: the twin of `ios/FinalKit`, file for file, with its tests and their expected values. A change to the server's lines, `server/chats/chat.blood`'s records or the scripts needs its twin here too. `Inline.kt` alone has no twin: it reads inline Markdown, which Foundation does for the iPhone.
- `app/` is the views (Jetpack Compose, one activity): `Pixel`, `Marks`, `Kit` and `Motion` are the look, `AppModel` the state and navigation, a file for each screen, `Pictures` and `Shown` the files a reply shows, `Device` the key and the small stores, `Notify` being away.
- `gen.swift` writes `Tokens.kt`, the colours and marks in `res` and `version.properties` from `kit/theme.blood`, `kit/pixel.blood`, `kit/motion.blood`, `package.blood` and `usage/posthog.blood` (where usage goes; its key is empty, so nothing is asked or sent: `docs/ANALYTICS.md`, Phones). A debug build sends usage only to a listener on the phone itself, by the launch extras `usagekey` and `usagehost`. Never edit those by hand.

The app's id is `com.wannabespace.finalapp`: `final` is a keyword in Kotlin and Java, so it cannot be part of a package.

It was ported from the iPhone app as of 7a2dd52: what `ios/` gained since is here only in part (`git diff 7a2dd52 -- ios` lists it; what 2f6269e brought is here).

## How it works

- **SSH** is JSch (the maintained `com.github.mwiede` fork) with Bouncy Castle for ed25519. The phone makes an ed25519 key; its seed is kept sealed by an AES key of the Android Keystore, out of backups. A machine's host key is trusted once, by its fingerprint; there are no passwords.
- **State** lives on the main thread in the kit's `Machine` and `Project`. Reading one of their `watched` properties is told to a Compose state (`Watched.Mark`), so whatever drew with it is drawn again when it changes, as Observation does on the iPhone.
- **Away**, a link lives as long as Android keeps the process. A `JobScheduler` job looks every fifteen minutes or so at what ended and notifies. There is no push.
