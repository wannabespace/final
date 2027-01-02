import Foundation
import Observation
import CryptoKit

/// How a link to a machine stands, said as the composer's place line says it.
public enum LinkState: Equatable, Sendable {
    case idle
    case connecting(String)
    case joined
    /// Why it failed, and whether trying again on its own could mend it.
    case failed(String, lasting: Bool)
    /// The machine's key is new to this device: the person trusts it once.
    case newHost(name: String, fingerprint: String, key: String)
}

/// One machine: its ssh connection, shared by every project open on it and by the scripts the
/// phone runs there (folders, projects, the folder's scan).
@MainActor @Observable
public final class Machine: Identifiable {
    public let remote: Remote
    public let provider: Provider
    public var state: LinkState = .idle
    /// The folders the server there has chats in, newest first; nil until asked.
    public var projects: [(path: String, chats: Int)]?
    public nonisolated var id: String { remote.address }
    @ObservationIgnored private var conn: SSHConnection?
    @ObservationIgnored private var dialing: Task<SSHConnection, Error>?

    /// The machine this one is reached through (`final --through`), for one only that machine reaches.
    @ObservationIgnored public let door: Machine?
    public let name: String

    public init(remote: Remote, provider: Provider, name: String? = nil, door: Machine? = nil) {
        self.remote = remote.machine
        self.provider = provider
        self.name = name ?? remote.name
        self.door = door
    }

    /// The connection, made again when it was lost.
    public func connection() async throws -> SSHConnection {
        if let c = conn, c.isActive { return c }
        if let d = dialing { return try await d.value }
        let r = remote
        let key = KeyStore.key()
        let task = Task.detached { try await SSHConnection.connect(host: r.bare, port: r.port, user: r.user.isEmpty ? "root" : r.user, key: key, keys: KnownHosts()) }
        dialing = task
        defer { dialing = nil }
        do {
            let c = try await task.value
            conn = c
            if case .newHost = state { state = .idle }
            return c
        } catch let SSHFailure.newHost(fp, key) {
            state = .newHost(name: name, fingerprint: fp, key: key)
            throw SSHFailure.newHost(fingerprint: fp, key: key)
        }
    }

    /// The worktree folders of chats there that are gone (`App.folder_gone`), each asked once a
    /// session, all those asked at once in one call (`Script.goneAll`).
    public var gone: Set<String> = []
    @ObservationIgnored private var looked: Set<String> = []

    /// Asks which of `folders` are gone, those not asked before this session.
    public func lookGone(_ folders: [String]) async {
        let new = Set(folders).subtracting(looked).sorted()
        guard !new.isEmpty else { return }
        looked.formUnion(new)
        // Its own task: a list that goes before the answer comes does not cut it short.
        guard let out = await Task(operation: { try? await self.run(Script.goneAll, new) }).value else { looked.subtract(new); return }
        gone.formUnion(goneOf(out, new))
    }

    /// What the open chat's own check found of its folder.
    public func markGone(_ folder: String, _ isGone: Bool) {
        looked.insert(folder)
        if isGone { gone.insert(folder) } else { gone.remove(folder) }
    }

    /// Trusts the key the machine showed, from now on.
    public func trust() {
        guard case let .newHost(_, _, key) = state else { return }
        KnownHosts.trust(remote.hostID, key)
        state = .idle
    }

    /// Answers scripts without a link (the demo).
    public var canned: ((String) -> String)?

    /// Files fetched at once from here (`ask` in Copies.swift): sshd opens ten channels on one
    /// connection as it ships, and the links and the other scripts take some of them.
    static let fetchesMost = 4
    @ObservationIgnored private var fetches = 0
    @ObservationIgnored private var waiting: [CheckedContinuation<Void, Never>] = []

    func turn() async {
        // One reached through another machine takes of that one's channels.
        if let door { return await door.turn() }
        if fetches < Self.fetchesMost { fetches += 1 } else { await withCheckedContinuation { waiting.append($0) } }
    }
    func over() { if let door { door.over() } else if waiting.isEmpty { fetches -= 1 } else { waiting.removeFirst().resume() } }

    /// Runs `script` there with `args` and gives what it printed.
    public func run(_ script: String, _ args: [String] = []) async throws -> String {
        if let canned { return canned(script) }
        let raw = await collect(try await open(Script.command(script, args)))
        return Script.output(raw) ?? raw
    }

    /// Asks the server's machine which folders it has chats in.
    public func loadProjects() async {
        do {
            let out = try await run(Script.projects)
            if let why = unreadChats(out) { throw SSHFailure.other(why) }
            projects = parseProjects(out)
            if case .failed = state { state = .idle }
        } catch SSHFailure.newHost {
            // `connection()` has said so in `state`.
        } catch {
            let why = trouble(String(describing: error), name)
            state = .failed(why, lasting: lasting(why))
        }
    }

    /// The folders in `path` there (the home folder for ""), made first with `make`: where that
    /// is, its folders and which of them are repositories, or why it is not there.
    public func folders(_ path: String, make: Bool = false) async throws -> Folders {
        let out = try await run(Script.folders, [path, make ? "make" : ""] + (projects ?? []).map(\.path))
        guard let f = parseFolders(out, path: path, machine: name) else { throw SSHFailure.other(lastLine(out)) }
        return f
    }

    /// Runs `command` there, its output as it comes: on the ssh connection, or in a debug build
    /// given `-bridge`, the bridge's.
    public func open(_ command: String) async throws -> any Exec {
        if let door { return try await door.open(throughCommand(remote.address, command)) }
        #if DEBUG
        if let port = Bridge.port { return try await Bridge.open(port, command) }
        #endif
        return try await connection().open(command)
    }

