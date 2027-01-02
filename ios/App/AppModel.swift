import SwiftUI
import UserNotifications
import FinalKit

/// Where the navigation stack is: a machine, a project on it, a chat in that project.
enum Route: Hashable, Codable {
    case machine(String)
    case project(String)
    case chat(String, String)
    /// Every chat of every machine kept, each saying where it is from.
    case everywhere
    /// The machines, as a level of the left column where there are two (never in `path`).
    case machines

    var isChat: Bool { if case .chat = self { true } else { false } }

    /// The machine it is on.
    var machine: String? {
        switch self {
        case let .machine(a): a
        case let .project(a), let .chat(a, _): Remote(address: a)?.machine.address
        case .everywhere, .machines: nil
        }
    }
}

/// The app's state: the machines used before, the projects open on them (each with its link to
/// that machine's server), and being away (notifications, the badge).
@MainActor @Observable
final class AppModel {
    /// The one model: the scene's, and the background check's when iOS starts the app for one.
    static let shared = AppModel()
    var kept: [Kept.Machine] = Kept.machines
    var machines: [String: Machine] = [:]
    var projects: [String: Project] = [:]
    /// Each machine kept's every chat, as rows: one `lazy` link of `*` a machine, at most
    /// `TIES_MAX` as on the Mac.
    var everywhere: [String: Project] = [:]
    /// Where the person was when the app last ran (`path` in the defaults), up to the first screen
    /// whose machine is no longer kept (a chat that is gone goes back itself once its rows are in);
    /// with none kept yet, the one machine kept and its one project.
    var path: [Route] = {
        let kept = Kept.machines
        guard let d = UserDefaults.standard.data(forKey: "path"), let saved = try? JSONDecoder().decode([Route].self, from: d) else {
            guard kept.count == 1, let m = kept.first, m.address != Demo.address else { return [] }
            return [.machine(m.address)] + (m.projects.count == 1 ? [.project(m.remote.at(m.projects[0]))] : [])
        }
        return Array(saved.prefix { r in r.machine.map { a in a != Demo.address && kept.contains { $0.address == a } } ?? true })
    }() {
        didSet { if let d = try? JSONEncoder().encode(path) { UserDefaults.standard.set(d, forKey: "path") } }
    }
    /// Whether there is room for two columns (an iPad, an iPhone Duo open), set by `RootView`: the chats of
    /// `path` are the right one's, and the left one is All Chats, or the rest of `path` while `browsing`.
    private(set) var wide = false
    /// The left column is at the machines and not at All Chats.
    var browsing = false
    var chats: [Route] { path.filter(\.isChat) }
    private var levels: [Route] { path.filter { !$0.isChat && $0 != .everywhere } }

    /// The levels over All Chats in the left column.
    var aside: [Route] {
        get { browsing ? [.machines] + levels : [] }
        set {
            browsing = !newValue.isEmpty
            path = newValue.filter { !$0.isChat && $0 != .machines } + (newValue.last { $0.isChat }.map { [$0] } ?? chats)
        }
    }

    /// Between one column and two, as a window is sized or an iPhone Duo opens: the chat on screen stays. In
    /// one column, what is under it is its own folder.
    func widen(_ on: Bool) {
        guard on != wide else { return }
        wide = on
        browsing = false
        if !on, case let .chat(a, _)? = chats.first, let r = Remote(address: a) { path = [.machine(r.machine.address), .project(a)] + chats }
    }

    /// Opens what a list names: a chat in place of the one on screen, a level over the list.
    func go(_ r: Route) {
        if r.isChat { path = path.filter { !$0.isChat } + [r] } else { path = wide ? levels + [r] + chats : path + [r] }
    }

    /// Shows a machine just added, in the left column where there are two.
    func visit(_ address: String) {
        browsing = wide
        path = [.machine(address)] + (wide ? chats : [])
    }

    /// Whether chat `id` of machine `m` is open beside the list, or one that it started.
    func beside(_ m: String, _ id: String) -> Bool {
        wide && chats.contains { r in
            guard case let .chat(_, c) = r, r.machine == m else { return false }
            return c == id || everywhere[m]?.chat(c)?.parent == id
        }
    }

    /// What a chat not yet started will be made with: its model and its place, by "<project>#<chat>".
    var picks: [String: String] = [:]
    var places: [String: String] = [:]
    /// Whether the app is in front, so a turn ending in the chat on screen notifies nobody.
    var active = true
    /// The first launch's set piece is playing (once per install).
    var hello = !UserDefaults.standard.bool(forKey: "seen.hello")
    /// Whether the person shares how they use Final (Usage.swift): nil until they said. Asked once,
    /// when this build can send and the first launch's set piece is over.
    private(set) var sharing = AppModel.beginUsage()
    var asksToShare: Bool { Usage.shared.available && sharing == nil && !hello && pairing == nil }

