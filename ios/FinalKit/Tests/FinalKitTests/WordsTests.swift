import Foundation
import Testing

/// What a person reads says "agent" where the code says bot (AGENTS.md, Bots): no text of the app has the
/// word. A text is a literal that is more than a lowercase key ("bot", "demo-bot").
@Test func noTextSaysBot() throws {
    var ios = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { ios.deleteLastPathComponent() }
    for folder in ["App", "FinalKit/Sources"] {
        let files = FileManager.default.enumerator(at: ios.appending(path: folder), includingPropertiesForKeys: nil)?.allObjects.compactMap { $0 as? URL } ?? []
        #expect(files.contains { $0.pathExtension == "swift" })
        for f in files where f.pathExtension == "swift" {
            for l in try String(contentsOf: f, encoding: .utf8).split(separator: "\n") where !l.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                let words = l.replacing(/\\\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)/, with: "")
                for m in words.matches(of: /"[^"]*"/) {
                    #expect(!m.output.contains(/\bBots?\b|\bbots?\b(?=.* )| bots?\b/), "\(f.lastPathComponent): \(m.output)")
                }
            }
        }
    }
}