    public func drop() {
        conn?.close()
        conn = nil
    }
}

/// Where a message stands in its chat's log: how many turns the person began up to it, and how many
/// messages were queued in that turn up to it (`Spot` in server/chats/unsure_messages.blood).
struct Spot: Comparable, Codable {
    var turn = 0
    var n = 0
    func next(_ mid: Bool) -> Spot { mid ? Spot(turn: turn, n: n + 1) : Spot(turn: turn + 1) }
    static func < (a: Spot, b: Spot) -> Bool { (a.turn, a.n) < (b.turn, b.n) }
}

/// A `send` line handed to the server and not yet echoed back: the lines just before it that say
/// what its chat is, where its chat's last message stood then, and whether its link was lost since,
/// so only the chat's log says if it arrived (`Unsure` in server/chats/unsure_messages.blood).
struct Unsure: Codable, Equatable {
    var chat: String, line: String, setup: [String] = [], after = Spot(), doubt = false
    /// Whether it was handed to a link: one that was not waits in `outbox` (Unsent.swift).
    var given = true
    /// Whether `text`, as the log has a message, is the one it sent (a fork's first is led by the server's words).
    func sent(_ text: String) -> Bool {
        let f = fields(line.trimmingCharacters(in: .newlines), 4)
        let words = f.count == 4 ? decodeAll(f[3]).first ?? "" : ""
        return text == words || text.hasSuffix("\n\n" + words)
    }
}

/// A chat of another folder on the machine, as its server tells of it (`brief` in
/// server/server.blood): its id, folder, title, state (`working`, `unseen`, `failed`, `idle`)
/// when it was last active (wall nanoseconds) and its project's folder.
public struct Brief: Equatable, Sendable {
    public var id: String
    public var cwd: String
    public var title: String
    public var state: String
    public var active: Double
    public var home: String

    public init?(_ parts: [String]) {
        guard parts.count >= 6 else { return nil }
        id = parts[0]; cwd = parts[1]; title = parts[2]; state = parts[3]
        active = Double(parts[4]) ?? 0; home = parts[5]
    }

    /// Whether it is in folder `path` or one of its worktrees.
    public func within(_ path: String) -> Bool { cwd == path || home == path }
}

/// The number of the server's lines and records this app speaks (`LINES` in server/serve.blood).
public let serverLines = 8

/// What to say when `answer`, a server's to `build`, is one of other lines than this app's, "" when it
/// is not (`other_final`): which of the two has to be updated.
func otherFinal(_ answer: String, _ machine: String) -> String {
    let theirs = Int(fields(answer, 3).dropFirst(2).first ?? "") ?? 0
    return theirs == serverLines ? "" : theirs > serverLines ? "Update Final on this \(thisDevice)." : "Update Final on \(machine)."
}

/// One project on a machine as a window sees it (window/app.blood's `App`): its server's chats, kept
/// by a `final --attach` link that is made again whenever it drops.
@MainActor @Observable
public final class Project: Identifiable {
    public let machine: Machine
    /// The folder on the machine.
    public let path: String
    public var chats: [Chat] = []
    /// What the machine's server listed, else what the Mac starts with (`startingModels`).
    public var models: [Model] = startingModels
    /// How each agent's list stands on this machine (`parseAgentStates`).
    public var agentStates: [String] = []
    /// The last four of each CLI's API key on this machine, by its command (`keys`): never a key.
    public var keys: [String: String] = [:]
    /// What the machine's server says of each CLI's limits there (`limits` lines, asked with `limits`).
    public var limits: [Limits] = []
    /// The CLIs' sign-ins there (`accounts`).
    public var accounts: [Account] = []
    /// When the agents that list no models were last asked again (`askModels`).
    private var modelsAsked: Date?
    /// The message asked back into the draft (`edit`), till its server gives it.
    @ObservationIgnored var taking: (chat: String, text: String)?
    /// Called as a machine a Mac gave this phone came into its list, or is to go from it.
    @ObservationIgnored public var given: ((GivenOutcome) -> Void)?
    /// This phone's link to another machine whose server started chat `id` on this one, and keeps a copy of it.
    @ObservationIgnored public var through: ((_ id: String) -> Project?)?
    /// Called with a chat and the message taken back out of its queue for its draft.
    @ObservationIgnored public var gaveBack: ((String, Item) -> Void)?
    /// This phone's own way to the machine at an address, while it is linked there.
    @ObservationIgnored public var linkedTo: ((_ address: String) -> Machine?)?
    /// The machines only this one's server is known to reach, by their addresses (`holder`).
    @ObservationIgnored var beyond: [String: Machine] = [:]
    public var state: LinkState = .idle { didSet { showUnsent() } }
    /// Whether the server has replayed its chats since the link was made.
    public var ready = false
    /// The chat on screen, which is looked at while the app is in front (`seen`).
    public var watching: String?
    /// Whether the server said the rows it sent on this link are whole (`whole`).
    public var found = false
    /// What works or ended unseen in the machine's other folders, as its server tells it.
    public var elsewhere: [Brief] = []
    /// What the server's start did to its store (`store`), shown till the person closes it.
    public var note = ""
    /// What the server found for the search `hitsFor` in transcripts this device does not hold
    /// (`found`): the chats' ids.
    public var hitsFor = ""
    public var hits: [String] = []
    /// The line each was found in, for the search `linesFor` (`lines`).
    public var linesFor = ""
    public var hitLines: [String: String] = [:]
    /// The chat whose log was asked for (`open`), those whose log is coming in, the chat whose
    /// earlier turns were asked for (`page`) and them as they come, and the search last asked.
    @ObservationIgnored var askedOpen = ""
    @ObservationIgnored var opening: Set<String> = []
    @ObservationIgnored var paging = ""
    @ObservationIgnored var pageIn: Chat?
    @ObservationIgnored var askedFind = ""
    /// Called when a turn ends live (not in a replay), for the notification.
    @ObservationIgnored public var finished: ((Chat) -> Void)?
    @ObservationIgnored var outbox: [String] = []
    @ObservationIgnored var unsure: [Unsure] = []
    /// What of both is kept on the disk, and where, none for a link nothing is sent on (Unsent.swift).
    @ObservationIgnored var kept: [Unsure] = []
    @ObservationIgnored let store: URL?
    /// The new chats whose worktree is being made, and why that of one could not be (`newTree`).
    public internal(set) var making: Set<String> = []
    public var unmade: [String: String] = [:]
    /// The sign-in picked here last for new chats of a CLI (`last_accounts`).
    var picked: [Agent: String] = [:]
    @ObservationIgnored var replaying = false
    @ObservationIgnored var channel: (any Exec)?
    @ObservationIgnored var loop: Task<Void, Never>?
    @ObservationIgnored var fails = 0
    @ObservationIgnored var kick: CheckedContinuation<Void, Never>?
    @ObservationIgnored let seed: String
    @ObservationIgnored var made = 0
    /// Usage.swift: where events go, the new chats already said, the turns this phone's messages
    /// began, and whether this link was said to have come whole.
    @ObservationIgnored var usage = Usage.shared
    @ObservationIgnored var begun: Set<String> = []
    @ObservationIgnored var turns: [String: Turn] = [:]
    @ObservationIgnored private var linkSaid = false