    func share(_ yes: Bool) {
        Usage.shared.share(yes, dark: Self.dark, still: UIAccessibility.isReduceMotionEnabled)
        sharing = Usage.shared.agreed
    }

    private static var dark: Bool { UITraitCollection.current.userInterfaceStyle == .dark }

    /// Where events go: usage/posthog.blood's project; a debug build only to a listener on this device
    /// that its launch arguments name (`-usagekey`, `-usagehost`), so none reaches the project.
    private static func beginUsage() -> Bool? {
        #if DEBUG
        let d = UserDefaults.standard, host = d.string(forKey: "usagehost") ?? ""
        let to = (d.string(forKey: "usagekey") ?? "", Usage.local(host) ? host : "")
        #else
        let to = (Posthog.key, Posthog.host)
        #endif
        let app = Bundle.main.infoDictionary, os = ProcessInfo.processInfo.operatingSystemVersion
        Usage.shared.begin(key: to.0, host: to.1, version: app?["CFBundleShortVersionString"] as? String ?? "", build: Int(app?["CFBundleVersion"] as? String ?? "") ?? 0,
                           os: (os.majorVersion, os.minorVersion), language: Locale(identifier: Locale.preferredLanguages.first ?? "").language.languageCode?.identifier ?? "")
        return Usage.shared.agreed
    }

    /// A Mac's pairing code, opened from the Camera.
    var pairing: PairLink?

    func machine(_ address: String) -> Machine {
        let r = Remote(address: address) ?? Remote(host: address)
        let key = r.machine.address
        if let m = machines[key] { return m }
        let k = kept.first { $0.address == key }
        let provider = k?.provider ?? (r.bare.hasSuffix(".ts.net") ? .tailscale : .ssh)
        let m = Machine(remote: r, provider: provider, name: k?.name, door: k?.through.map { machine($0) })
        machines[key] = m
        return m
    }

    /// The project at `address`, its link started.
    func project(_ address: String) -> Project {
        if let p = projects[address] { return p }
        let r = Remote(address: address) ?? Remote(host: address)
        let p = linked(Project(machine: machine(r.machine.address), path: r.path, store: Kept.unsent(address)))
        projects[address] = p
        Usage.shared.projectOpen(p.machine.provider)
        remember(project: address)
        return p
    }

    /// A project whose turns that end ring, its link started.
    private func linked(_ p: Project) -> Project {
        p.given = { [weak self] out in
            guard let self else { return }
            switch out {
            case .added: self.kept = Kept.machines; self.linkEverywhere()
            case let .gone(address): self.forget(address)
            }
        }
        p.through = { [weak self] id in self.flatMap { m in (Array(m.projects.values) + Array(m.everywhere.values)).first { $0.passes(id) } } }
        p.linkedTo = { [weak self] at in self.flatMap { m in (Array(m.everywhere.values) + Array(m.projects.values)).first { $0.machine.id == at && $0.state == .joined }?.machine } }
        p.finished = { [weak self, weak p] chat in
            guard let self, let p else { return }
            if !chat.full { return self.finished(chat, in: p) }
            // A full context's turn goes on in a new session, unless it stays as it is.
            Task { [weak self, weak p] in
                try? await Task.sleep(for: .seconds(5))
                guard let self, let p, let now = p.chats.first(where: { $0.id == chat.id }), now.full else { return }
                self.finished(now, in: p)
            }
        }
        p.start()
        return p
    }

    /// Adds a machine as typed; nil when it cannot be one.
    @discardableResult
    func add(_ typed: String) -> String? {
        let t = Typed(typed.trimmingCharacters(in: .whitespacesAndNewlines))
        guard let r = Remote(address: t.place) else { return nil }
        let key = r.machine.address
        if !kept.contains(where: { $0.address == key }) {
            let provider = machine(key).provider
            kept.insert(Kept.Machine(address: key, provider: provider), at: 0)
            Kept.machines = kept
            Usage.shared.machineAdd(provider)
        }
        if !r.path.isEmpty { remember(project: r.address) }
        linkEverywhere()
        return key
    }

    /// Links each machine kept that has no link of its every chat yet (the demo's has its own).
    func linkEverywhere() {
        Kept.deviceName = UIDevice.current.name
        Kept.version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        // A link keeps a Boat sandbox running, which bills: one is linked only as it is opened.
        for m in kept.prefix(8) where everywhere[m.address] == nil && m.address != Demo.address && m.remote.via != "boat" {
            everywhere[m.address] = linked(Project(machine: machine(m.address), path: "*"))
        }
        // A folder with a message the last run could not send is linked too, so it goes with no one opening it.
        for place in Kept.unsentPlaces() where projects[place] == nil {
            guard let r = Remote(address: place), r.via != "boat", kept.contains(where: { $0.address == r.machine.address }) else { continue }
            _ = project(place)
        }
    }

