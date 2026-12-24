// swift-tools-version: 6.2
import PackageDescription

// Final's logic for iOS: the server's line protocol, the chat model it replays into, the
// Markdown and diff readers, and the SSH link that runs `final --attach` on a machine.
// The only dependency is Apple's swift-nio-ssh (and what it pulls in).
let package = Package(
    name: "FinalKit",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [.library(name: "FinalKit", targets: ["FinalKit"])],
    dependencies: [
        .package(url: "https://github.com/apple/swift-nio-ssh.git", from: "0.9.1"),
    ],
    targets: [
        .target(
            name: "FinalKit",
            dependencies: [.product(name: "NIOSSH", package: "swift-nio-ssh")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(name: "FinalKitTests", dependencies: ["FinalKit"], swiftSettings: [.swiftLanguageMode(.v6)]),
    ]
)
