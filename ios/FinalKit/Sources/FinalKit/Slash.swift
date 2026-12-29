import Foundation

// The composer's / list, as view/slash.blood has it: a command typed at the start of a line of
// the draft does what the phone can already do, and the person's own commands
// (~/.final/commands on the machine, read over the second channel) put their text in the draft
// for them to send. Nothing here reaches the model but what the person sends.

/// A command of the / list (view/slash.blood's `Command`): the word after the slash, its title
/// (`also`: its title in its other state), its glyph, whether it is about where the chat works,
/// and what the words typed after it are, for one that takes some.
public struct SlashCommand: Equatable, Sendable {
    public var name: String
    public var title: String
    public var also = ""
    public var symbol: String
    public var place = false
    public var takes = ""
}

/// The commands the phone can do, in the Mac's order (view/slash.blood's `commands`), each one an
/// action the phone has elsewhere. Left out: Compact Now (the context sheet's button), Update Agents (no agents' versions panel here),
/// Search, Switch Project, Open Folder and Add Machine (the screens behind the back button).
public let slashCommands: [SlashCommand] = [
    SlashCommand(name: "new", title: "New Chat", symbol: "square.and.pencil"),
    SlashCommand(name: "model", title: "Choose Model…", symbol: "cpu", takes: "A model's name and level, or Enter for the list"),
    SlashCommand(name: "stop", title: "Stop", symbol: "stop.fill"),
    SlashCommand(name: "continue", title: "Continue", symbol: "play.fill"),
    SlashCommand(name: "context", title: "What Fills the Context", symbol: "chart.bar"),
    SlashCommand(name: "continue-new", title: "Continue in a New Chat", symbol: "arrow.uturn.forward"),
    SlashCommand(name: "fork", title: "Fork Chat", symbol: "arrow.triangle.branch"),
    SlashCommand(name: "rename", title: "Rename Chat", also: "Rename Agent", symbol: "pencil", takes: "A new title, or Enter to edit it"),
    SlashCommand(name: "attach", title: "Attach Photos…", symbol: "paperclip"),
    SlashCommand(name: "agent", title: "New Agent", symbol: "person.crop.circle"),
    SlashCommand(name: "worktree", title: "Branch or Worktree…", symbol: "arrow.triangle.branch", place: true),
]

/// The commands that can be done now in chat `c` (nil: one not made yet), each with the title it
/// has now, as each shortcut's `on` says on the Mac (keys.blood): Stop while it works;
/// Continue once the person stopped it (`resumes`: `Project.canResume`); Context, Rename and Continue in a New Chat
/// once it has started (a bot never that),
/// and Fork once it has a whole reply;
/// where it works only before its first message.
public func slashOn(_ c: Chat?, resumes: Bool = false) -> [String: String] {
    let started = !(c?.blank ?? true), bot = c?.isBot ?? false, busy = c?.busy == true
    var names: Set = ["new", "model", "attach", "agent"]
    if busy { names.insert("stop") }
    if resumes { names.insert("continue") }
    if started {
        names.formUnion(["context", "rename"])
        if !bot { names.insert("continue-new") }
        if c?.lastReply != nil { names.insert("fork") }
    } else if !bot {
        names.insert("worktree")
    }
    let shown = slashCommands.filter { names.contains($0.name) }
    return Dictionary(uniqueKeysWithValues: shown.map { ($0.name, bot && !$0.also.isEmpty ? $0.also : $0.title) })
}

/// A command being typed (view/slash.blood's `SlashAt`): where its slash is, the word after it,
/// and, once a space follows the word, what is typed after that space.
public struct SlashAt: Equatable, Sendable {
    public var at: Int
    public var name: String
    public var spaced = false
    public var arg = ""
}