    /// What works and what ended unseen across every machine linked.
    var everywhereNews: (working: Int, ended: Int, failed: Bool) {
        var w = 0, e = 0, f = false
        for p in everywhere.values {
            for c in p.chats where !c.archived && c.parent.isEmpty {
                if c.busy { w += 1 } else if c.unread { e += 1; f = f || c.failed }
            }
        }
        return (w, e, f)
    }

    /// What Final keeps on each machine, as its last `Script.storage` said, and
    /// when each was asked: as its screen or the machine list opens, at most every
    /// `storageEvery`. Only said, never cleared from here.
    var disks: [String: Disk] = [:]
    @ObservationIgnored private var measured: [String: Date] = [:]

    func measure(_ m: Machine) async {
        guard m.id != Demo.address else { return }
        if let at = measured[m.id], Date().timeIntervalSince(at) < storageEvery { return }
        measured[m.id] = Date()
        // Its own task: a screen that goes before the walk ends does not cut it short.
        let out = await Task { try? await m.run(Script.storage) }.value
        let d = readDisk(out ?? "")
        if d.whole { disks[m.id] = d } else if out == nil || d.said { measured[m.id] = nil } else { disks[m.id] = nil }
    }

    /// Measures every machine kept (the first eight, as they are linked) at once.
    func measureAll() async {
        let ms = kept.prefix(8).filter { $0.remote.via != "boat" }.map { machine($0.address) }
        await withTaskGroup(of: Void.self) { g in for m in ms { g.addTask { await self.measure(m) } } }
    }

    func forget(_ address: String) {
        if address != Demo.address, let m = kept.first(where: { $0.address == address }) { Usage.shared.machineForget(m.provider) }
        path.removeAll { $0.machine == address }
        Kept.forget(address)
        kept = Kept.machines
        for (k, p) in projects where p.machine.id == address { p.stop(); projects[k] = nil }
        for place in Kept.unsentPlaces() where Remote(address: place)?.machine.address == address { try? FileManager.default.removeItem(at: Kept.unsent(place)) }
        everywhere[address]?.stop()
        everywhere[address] = nil
        machines[address]?.drop()
        machines[address] = nil
        let dir = Kept.copies
        Task.detached { forgetCopies(dir, of: address) }
    }

    func remember(project address: String) {
        guard let r = Remote(address: address), !r.path.isEmpty else { return }
        let key = r.machine.address
        if let i = kept.firstIndex(where: { $0.address == key }) {
            var m = kept[i]
            m.projects.removeAll { $0 == r.path }
            m.projects.insert(r.path, at: 0)
            kept[i] = m
        } else {
            kept.insert(Kept.Machine(address: key, provider: .ssh, projects: [r.path]), at: 0)
        }
        Kept.machines = kept
    }

    // MARK: Being away

    /// What ended unseen in every project open here and in the folders their servers tell of
    /// (`App.unseen`): a bot's agents are not counted, their bot hears of each as it ends.
    var unread: Int {
        var ids = Set<String>()
        for p in Array(projects.values) + Array(everywhere.values) {
            for c in p.chats where c.unread && !c.archived && (c.isBot || p.plain(c)) { ids.insert(p.machine.id + "#" + c.id) }
            for b in p.elsewhere where b.state != "working" { ids.insert(p.machine.id + "#" + b.id) }
        }
        return ids.count
    }

    /// What goes on in folder `path` of machine `m`: how many chats work (state 0), else how many
    /// ended unseen (1, or 2 when one failed); from the project when it is open and from what the
    /// machine's other open projects hear of it.
    func news(_ m: Machine, _ path: String) -> (count: Int, state: Int) {
        var working = Set<String>(), ended = Set<String>(), failed = false
        let open = projects.values.filter { $0.machine.id == m.id }
        let chats = open.filter { $0.path == path }.flatMap(\.chats) + (everywhere[m.id]?.chats ?? []).filter { $0.home == path }
        for c in chats where !c.archived && c.parent.isEmpty {
            if c.busy { working.insert(c.id) } else if c.unread { ended.insert(c.id); failed = failed || c.failed }
        }
        for b in open.flatMap(\.elsewhere) where b.within(path) {
            if b.state == "working" { working.insert(b.id) } else { ended.insert(b.id); failed = failed || b.state == "failed" }
        }
        if !working.isEmpty { return (working.count, 0) }
        return (ended.count, ended.isEmpty ? 3 : failed ? 2 : 1)
    }

