import Foundation

/// A message an agent sent a chat it started (server/bots/subagents.blood's `from_parent`), read back as
/// `said_from` does: the agent's name ("" a chat that is none) and the words.
public func saidFrom(_ text: String) -> (name: String, text: String)? {
    let head = "[final] From "
    guard text.hasPrefix(head), let end = text.range(of: ":\n\n") else { return nil }
    let who = String(text[text.index(text.startIndex, offsetBy: head.count)..<end.lowerBound])
    let rest = String(text[end.upperBound...])
    if who == "the chat that started you" { return ("", rest) }
    let tail = ", the agent that started you"
    guard who.hasSuffix(tail), who.count > tail.count else { return nil }
    return (String(who.dropLast(tail.count)), rest)
}