/// The command being typed at the draft's end (`slash_at`, with the caret at the end, where the
/// phone's field types): a slash that is the first thing on its line, not inside a code fence,
/// followed by a word with no slash in it. So a path, a URL or a slash mid-sentence is never one.
public func slashAt(_ text: String) -> SlashAt? {
    let b = Array(text.utf8)
    var start = b.count
    while start > 0 && b[start - 1] != 10 { start -= 1 }
    var p = start
    while p < b.count && (b[p] == 32 || b[p] == 9) { p += 1 }
    guard p < b.count, b[p] == 47 else { return nil }
    var e = p + 1
    while e < b.count && b[e] != 32 && b[e] != 9 { e += 1 }
    let name = String(decoding: b[(p + 1)..<e], as: UTF8.self)
    if name.contains("/") || inFence(String(decoding: b[0..<start], as: UTF8.self)) { return nil }
    if e == b.count { return SlashAt(at: p, name: name) }
    return SlashAt(at: p, name: name, spaced: true, arg: String(decoding: b[(e + 1)...], as: UTF8.self))
}

/// Whether what follows `before` is inside a fenced code block: after an odd number of fences.
private func inFence(_ before: String) -> Bool {
    var open = false
    for l in before.split(separator: "\n", omittingEmptySubsequences: false) {
        let s = l.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("```") || s.hasPrefix("~~~") { open.toggle() }
    }
    return open
}

/// The draft without the command being typed, as taking it leaves the rest (`take_slash`).
public func withoutSlash(_ text: String, _ t: SlashAt) -> String {
    String(decoding: Array(text.utf8)[0..<t.at], as: UTF8.self)
}

/// How well `part`, typed after the slash, fits a command named `name` that says `words`, best
/// first (`slash_fit`): the name starts with it, a word of what it says does, the name holds its
/// letters in order, what it says holds it. Nil when it does not fit.
public func slashFit(_ name: String, _ words: String, _ part: String) -> Int? {
    let p = part.lowercased(), n = name.lowercased(), w = words.lowercased()
    if n.hasPrefix(p) { return 0 }
    if w.split(separator: " ").contains(where: { $0.hasPrefix(p) }) { return 1 }
    var j = p.startIndex
    for ch in n where j < p.endIndex && ch == p[j] { j = p.index(after: j) }
    if j == p.endIndex { return 2 }
    if w.contains(p) { return 3 }
    return nil
}

/// The person's own command (view/slash.blood's `Yours`): its name and the text it puts in the draft.
public struct Yours: Equatable, Sendable {
    public var name: String
    public var text: String
}

/// The person's own commands from their file's text (`read_yours`): a line a command, its name (a
/// leading slash allowed), a space, and its text, `\n` a new line in it; blank lines and those
/// starting with # are passed over. A line that is no command is left out, and a note says why.
public func readYours(_ text: String) -> ([Yours], [String]) {
    var out: [Yours] = [], notes: [String] = []
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
    for (i, raw) in lines.enumerated() {
        let l = raw.trimmingCharacters(in: .whitespaces)
        if l.isEmpty || l.hasPrefix("#") { continue }
        let from = l.hasPrefix("/") ? l.index(after: l.startIndex) : l.startIndex
        let cut = l[from...].firstIndex(where: { $0 == " " || $0 == "\t" }) ?? l.endIndex
        let name = String(l[from..<cut])
        let body = l[cut...].trimmingCharacters(in: .whitespaces)
        let at = "~/.final/commands, line \(i + 1)"
        let ok = !name.isEmpty && name.unicodeScalars.allSatisfy { ($0.isASCII && CharacterSet.alphanumerics.contains($0)) || $0 == "-" || $0 == "_" }
        if !ok { notes.append("\(at): “\(l[..<cut])” is not a name.") }
        else if body.isEmpty { notes.append("\(at): /\(name) has no text after it.") }
        else if macCommandNames.contains(name) || out.contains(where: { $0.name == name }) { notes.append("\(at): /\(name) is taken.") }
        else { out.append(Yours(name: name, text: body.replacingOccurrences(of: "\\n", with: "\n"))) }
    }
    return (out, notes)
}

/// Every built-in name the Mac's list has, which the person's own may not take there either.
let macCommandNames: Set<String> = ["new", "model", "update", "stop", "context", "compact", "continue", "continue-new", "fork", "rename", "attach", "search", "agent", "project", "folder", "machine", "branch", "worktree"]

/// Where the person's own commands are: the machine's `~/.final/commands`, which the Mac window
/// reads there too (the server never does).
public extension Script {
    static let commands = #"cat "$HOME/.final/commands" 2>/dev/null; exit 0"#
}