    public nonisolated var id: String { "\(machine.id)\(path)" }

    public init(machine: Machine, path: String, store: URL? = nil) {
        self.machine = machine
        self.path = path
        self.store = store
        seed = String(Int(Date().timeIntervalSince1970 * 1000))
        takeUnsent()
    }

    public var address: String { machine.remote.at(path) }
    public var name: String { folderName(path) }

    /// The chats the list shows, newest first: the plain chats, not bots, and not started by one
    /// (those show under their bot).
    public var listed: [Chat] { chats.filter { !$0.archived && plain($0) }.reversed() }

    // MARK: Bots

    /// The bots, in the order they were made: started ones, and one being made while it is open.
    public var bots: [Chat] { chats.filter { $0.isBot && !$0.archived && (!$0.blank || $0.id == watching) } }

    /// The chats chat `id` started, oldest first.
    public func kids(_ id: String) -> [Chat] { id.isEmpty ? [] : chats.filter { $0.parent == id } }

    /// Whether a chat belongs in the plain list.
    public func plain(_ c: Chat) -> Bool {
        if c.isBot { return false }
        if c.parent.isEmpty { return true }
        return !chats.contains { $0.id == c.parent && $0.isBot }
    }

    /// What the chats bot `id` started have used, all together.
    public func spent(_ id: String) -> Meter { kids(id).reduce(into: Meter()) { $0.add($1.meter) } }

    /// A bot's state and how many of the chats it started are working.
    public func botState(_ b: Chat) -> (BotState, Int) {
        let working = kids(b.id).filter(\.busy).count
        if b.blank { return (.new, working) }
        if b.busy { return (.working, working) }
        if b.failed { return (.failed, working) }
        if working > 0 && kidWaiting(b) == nil { return (.waiting, working) }
        return (needsYou(b) ? .needsYou : .idle, working)
    }

    /// Whether chat `c` waits on the person, for bots and chats alike (`App.needs_you` in
    /// bots/bots.blood): nothing it started still works, and it asks the person something
    /// (`asksAs`) until it is answered, seen or not, or it is a bot (which reports back) that
    /// ended unseen. A subagent it was told of that still asks waits on the person here, whatever else
    /// works, and never in the subagent's own chat too.
    public func needsYou(_ c: Chat) -> Bool {
        if c.busy || !c.unsent.isEmpty || c.hold != nil || chats.contains(where: { $0.id == c.parent && $0.isBot }) { return false }
        if kidWaiting(c) != nil { return true }
        if kids(c.id).contains(where: { $0.busy || !$0.unsent.isEmpty }) { return false }
        return !c.asksAs.isEmpty || (c.unread && c.isBot)
    }

    /// Why the server refused the last edit of a chat's (`refused`, in its own words), till the next.
    public var refused: [String: String] = [:]

    /// A new bot drawn from `seed` and named from it, in this folder; made on the server with
    /// its first message.
    public func newBot(_ seed: UInt64) -> String {
        var c = Chat(id: newID(), cwd: path)
        c.machine = machine.id
        c.bot = spriteName(seed)
        c.seed = seed
        chats.append(c)
        return c.id
    }

    /// A new avatar for bot `id`; one not started yet takes the new seed's name too, unless it
    /// was named by hand. A started bot's server keeps it.
    public func shuffle(_ id: String, _ seed: UInt64) {
        guard let i = chats.firstIndex(where: { $0.id == id }), chats[i].isBot else { return }
        if chats[i].blank {
            if chats[i].bot == spriteName(chats[i].seed) { chats[i].bot = spriteName(seed) }
        } else {
            say(records("bot\t\(id)\t\(chats[i].cwd)", [chats[i].bot, "\(seed)"]))
        }
        chats[i].seed = seed
    }

