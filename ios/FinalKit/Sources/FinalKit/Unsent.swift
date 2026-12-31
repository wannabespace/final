import CryptoKit
import Foundation

// The messages this device sent that its server is not known to have: kept on the disk till then, so one
// written with no link survives the app's end, and shown in their chat while they have not gone
// (`App.show_unsent` in machines/server_lines.blood). One handed to a link that was lost goes again only when
// its chat's log says it never arrived (`sendAgain`), after a launch as after a lost link.

/// What a link's file on the disk holds: the project's address and its messages, oldest first.
private struct UnsentFile: Codable { var place: String, messages: [Unsure] }

extension Kept {
    /// Where what was not sent yet waits, its pictures too: not in the caches, which iOS empties, and in no
    /// backup, which would send it again from another phone.
    static let waiting = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("unsent", isDirectory: true)

    /// It, made.
    static func made() -> URL {
        var u = waiting, v = URLResourceValues()
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        v.isExcludedFromBackup = true
        try? u.setResourceValues(v)
        return u
    }

    /// The file of the project at `place`.
    public static func unsent(_ place: String) -> URL {
        made().appendingPathComponent(SHA256.hash(data: Data(place.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() + ".json")
    }

    /// The addresses of the projects with messages not sent yet.
    public static func unsentPlaces() -> [String] { unsentFiles().map(\.place) }

    private static func unsentFiles() -> [UnsentFile] {
        ((try? FileManager.default.contentsOfDirectory(at: waiting, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }.compactMap { try? JSONDecoder().decode(UnsentFile.self, from: Data(contentsOf: $0)) }
    }

    /// Where the picture kept as `path` is now: an update of the app moves its folders.
    public static func image(_ path: String) -> String {
        if FileManager.default.fileExists(atPath: path) { return path }
        let here = waiting.appendingPathComponent("images/" + (path as NSString).lastPathComponent).path
        return FileManager.default.fileExists(atPath: here) ? here : path
    }

    /// Drops the pictures no draft and no message not sent yet names, a day after they were attached.
    public static func dropImages() {
        let drafts = UserDefaults.standard.dictionaryRepresentation().keys.filter { $0.hasPrefix("draft.") }.flatMap { load($0, Draft()).images }
        let used = Set((drafts + unsentFiles().flatMap { $0.messages.flatMap(\.item.images) }).map { ($0 as NSString).lastPathComponent })
        for f in (try? FileManager.default.contentsOfDirectory(at: images, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] where !used.contains(f.lastPathComponent) {
            let made = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
            if Date().timeIntervalSince(made) > 86400 { try? FileManager.default.removeItem(at: f) }
        }
    }
}

/// Whether `line` says what chat `id` is, ahead of its first message.
private func sets(_ line: String, _ id: String) -> Bool { ["bot", "folders", "pick", "account"].contains { line.hasPrefix("\($0)\t\(id)\t") } }

/// Takes out of `lines` those that say what chat `id` is.
func takeSetup(_ lines: inout [String], _ id: String) -> [String] {
    defer { lines.removeAll { sets($0, id) } }
    return lines.filter { sets($0, id) }
}

/// The lines among those before `lines[i]`, a `send`, that say what its chat is, since the chat's last message.
func setup(_ lines: [String], _ i: Int) -> [String] {
    let id = fields(lines[i], 3)[1]
    let from = lines[..<i].lastIndex { $0.hasPrefix("send\t\(id)\t") }.map { $0 + 1 } ?? 0
    return lines[from..<i].filter { sets($0, id) }
}

extension Unsure {
    /// The message as its chat shows it.
    var item: Item {
        let f = fields(line.trimmingCharacters(in: .newlines), 4)
        let parts = f.count == 4 ? decodeAll(f[3]) : []
        var it = Item(kind: .user, text: parts.first ?? "", images: Array(parts.dropFirst()))
        it.lot = given ? .given : .waits
        return it
    }

    /// Its chat, for one its server does not have: made of what was to go before the message.
    func made(on machine: String) -> Chat {
        let f = fields(line, 4)
        var c = Chat(id: chat, cwd: f.count > 2 ? f[2] : "")
        c.machine = machine
        for l in setup {
            let p = fields(l.trimmingCharacters(in: .newlines), l.hasPrefix("folders\t") ? 3 : 4)
            if let rest = p.last { c.apply(record: p[0] + "\t" + rest) }
        }
        return c
    }
}

extension Project {
    /// The messages not known to have arrived: those handed to a link, then those that wait for one.
    var pending: [Unsure] {
        unsure + outbox.indices.filter { outbox[$0].hasPrefix("send\t") }.map { Unsure(chat: fields(outbox[$0], 3)[1], line: outbox[$0], setup: setup(outbox, $0), given: false) }
    }

    /// Takes up what the last run of the app had not sent.
    func takeUnsent() {
        guard let store, let d = try? Data(contentsOf: store), let all = (try? JSONDecoder().decode(UnsentFile.self, from: d))?.messages else { return }
        unsure = all.filter(\.given)
        for i in unsure.indices { unsure[i].doubt = true }
        outbox = all.filter { !$0.given }.flatMap { $0.setup + [$0.line] } + outbox
        kept = all
        showUnsent()
    }

    /// Notes on the disk what is not known to have arrived, before any of it is written to the link, and shows it.
    func keepUnsent() {
        let all = pending
        if all != kept {
            kept = all
            if let store {
                if all.isEmpty { try? FileManager.default.removeItem(at: store) }
                else if let d = try? JSONEncoder().encode(UnsentFile(place: address, messages: all)) { try? d.write(to: store, options: .atomic) }
            }
        }
        showUnsent()
    }

    /// Shows in each chat its messages that have not gone: every one with no link, else those that wait
    /// for their chat's log.
    func showUnsent() {
        let all = kept.filter { state != .joined || !$0.given || $0.doubt }
        for i in chats.indices {
            let mine = all.filter { $0.chat == chats[i].id }.map(\.item)
            if chats[i].unsent != mine { chats[i].unsent = mine }
        }
        // The server's rows say which chats there are, once they come.
        if replaying { return }
        for u in all where chat(u.chat) == nil {
            var c = u.made(on: machine.id)
            c.unsent = all.filter { $0.chat == u.chat }.map(\.item)
            chats.append(c)
        }
    }

    /// Its rows are in: a chat of this device whose first message is still to go is there as one just sent.
    func startPending() {
        for u in pending where chat(u.chat)?.blank ?? true {
            if chat(u.chat) == nil { chats.append(u.made(on: machine.id)) }
            guard let i = chats.firstIndex(where: { $0.id == u.chat }) else { continue }
            chats[i].busy = true
            chats[i].waiting = true
            chats[i].since = Date()
        }
    }

    /// Takes message `k` of chat `id` that has not gone back: into the draft with `edit`, else for good.
    public func unsend(_ id: String, _ k: Int, edit: Bool) {
        let mine = pending.filter { $0.chat == id }, handed = unsure.indices.filter { unsure[$0].chat == id }
        guard mine.indices.contains(k) else { return }
        if k < handed.count {
            unsure.remove(at: handed[k])
            if mine.count > 1 { outbox = mine[k].setup + outbox }
        } else {
            outbox.remove(at: outbox.indices.filter { outbox[$0].hasPrefix("send\t\(id)\t") }[k - handed.count])
        }
        turns[id] = nil
        keepUnsent()
        // A chat made for it alone was never one.
        if let c = chat(id), c.blank {
            _ = takeSetup(&outbox, id)
            if !c.isBot { chats.removeAll { $0.id == id } }
        }
        if edit { gaveBack?(id, mine[k].item) }
    }

    /// Makes the worktree `name` of this folder for new chat `id` and gives where it is; with none, `unmade` says why.
    public func newTree(_ name: String, for id: String) async -> String? {
        making.insert(id)
        unmade[id] = nil
        defer { making.remove(id) }
        do {
            let made = madeTree(try await machine.run(Script.tree, [path, path + worktrees + name, name, ""]))
            unmade[id] = made.at == nil ? made.why : nil
            return made.at
        } catch {
            unmade[id] = trouble(String(describing: error), machine.name).replacingOccurrences(of: "; trying again", with: "")
            return nil
        }
    }
}

/// What `Script.tree` printed: where the worktree is, else git's words for why not.
func madeTree(_ out: String) -> (at: String?, why: String) {
    if let l = out.components(separatedBy: "\n").first(where: { $0.hasPrefix("final-made\t") }) { return (String(l.dropFirst(11)), "") }
    let said = out.trimmingCharacters(in: .whitespacesAndNewlines)
    return (nil, said.isEmpty ? "git did not run." : said)
}