/// A row of the / list (`SlashRow`): a command (`take` its name), or one of the person's own.
public struct SlashRow: Equatable, Sendable, Identifiable {
    public var name: String
    public var symbol: String
    public var words: String
    public var section = ""
    /// The person's own command's text.
    public var text = ""
    public var takes = ""
    /// What the words after /model name: the pick.
    public var pick = ""
    public var id: String { name }
}

/// The / list's rows (`slash_rows_for`): every command `on` names (each with the title it has
/// now) and the person's own when only the slash is typed, by section; those that what follows
/// it fits, best first; or, once a command that takes words has them, that one alone with what
/// they name (`model` reads them as the model list's search does). None when nothing fits.
public func slashRows(_ t: SlashAt, on: [String: String], yours: [Yours], model: ([String]) -> (String, String)? = { _ in nil }) -> [SlashRow] {
    var all: [SlashRow] = []
    for c in slashCommands {
        guard let title = on[c.name] else { continue }
        let words = title.hasSuffix("…") ? String(title.dropLast()) : title
        all.append(SlashRow(name: c.name, symbol: c.symbol, words: words, section: c.place ? "Place" : "Chat", takes: c.takes))
    }
    for y in yours { all.append(SlashRow(name: y.name, symbol: "text.quote", words: y.text.components(separatedBy: "\n")[0], section: "Yours", text: y.text)) }
    if t.spaced {
        guard var r = all.first(where: { $0.name == t.name && !$0.takes.isEmpty }) else { return [] }
        r.section = ""
        let arg = t.arg.trimmingCharacters(in: .whitespaces)
        if arg.isEmpty { r.words = r.takes; return [r] }
        if r.name == "model" {
            guard let (pick, label) = model(arg.lowercased().split(separator: " ").map(String.init)) else { return [] }
            r.words = label; r.pick = pick
            return [r]
        }
        r.words = "“\(arg)”"
        return [r]
    }
    if t.name.isEmpty { return all }
    var out: [SlashRow] = []
    for k in 0..<4 { for var r in all where slashFit(r.name, r.words, t.name) == k { r.section = ""; out.append(r) } }
    return out
}

/// The model words after /model name, as the model list's search reads them, with a reasoning
/// level of it as the last word when there is one ("opus high") (`App.model_by_words`): what
/// picking it picks and how its chip names it. `only` is a started chat's agent; a newest
/// version before an older.
public func modelByWords(_ parts: [String], models: [Model], only: Agent?) -> (String, String)? {
    let parts = parts.filter { !$0.isEmpty }
    guard !parts.isEmpty else { return nil }
    for cut in 0..<2 {
        if cut == 1 && parts.count < 2 { break }
        let find = parts[0..<(parts.count - cut)].joined(separator: " ")
        let level = cut == 1 ? parts[parts.count - 1] : ""
        for older in [false, true] {
            for m in models {
                if m.older != older || (only != nil && m.agent != only) { continue }
                if !"\(m.name) \(m.series) \(m.agent.title)".lowercased().contains(find) { continue }
                if level.isEmpty { return (m.series, m.name) }
                for l in m.levels where l.lowercased() == level || levelLabel(l).lowercased() == level { return ("\(m.series)@\(l)", "\(m.name) · \(levelLabel(l))") }
            }
        }
    }
    return nil
}

/// A quote of `text` to put in the draft after `before` (compose.blood's `quote_block`): set apart
/// by a blank line, after the line naming where it is from (`head`) when there is one.
public func quoteBlock(_ text: String, before: String, head: String = "") -> String {
    var out = before.isEmpty || before.hasSuffix("\n\n") ? "" : before.hasSuffix("\n") ? "\n" : "\n\n"
    if !head.isEmpty { out += "`\(head)`\n" }
    var t = text
    while let l = t.last, l.isWhitespace { t.removeLast() }
    for l in t.components(separatedBy: "\n") { out += l.trimmingCharacters(in: .whitespaces).isEmpty ? ">\n" : "> \(l)\n" }
    return out + "\n"
}
