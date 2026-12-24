# TestFlight

What App Store Connect asks for beyond the build. Screenshots are not needed for TestFlight, only for the App Store.

**Beta app description**: Final is a native chat client for CLI coding agents (Claude Code, Codex, Antigravity, Grok). On iPhone it is a window onto Final running on your own machines: it connects over SSH with a key it makes on the device, lists each project's chats, and lets you read the transcript as it streams, send and queue messages, switch models, stop a turn, see the changes in the project and be told when a turn finishes.

**What to test**: Try the Demo on the first screen (no server needed): open a chat, expand the commands and the reasoning, open Changes and Context from the menu, send a message and watch the canned turn stream. With your own machine: add its public key (key button on the Machines screen) to ~/.ssh/authorized_keys there, add the machine, trust its host key, open a project and send a message. Tell us about anything that reads badly in dark or light, with large text, or with VoiceOver.

**Feedback email**: (the owner's address)

**Beta App Review, sign-in information**: no account is needed. The app has a built-in demo that needs no server: on the first screen tap "Try the Demo". It opens a machine with sample chats (a finished turn with commands, a table and code, a turn in progress, a failed turn with its sign-in guidance, an archived chat); sending a message there plays a short canned reply. A real machine needs the reviewer's own SSH server running Final, which the demo stands in for.

**Review notes**: Final connects only to machines the user adds, over SSH, with a key made on the device and kept in the Keychain; it never asks for a password. It collects no data and has no analytics or accounts. The microphone and speech recognition are used only while the user dictates into the composer (the microphone button), on the device; the camera and photos only to attach a picture to a message.

**Export compliance**: ITSAppUsesNonExemptEncryption is NO. The SSH connection's cryptography (key exchange, signatures, AES-GCM, hashes) runs entirely in Apple's CryptoKit: swift-crypto re-exports CryptoKit on Apple platforms and swift-nio-ssh calls only that, so no cryptographic code of the app's own or a third party's ships in the binary (BoringSSL is not built for iOS). The owner remains responsible for the determination; if it is answered the other way in App Store Connect (standard algorithms, mass market), France needs an ANSSI declaration or is left out of distribution.
