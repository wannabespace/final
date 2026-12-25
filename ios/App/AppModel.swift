import SwiftUI
import UserNotifications
import FinalKit

/// Where the navigation stack is: a machine, a project on it, a chat in that project.
enum Route: Hashable {
    case machine(String)
    case project(String)
    case chat(String, String)
}

/// The app's state: the machines used before, the projects open on them (each with its link to
/// that machine's server), and being away (notifications, the badge).
@MainActor @Observable
final class AppModel {
    var kept: [Kept.Machine] = Kept.machines
    var machines: [String: Machine] = [:]
    var projects: [String: Project] = [:]
    var path: [Route] = []
    /// What a chat not yet started will be made with: its model and its place, by "<project>#<chat>".
    var picks: [String: String] = [:]
    var places: [String: String] = [:]
    /// Whether the app is in front, so a turn ending in the chat on screen notifies nobody.
    var active = true
    /// The first launch's set piece is playing (once per install).
    var hello = !UserDefaults.standard.bool(forKey: "seen.hello")
    /// A Mac's pairing code, opened from the Camera.
    var pairing: PairLink?

    func machine(_ address: String) -> Machine {
        let r = Remote(address: address) ?? Remote(host: address)
        let key = r.machine.address
        if let m = machines[key] { return m }
        let provider = kept.first { $0.address == key }?.provider ?? (r.bare.hasSuffix(".ts.net") ? .tailscale : .ssh)
        let m = Machine(remote: r, provider: provider)
        machines[key] = m
        return m
    }

    /// The project at `address`, its link started.
    func project(_ address: String) -> Project {
        if let p = projects[address] { return p }
        let r = Remote(address: address) ?? Remote(host: address)
        let p = Project(machine: machine(r.machine.address), path: r.path)
        p.finished = { [weak self, weak p] chat in
            guard let self, let p else { return }
            self.finished(chat, in: p)
        }
        projects[address] = p
        p.start()
        remember(project: address)
        return p
    }

    /// Adds a machine as typed; nil when it cannot be one.
    @discardableResult
    func add(_ typed: String, provider: Provider) -> String? {
        let t = Typed(typed.trimmingCharacters(in: .whitespacesAndNewlines))
        guard let r = Remote(address: t.place) else { return nil }
        let key = r.machine.address
        if !kept.contains(where: { $0.address == key }) {
            kept.insert(Kept.Machine(address: key, provider: provider), at: 0)
            Kept.machines = kept
        }
        if !r.path.isEmpty { remember(project: r.address) }
        return key
    }

    func forget(_ address: String) {
        Kept.forget(address)
        kept = Kept.machines
        for (k, p) in projects where p.machine.id == address { p.stop(); projects[k] = nil }
        machines[address]?.drop()
        machines[address] = nil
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

    /// What ended unseen in every project open here and in the folders their servers tell of.
    var unread: Int {
        var ids = Set<String>()
        for p in projects.values {
            for c in p.chats where c.unread && !c.archived { ids.insert(c.id) }
            for b in p.elsewhere where b.state != "working" { ids.insert(b.id) }
        }
        return ids.count
    }

    /// What goes on in folder `path` of machine `m`: how many chats work (state 0), else how many
    /// ended unseen (1, or 2 when one failed); from the project when it is open and from what the
    /// machine's other open projects hear of it.
    func news(_ m: Machine, _ path: String) -> (count: Int, state: Int) {
        var working = Set<String>(), ended = Set<String>(), failed = false
        for p in projects.values where p.machine.id == m.id {
            if p.path == path {
                for c in p.chats where !c.archived && c.parent.isEmpty {
                    if c.busy { working.insert(c.id) } else if c.unread { ended.insert(c.id); failed = failed || c.failed }
                }
            }
            for b in p.elsewhere where b.within(path) {
                if b.state == "working" { working.insert(b.id) } else { ended.insert(b.id); failed = failed || b.state == "failed" }
            }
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
        if active && p.watching == chat.id { return }
        // As on the Mac: none for a chat another chat started, or one whose own chats still work.
        if !chat.parent.isEmpty || p.chats.contains(where: { $0.parent == chat.id && $0.busy }) { return }
        let n = UNMutableNotificationContent()
        n.title = chat.title
        n.body = chat.ended
        n.subtitle = p.name
        n.sound = .default
        n.threadIdentifier = p.address
        n.userInfo = ["project": p.address, "chat": chat.id]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "\(p.address)#\(chat.id)#\(chat.meter.turns)", content: n, trigger: nil))
    }

    /// Back in front: links that gave up for a while try again at once.
    func resume() {
        active = true
        for p in projects.values {
            if case .failed(_, false) = p.state { p.retry() }
            // The chat on screen is looked at again.
            if let w = p.watching { p.seen(w) }
        }
        UNUserNotificationCenter.current().setBadgeCount(unread)
    }

    func open(project address: String, chat: String?) {
        guard let r = Remote(address: address) else { return }
        var routes: [Route] = [.machine(r.machine.address), .project(address)]
        if let chat { routes.append(.chat(address, chat)) }
        path = routes
    }
}