    /// Names a bot not started yet.
    public func nameBot(_ id: String, _ name: String) {
        guard let i = chats.firstIndex(where: { $0.id == id }), chats[i].blank else { return }
        chats[i].bot = name
    }

    /// The chats put away, newest first.
    public var archived: [Chat] { chats.filter { $0.archived }.reversed() }

    public func chat(_ id: String) -> Chat? { chats.first { $0.id == id } }

    /// A new chat's id: unique to this device's run, as a window's are.
    public func newID() -> String {
        made += 1
        return "\(seed)-\(made)"
    }

    /// Whether `id` is a chat this device made here and has not sent yet, rather than one of the
    /// server's that its rows have not brought in.
    public func isNew(_ id: String) -> Bool { id.hasPrefix("\(seed)-") }

    // MARK: The link

    public func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in await self?.run() }
    }

    public func stop() {
        loop?.cancel()
        loop = nil
        channel?.close()
        channel = nil
        state = .idle
    }

    /// Connects again now, after a failure the person has dealt with (Try Again).
    public func retry() {
        fails = 0
        if let k = kick { kick = nil; k.resume() } else if loop == nil { start() }
    }

    /// Asks for its rows anew on a new connection: one that was joined may have died with the app suspended,
    /// and says nothing of what ended since. `looked` says when it is over.
    public func lookAgain() {
        found = false
        guard state == .joined else { return retry() }
        channel?.close()
        machine.drop()
    }

    /// Whether its rows came since `lookAgain`, or it could not be reached.
    public var looked: Bool { if case .newHost = state { return true }; return found || fails > 0 }

    private func wait(_ seconds: Double) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            kick = c
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(seconds))
                guard let self, let k = self.kick else { return }
                self.kick = nil
                k.resume()
            }
        }
    }

    /// What the machine's server knows this link by, however often it is made: the one before it is over then, and
    /// nothing that still comes by it counts (`link` in server/server.blood).
    private let word = UUID().uuidString

    private func run() async {
        while !Task.isCancelled {
            var joined = false
            var said = "", plain = false
            do {
                if case .failed = state {} else { state = .connecting("Connecting to \(machine.name)…") }
                let ch = try await machine.open("bash -ls")
                channel = ch
                ch.write(Script.attach)
                var buf: [UInt8] = []
                read: for await o in ch.output {
                    guard case let .bytes(b) = o else { break read }
                    buf += b
                    for l in takeLines(&buf) {
                        if joined {
                            if l == "whole" { settle() } else { receive(l) }
                        } else if l == Script.attached {
                            // Its build first, whose answer says whether the two speak the same lines.
                            ch.write("link\t\(word)\nbuild\t0\nstore\nkeys\nlimits\naccounts\nhello\t\(path)\n")
                            // Who this phone is, by the link of the machine's every chat alone.
                            if path == "*" { ch.write(deviceLine(name: Kept.deviceName, publicLine: KeyStore.publicLine(), version: Kept.version)) }
                        } else if l.hasPrefix("build\t") {
                            said = otherFinal(l, machine.name)
                            if !said.isEmpty { plain = true; break read }
                            joined = true
                            fails = 0
                            state = .joined
                            rejoin()
                            flush()
                        } else if l.hasPrefix(Script.need) {
                            plain = true
                            said = "Final is not on \(machine.name) (\(l.dropFirst(Script.need.count))): open a folder there once from Final on a Mac, which puts it there."
                            break read
                        } else if !l.trimmingCharacters(in: .whitespaces).isEmpty {
                            said += l + "\n"
                        }
                    }
                }
                ch.close()
                if !plain { said = trouble(said.isEmpty ? "connection closed" : said, machine.name) }
            } catch let SSHFailure.newHost(fp, _) {
                state = .newHost(name: machine.name, fingerprint: fp, key: "")
                if case let .newHost(_, _, key) = machine.state { state = .newHost(name: machine.name, fingerprint: fp, key: key) }
                await wait(3600)
                continue
            } catch {
                said = trouble(String(describing: error), machine.name)
            }
            channel = nil
            if Task.isCancelled { break }
            ready = ready && joined
            if joined {
                state = .connecting("Lost \(machine.name), connecting again…")
                continue
            }
            fails += 1
            let lasts = lasting(said)
            state = .failed(said, lasting: lasts)
            await wait(lasts ? 3600 : min(60, 5 * pow(2, Double(min(fails, 5) - 1))))
        }
    }

    /// Hands `line` to the server, now or once it is joined.
    func say(_ line: String) {
        outbox.append(line + "\n")
        flush()
    }

    /// Says of chat `id` what its agent's server can do too: to that one, and true, while this machine is out of reach
    /// and that one is not (`App.line_machine`). Never a message: only this server's log says whether one arrived.
    @discardableResult
    private func sayThrough(_ line: String, _ id: String) -> Bool {
        guard state != .joined, let p = through?(id) else { say(line); return false }
        p.say(line)
        return true
    }

    /// Whether this link's server started chat `id` on another machine, and is in reach.
    public func passes(_ id: String) -> Bool { state == .joined && chat(id)?.far == true }

    /// Writes what waits for the server, once it is joined.
    func flush() {
        // The demo has no server: what is sent is taken at once (`offline`), and nothing waits for a link.
        if offline != nil { outbox = [] }
        guard state == .joined, let ch = channel, !outbox.isEmpty else { return keepUnsent() }
        // A message, with what its chat is sent after it, waits while an earlier one is in doubt or
        // the chat's log is not in, which says where it stands (`App.hand_over_to`).
        var held = Set(unsure.filter(\.doubt).map(\.chat)), keep: [String] = [], out: [String] = []
        for line in outbox {
            let f = fields(line.trimmingCharacters(in: .newlines), 3)
            let id = f.count > 1 ? f[1] : ""
            if f[0] == "send", !held.contains(id), replaying || chat(id)?.whole == false {
                held.insert(id)
                // What says what its chat is waits with it.
                keep += takeSetup(&out, id)
                if !replaying, wantsLog(id) { out.append("open\t\(id)\n") }
            }
            if held.contains(id), !["open", "page"].contains(f[0]) { keep.append(line) } else { out.append(line) }
        }
        outbox = keep
        for (i, line) in out.enumerated() where line.hasPrefix("send\t") {
            let id = fields(line, 3)[1]
            unsure.append(Unsure(chat: id, line: line, setup: setup(out, i), after: chat(id)?.spot ?? Spot()))
        }
        // Noted as handed over before it is: the app may end at any line.
        keepUnsent()
        for line in out {
            if line.hasPrefix("send\t") {
                // The images it names go first, for a server that cannot read this device's files.
                for path in decodeAll(fields(line, 4).last ?? "").dropFirst() {
                    if let data = FileManager.default.contents(atPath: Kept.image(path)) {
                        ch.write("image\t\((path as NSString).lastPathComponent)\t\(data.base64EncodedString())\n")
                    }
                }
            }
            ch.write(line)
        }
    }

    /// Starts over on a new link, which replays every chat: what was not sent yet is kept.
    func rejoin() {
        for i in unsure.indices { unsure[i].doubt = true }
        for id in turns.keys { turns[id]?.after = nil }
        // New bots are this device's alone: the server's replay does not bring them back (`App.rejoin`).
        chats = chats.filter { $0.blank && $0.isBot }
        replaying = true
        found = false
        elsewhere = []
        askedOpen = ""
        opening = []
        paging = ""
        pageIn = nil
        askedFind = ""
    }

    /// Whether chat `id`'s log is to be asked for: not when it is on its way (`App.want_log`).
    private func wantsLog(_ id: String) -> Bool {
        if askedOpen == id || opening.contains(id) { return false }
        opening.insert(id)
        return true
    }

    /// Chat `id`'s messages in doubt that its log does not have past where they were sent go again,
    /// first (`settle_doubts`).
    private func sendAgain(_ id: String) {
        let spots = chat(id)?.spots ?? []
        var again: [String] = [], from = Spot()
        for u in unsure where u.chat == id && u.doubt {
            if let s = spots.first(where: { $0.spot > max(from, u.after) && u.sent($0.text) }) { from = s.spot } else { again += u.setup + [u.line] }
        }
        unsure.removeAll { $0.chat == id && $0.doubt }
        outbox = again + outbox
    }

    /// The server has replayed its chats: a message it shows no sign of getting goes again, once
    /// its chat's log is in to say so (`shown`).
    func settle() {
        replaying = false
        found = true
        ready = true
        ask()
        startPending()
        for id in Set(unsure.filter(\.doubt).map(\.chat)) {
            if chat(id)?.whole == false { if wantsLog(id) { outbox.append("open\t\(id)\n") } } else { sendAgain(id) }
        }
        flush()
        caughtUp()
        if path == "*", !linkSaid, tracks {
            linkSaid = true
            track(.machineLink, Usage.Props(place: Usage.place(machine.provider), machines: Kept.machines.count))
        }
    }

    /// What this device needs past the rows (`App.ask`): the log of the
    /// chat on screen, once.
    func ask() {
        guard let w = watching, let c = chat(w), !c.whole, askedOpen != w else { return }
        askedOpen = w
        outbox.append("open\t\(w)\n")
    }

    /// Chat `id` is on screen: it is looked at, and its log asked for when it is only a row.
    public func show(_ id: String) {
        watching = id
        opened(id)
        seen(id)
        ask()
        flush()
    }

    /// Asks for the turns of chat `id` before those it holds, as its transcript nears its top
    /// (`App.ask`'s `page`), or every one of them with `all`.
    public func more(_ id: String, all: Bool = false) {
        guard paging.isEmpty, let c = chat(id), c.whole, c.earlier > 0 else { return }
        paging = id
        say(records("page", all ? [id, "\(c.earlier)", "all"] : [id, "\(c.earlier)"]))
    }

    /// Whether earlier turns of chat `id` are on their way.
    public func paging(_ id: String) -> Bool { paging == id }

    /// Whether chat `c` is what the search `find` asks for (`App.matches`): by its title, else by
    /// what it says, which the server finds for a chat this device does not hold whole.
    public func matches(_ c: Chat, _ find: String) -> Bool {
        let f = find.trimmingCharacters(in: .whitespaces)
        if f.isEmpty || containsFolded(c.title, f) { return true }
        return c.whole && c.earlier == 0 ? c.says(Wanted(f)) : hitsFor == f && hits.contains(c.id)
    }

    /// The line chat `c` was found in, for its row to show in place of its second line, when `find`
    /// finds it by what was said in it and not by its title (`App.found_in`); "" otherwise.
    public func foundIn(_ c: Chat, _ find: String) -> String {
        let f = find.trimmingCharacters(in: .whitespaces)
        if f.isEmpty || containsFolded(c.title, f) { return "" }
        return c.whole && c.earlier == 0 ? c.said(Wanted(f)) : linesFor == f ? hitLines[c.id] ?? "" : ""
    }

    /// Whether chats the search `find` asks for may still come (`App.still_finding`): the list is not in, or the server
    /// has not answered for those this device does not hold whole. A link that failed brings none.
    public func looking(_ find: String) -> Bool {
        if case .failed = state { return false }
        return !ready || hitsFor != find.trimmingCharacters(in: .whitespaces) && chats.contains { !$0.whole || $0.earlier > 0 }
    }

    /// The search typed: the server is asked what its transcripts hold (`find`) when some chat
    /// here is not held whole.
    public func search(_ find: String) {
        let f = find.trimmingCharacters(in: .whitespaces)
        guard f != askedFind else { return }
        askedFind = f
        if !f.isEmpty && chats.contains(where: { !$0.whole || $0.earlier > 0 }) {
            say(record("find", f))
        }
    }

    /// The store's note was read: no window shows it again (`store\tseen`).
    public func closeNote() {
        note = ""
        say("store\tseen")
    }

    /// Applies one line from the server: a chat id, a tab, then a record.
    public func receive(_ line: String) {
        let f = fields(line, 2)
        guard f.count == 2 else { return }
        if f[0] == "models" {
            let list = parseModels(f[1])
            if !list.isEmpty { models = list }
            agentStates = parseAgentStates(f[1])
            return
        }
        if f[0] == "store" {
            if let n = decodeAll(f[1]).first { note = n }
            return
        }
        if f[0] == "keys" {
            keys = parseKeys(f[1])
            return
        }
        if f[0] == "given" {
            let p = decodeAll(f[1]), all = Kept.machines
            if p.count == 5 { say(records("took", [p[0], p[2]])) }
            if let by = all.first(where: { $0.address == machine.id }), let out = takeGiven(f[1], by: by, kept: all, known: { KnownHosts().known($0) }, store: DeviceStore()) { given?(out) }
            return
        }
        if f[0] == "limits" {
            if let l = Limits(parts: decodeAll(f[1])) {
                limits.removeAll { $0.agent == l.agent && $0.via == l.via }
                limits.append(l)
            }
            return
        }
        if f[0] == "accounts" {
            accounts = Account.list(decodeAll(f[1]))
            return
        }
        // The server's answer to an edit: `<id>\tscheduled`, or `<id>\trefused\t"<why>"`.
        if f[1] == "scheduled" { refused[f[0]] = nil; return }
        if f[1].hasPrefix("refused\t") {
            refused[f[0]] = decodeAll(String(f[1].dropFirst(8))).first ?? ""
            return
        }
        if f[0] == "lines" {
            let parts = decodeAll(f[1])
            guard let first = parts.first else { return }
            linesFor = first
            hitLines = [:]
            for k in stride(from: 1, to: parts.count - 1, by: 2) { hitLines[parts[k]] = parts[k + 1] }
            return
        }
        if f[0] == "found" {
            let parts = decodeAll(f[1])
            guard let first = parts.first else { return }
            hitsFor = first
            hits = Array(parts.dropFirst())
            return
        }
        // A chat of another folder.
        if f[0] == "brief" {
            let parts = decodeAll(f[1])
            if let b = Brief(parts) {
                elsewhere.removeAll { $0.id == b.id }
                if b.state != "idle" { elsewhere.append(b) }
            }
            return
        }
        // A message's echo (`take_echo`): the oldest it repeats got there, those after it stand past it.
        let mid = f[1].hasPrefix("queued\t")
        if !replaying, !opening.contains(f[0]), mid || f[1].hasPrefix("user\t"), let text = decodeAll(fields(f[1], 2)[1]).first {
            if let k = unsure.firstIndex(where: { $0.chat == f[0] && !$0.doubt && $0.sent(text) }) { unsure.remove(at: k) }
            let at = (chat(f[0])?.spot ?? Spot()).next(mid)
            for i in unsure.indices where unsure[i].chat == f[0] && !unsure[i].doubt { unsure[i].after = at }
            if !kept.isEmpty { keepUnsent() }
        }
        let now = Date()
        if let i = chats.firstIndex(where: { $0.id == f[0] }) {
            if paged(i, f[1]) { return }
            let was = chats[i].busy
            let gone = chats[i].gone.count
            chats[i].apply(record: f[1])
            if chats[i].gone.count > gone, let t = taking, t.chat == f[0], let q = chats[i].gone.last, q.text == t.text {
                taking = nil
                gaveBack?(f[0], q)
            }
            // A log being replayed or opened says when it was active with its `at` line
            // (`App.receive_chat` in machines/server_lines.blood); what a working agent streams is not activity.
            let quiet = replaying || opening.contains(f[0])
            if lively(f[1]) && !(f[1].hasPrefix("claude\t") && chats[i].busy) && !quiet {
                if chats[i].started == nil { chats[i].started = now }
                chats[i].active = now
            }
            chats[i].stamp(now)
            if !quiet {
                if f[1].hasPrefix("user\t") || f[1].hasPrefix("queued\t") { turns[f[0]]?.heard = true }
                ended(chats[i])
            }
            if was && !chats[i].busy && !quiet { finished?(chats[i]) }
            return
        }
        var c = Chat(id: f[0], cwd: path)
        c.machine = machine.id
        c.apply(record: f[1])
        if lively(f[1]) && !replaying { c.active = now }
        chats.append(c)
    }

    /// The records of a chat's log as it opens (`open` .. `shown`) and of its earlier turns
    /// (`page`, `before` .. `paged`), as `App.receive_chat` takes them; false for any other.
    func paged(_ i: Int, _ rec: String) -> Bool {
        let id = chats[i].id
        let f = fields(rec, 2)
        let rest = f.count == 2 ? f[1] : ""
        switch f[0] {
        case "open":
            chats[i] = chats[i].restart()
            opening.insert(id)
            turns[id]?.after = nil
        case "earlier":
            chats[i].begins(at: firstNumber(rest))
        case "list" where opening.contains(id):
            // The chat as a whole after its last turns: its meter and states, keeping them.
            let (items, queue) = (chats[i].items, chats[i].queue)
            chats[i].apply(record: rec)
            chats[i].items = items
            chats[i].queue = queue
        case "page":
            pageIn = Chat(id: id, cwd: chats[i].cwd)
        case "before":
            pageIn?.apply(record: rest)
        case "paged":
            let before = pageIn?.items ?? []
            pageIn = nil
            paging = ""
            chats[i].prepend(before, first: firstNumber(rest))
        case "shown":
            chats[i].whole = true
            opening.remove(id)
            if unsure.contains(where: { $0.chat == id && $0.doubt }) {
                sendAgain(id)
                caughtUp()
            }
            flush()
        default:
            return false
        }
        return true
    }

    // MARK: What the person does

    /// Takes what is sent instead of a server (the demo).
    public var offline: ((_ id: String, _ text: String) -> Void)?

    /// Sends `text` (and the images at `images`) in chat `id`, made in `cwd` when new. While a
    /// turn runs it goes at once too: the agent takes it in at its next step.
    public func send(_ id: String, cwd: String? = nil, text: String, images: [String] = [], pick: String = "") {
        guard !text.isEmpty || !images.isEmpty else { return }
        defer { offline?(id, text) }
        let place = cwd ?? chat(id)?.cwd ?? path
        if chat(id) == nil {
            var c = Chat(id: id, cwd: place)
            // Its server says it once it has it; till then it is of the folder it was picked in.
            c.repo = place == path || place.hasPrefix(path + worktrees) ? "" : path
            c.machine = machine.id
            chats.append(c)
        }
        if let i = chats.firstIndex(where: { $0.id == id }), chats[i].blank {
            // A new bot is made first, its name and face; what the person wants of it is its message.
            if chats[i].isBot {
                let name = chats[i].bot.trimmingCharacters(in: .whitespacesAndNewlines)
                outbox.append(records("bot\t\(id)\t\(place)", [name.isEmpty ? spriteName(chats[i].seed) : name, "\(chats[i].seed)"]) + "\n")
                // Its folders past the first, as the Mac sends them once it is made.
                if !chats[i].folders.isEmpty { outbox.append(records("folders\t\(id)", chats[i].places) + "\n") }
            }
            if !pick.isEmpty {
                chats[i].pick = pick
                outbox.append(records("pick\t\(id)\t\(place)", [pick]) + "\n")
            }
            let who = nextAccount(chats[i].agent)
            if !who.isEmpty {
                chats[i].account = who
                outbox.append(records("account\t\(id)\t\(place)", [who]) + "\n")
            }
        }
        if let c = chat(id) { sent(c, images: images.count) }
        outbox.append(records("send\t\(id)\t\(place)", [text] + images) + "\n")
        // With no link it has not gone, and nothing works on it: it shows as not sent (`showUnsent`).
        if state == .joined, let i = chats.firstIndex(where: { $0.id == id }) {
            if !chats[i].busy { chats[i].waiting = true }
            chats[i].busy = true
            if chats[i].since == nil { chats[i].since = Date() }
        }
        flush()
    }

    /// Asks the server for a copy of chat `id` without its last `after` messages, in `place`, and
    /// returns its id: its transcript comes in as it opens (`App.fork_with`).
    public func fork(_ id: String, after: Int, place: String) -> String? {
        guard let old = chat(id) else { return nil }
        let new = newID()
        var c = Chat(id: new, cwd: place)
        c.repo = place == old.cwd ? old.repo : ""
        c.machine = machine.id
        c.pick = old.pick
        c.origin = old.id
        c.originTitle = old.title
        c.whole = false
        c.size = 1
        c.asked = true
        c.active = Date()
        chats.append(c)
        outbox.append(records("fork\t\(new)\t\(place)", [old.id, "\(after)"]) + "\n")
        flush()
        return new
    }

    public func interrupt(_ id: String) {
        guard let i = chats.firstIndex(where: { $0.id == id }), chats[i].busy, !chats[i].stopping else { return }
        chats[i].stopping = true
        track(.turnStop, props(chats[i]))
        if sayThrough("stop\t\(id)", id) { chats[i].fail("Not reached: it may still work on \(machine.name).", "") }
    }

    /// Whether chat `id` can go on with the turn the person stopped (`App.can_resume`).
    public func canResume(_ id: String) -> Bool {
        guard state == .joined, let c = chat(id) else { return false }
        return c.paused > 0 && !machine.gone.contains(c.cwd)
    }

    /// Continue: its server goes on with that turn. Not within half a second of its end: that tap was Stop's,
    /// which stood in the same place.
    public func resume(_ id: String) {
        guard canResume(id), let c = chat(id), c.rested.map({ Date().timeIntervalSince($0) >= 0.5 }) ?? true else { return }
        track(.turnContinue, props(c))
        say("resume\t\(id)")
    }

    /// After a turn that failed (`App.retry`): one the server's end cut or whose agent was missing goes on, a message its agent may not
    /// have read is that one, and else the last is sent again.
    public func again(_ id: String) {
        guard let c = chat(id), !c.busy, c.unsent.isEmpty else { return }
        if let l = c.items.last, l.stop == Stop.cut.rawValue || l.kind == .error && agentMissing(l.text) { return say("resume\t\(id)") }
        if let k = c.queue.firstIndex(where: { $0.lot == .doubt }) { return interrupt(id, k) }
        if let it = c.lastSent { send(id, text: it.text, images: it.images) }
    }

    /// Whether queued message `k` of chat `id` is still Final's to put in at once or give back (`App.can_unqueue`).
    public func canUnqueue(_ id: String, _ k: Int) -> Bool {
        guard state == .joined, let c = chat(id), c.queue.indices.contains(k) else { return false }
        return c.queue[k].lot != .given
    }

    /// Interrupt beside queued message `k`: it is read now, the running step stopped for it, and the others wait on.
    public func interrupt(_ id: String, _ k: Int) {
        guard canUnqueue(id, k), let c = chat(id), !c.queue[k].now else { return }
        track(.queueInterrupt, props(c))
        say(records("now\t\(id)\t\(k)", [c.queue[k].text]))
    }

    /// Takes queued message `k` back, into the draft with `edit`, else for good.
    public func unqueue(_ id: String, _ k: Int, edit: Bool) {
        guard canUnqueue(id, k), let c = chat(id) else { return }
        track(edit ? .queueEdit : .queueRemove, props(c))
        taking = edit ? (id, c.queue[k].text) : nil
        say(records("unqueue\t\(id)\t\(k)", [c.queue[k].text]))
    }

    /// Whether chat `id` can be compacted now, because the person asks (`App.can_compact`).
    public func canCompact(_ id: String) -> Bool {
        guard let c = chat(id) else { return false }
        return !c.busy && !c.archived && c.hold == nil && c.meter.context > 0
    }

    /// Compact Now: the server asks the model for a hand-over and begins a new session with it.
    public func compact(_ id: String) { if canCompact(id) { say("compact\t\(id)") } }

    public func rename(_ id: String, _ name: String) {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let i = chats.firstIndex(where: { $0.id == id }), t != chats[i].title else { return }
        track(.chatRename, Usage.Props(outcome: .ok))
        // A bot's name is its `bot` record's.
        if chats[i].isBot {
            chats[i].bot = t
            say(records("bot\t\(id)\t\(chats[i].cwd)", [t, "\(chats[i].seed)"]))
            return
        }
        chats[i].name = fitTitle(t)
        sayThrough(record("rename\t\(id)", t), id)
    }

    public func archive(_ id: String) { putAway(id, true) }
    public func unarchive(_ id: String) { putAway(id, false) }

    private func putAway(_ id: String, _ away: Bool) {
        guard let i = chats.firstIndex(where: { $0.id == id }) else { return }
        chats[i].archived = away
        track(away ? .chatArchive : .chatUnarchive, Usage.Props(bot: chats[i].isBot))
        sayThrough((away ? "archive\t" : "unarchive\t") + id, id)
    }

    /// Picks the model of a started chat: the next message sets it first. Another agent's is a bot's
    /// next turn's (`App.set_pick`).
    public func pick(_ id: String, _ pick: String) {
        guard let i = chats.firstIndex(where: { $0.id == id }), chats[i].next.isEmpty ? chats[i].pick != pick : chats[i].next != pick else { return }
        if Agent.of(pick) != chats[i].agent { chats[i].next = pick } else { chats[i].next = ""; chats[i].pick = pick }
        var c = chats[i]
        c.pick = pick
        track(.modelPick, props(c))
        say(records("pick\t\(id)\t\(chats[i].cwd)", [pick]))
    }

    /// The person looked at chat `id`: an end of a turn unseen there is seen, and the server told
    /// (`read`), so every window agrees.
    public func seen(_ id: String) {
        guard let i = chats.firstIndex(where: { $0.id == id }), chats[i].unread else { return }
        chats[i].unread = false
        sayThrough("read\t\(id)", id)
    }

    /// How agent `a`'s list stands here (`App.agent_state`): "asking" until the server says.
    public func agentState(_ a: Agent) -> String {
        let i = Agent.allCases.firstIndex(of: a) ?? 0
        return i < agentStates.count ? agentStates[i] : "asking"
    }

    /// The model a new chat or bot here starts with (`defaultPick`).
    public var defaultModel: String { defaultPick(chats: chats, last: Kept.lastModel, models: models, states: agentStates) }

    /// Whether agent `a` is known not to run on this machine (`cannotRun`).
    public func cannotRun(_ a: Agent) -> Bool { FinalKit.cannotRun(a, chats: chats, states: agentStates) }

    /// Has the server ask the agents that list no models again (`models`): with `retry` as Retry
    /// does, else as the model list opens, while one is missing, signed out or failed, at most
    /// every 30 seconds (`REASK_EVERY`), so one installed or signed in since shows.
    public func askModels(_ id: String, retry: Bool = false) {
        if !retry {
            guard Agent.allCases.contains(where: { ["missing", "signedout", "failed", "silent"].contains(agentState($0)) }) else { return }
            if let at = modelsAsked, Date().timeIntervalSince(at) <= 30 { return }
        }
        modelsAsked = Date()
        say("models\t\(id)" + (retry ? "\tretry" : ""))
    }

    /// The models a chat may pick: once it has started, only its own agent's, but a bot any.
    public func choices(for chat: Chat?) -> [Model] {
        guard let c = chat, !c.isBot, !c.items.isEmpty else { return models }
        return models.filter { $0.agent == c.agent }
    }
}
