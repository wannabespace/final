# Final for iPhone and iPad

Your chats, in your pocket. The phone connects to your own machine over SSH, with nothing in between.

You need Xcode 26 and xcodegen. From the root of the repository:

```sh
swift ios/gen.swift
cd ios && xcodegen generate
open Final.xcodeproj
```

Just looking around? Launch with `-demo YES` for sample chats and no server.

[How it works](../docs/IOS.md) · [TestFlight](TestFlight.md)
