# android/

Final for Android.

## Android

`android/` is Final for Android (Kotlin, Jetpack Compose, Android 10 or later): the iPhone app's twin, one more window over SSH and never a server. `android/kit` is the logic in plain Kotlin, the twin of `ios/FinalKit` file for file, with its tests and their expected values (`gradle :kit:test`); `android/app` is the views. A reply's files are the iPhone's (`Shown.kt`, `Pictures.kt`), but a video and a sound play on the platform's own `VideoView`, and a PDF, a document, a text whole or any other file opens in the phone's app for it (`ACTION_VIEW` through the app's `FileProvider`, else the share sheet); Android reads no TIFF; a local server's chip is not here yet. A change to the server's lines, `server/chats/records.blood`'s records or the scripts that needs its twin in FinalKit needs it in `android/kit` too, and `swift android/gen.swift` runs whenever `swift ios/gen.swift` does. Its id is `com.wannabespace.finalapp`, since `final` is a keyword in Kotlin and Java. `android/README.md` says how to build and run it.