    func askToNotify() {
        if UserDefaults.standard.bool(forKey: "quiet") { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// A turn ended: unless the person is looking at that chat, a notification says how.
    private func finished(_ chat: Chat, in p: Project) {
        UNUserNotificationCenter.current().setBadgeCount(unread)
        if active && projects.values.contains(where: { $0.machine.id == p.machine.id && $0.watching == chat.id }) { return }
        ring(chat, in: p)
    }

    /// The banner for a turn that ended in chat `chat`: by the folder it started in, and once
    /// for that turn whichever link heard of it (the folder's, the machine's every-chat one, or a
    /// background check), so none rings twice. A chat that ends asking says its question.
    private func ring(_ chat: Chat, in p: Project) {
        // As on the Mac: none for a chat another chat started, or one whose own chats still work,
        // unless one of them asks and its agent left it to the person.
        if !chat.parent.isEmpty || p.kidWaiting(chat) == nil && p.chats.contains(where: { $0.parent == chat.id && $0.busy }) { return }
        let place = p.machine.remote.at(chat.home)
        let id = "\(place)#\(chat.id)#\(chat.meter.turns)"
        guard !Rung.has(id) else { return }
        Rung.add(id)
        let n = UNMutableNotificationContent()
        n.title = chat.title
        let asks = p.asksNow(chat)
        n.body = asks.isEmpty ? chat.ended : asks
        n.subtitle = (asks.isEmpty ? "" : "Needs you · ") + (chat.home as NSString).lastPathComponent
        n.sound = .default
        n.threadIdentifier = place
        n.userInfo = ["project": place, "chat": chat.id]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: n, trigger: nil)) { e in
            Task { @MainActor in Background.log(e.map { "ring refused \(id): \($0.localizedDescription)" } ?? "rang \(id)") }
        }
    }

    /// What a background check does (`BGAppRefreshTask`, as often as iOS grants one): every
    /// machine kept is linked again, and once its rows are in (or `within` runs out), each chat
    /// that ended unseen and has not rung yet rings, and the badge counts them.
    func catchUp(within: Duration = .seconds(25)) async {
        linkEverywhere()
        let links = everywhere.values.filter { $0.machine.id != Demo.address }
        for p in links { p.lookAgain() }
        let until = ContinuousClock.now + within
        while ContinuousClock.now < until, links.contains(where: { !$0.looked }) {
            try? await Task.sleep(for: .milliseconds(250))
        }
        for p in everywhere.values { for c in p.chats where c.unread && !c.archived && !c.busy { ring(c, in: p) } }
        try? await UNUserNotificationCenter.current().setBadgeCount(unread)
    }

    /// Back in front: links that gave up for a while try again at once.
    func resume() {
        active = true
        Usage.shared.front(dark: Self.dark, still: UIAccessibility.isReduceMotionEnabled)
        for p in everywhere.values { if case .failed(_, false) = p.state { p.retry() } }
        for p in projects.values {
            if case .failed(_, false) = p.state { p.retry() }
            // The chat on screen is looked at again.
            if let w = p.watching { p.seen(w) }
        }
        UNUserNotificationCenter.current().setBadgeCount(unread)
    }

    /// A chat or a bot not started yet goes to folder `address`, of this machine or another
    /// (`App.place_new`, `bot_folder`): what was typed for it goes along, and it opens there, on
    /// that machine's link and with its models.
    func move(_ from: Project, _ id: String, to address: String) {
        let c = from.chat(id)
        if let c, !c.blank { return }
        let p = project(address)
        let nid: String
        if let c, c.isBot {
            nid = p.newBot(c.seed)
            p.nameBot(nid, c.bot)
            from.chats.removeAll { $0.id == id }
        } else {
            nid = p.newID()
        }
        p.moved(nid)
        let was = from.address + "#" + id
        Kept.setDraft(address + "#" + nid, Kept.draft(was))
        Kept.setDraft(was, Kept.Draft())
        places[was] = nil
        open(project: address, chat: nid)
    }

    /// Picks a model for chat `id` as the model list does: a started chat's own, else what it
    /// will be made with.
    func choose(_ pick: String, for id: String, in p: Project) {
        if p.chat(id)?.items.isEmpty == false { p.pick(id, pick) } else { picks[p.address + "#" + id] = pick; p.picked(pick, for: id) }
        Kept.use(pick)
    }

    func open(project address: String, chat: String?) {
        guard let r = Remote(address: address) else { return }
        var routes: [Route] = [.machine(r.machine.address), .project(address)]
        if let chat { routes.append(.chat(address, chat)) }
        path = routes
    }
}

/// The banners already rung, by "<place>#<chat>#<turns>", kept across launches (the newest
/// `most`), so a turn rings once whichever way the app heard of it.
enum Rung {
    static let most = 400
    static func has(_ id: String) -> Bool { (UserDefaults.standard.stringArray(forKey: "rung") ?? []).contains(id) }
    static func add(_ id: String) {
        var all = UserDefaults.standard.stringArray(forKey: "rung") ?? []
        all.append(id)
        UserDefaults.standard.set(Array(all.suffix(most)), forKey: "rung")
    }
}
