# Final for Android

The iPhone app's twin: your chats, from your own machine, over SSH.

You need JDK 17, Gradle 9.6 and the Android SDK. From the root of the repository:

```sh
swift android/gen.swift
cd android
gradle :app:installDebug
```

Just looking around? Open `final://demo` for sample chats and no server.

[How it works](../docs/ANDROID.md)
