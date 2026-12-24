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
        var text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if provider == .tailscale, !text.contains("."), !text.contains("://") {
            // A tailnet device by its MagicDNS name: the user before it stays.
            text = text.contains("@") ? text : text
        }
        let t = Typed(text)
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
        kept.removeAll { $0.address == address }
        Kept.machines = kept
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

    var unread: Int { projects.values.reduce(0) { $0 + $1.chats.filter(\.unread).count } }

    func askToNotify() {
        if UserDefaults.standard.bool(forKey: "quiet") { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// A turn ended: unless the person is looking at that chat, a notification says how.
    private func finished(_ chat: Chat, in p: Project) {
        UNUserNotificationCenter.current().setBadgeCount(unread)
        if active && p.watching == chat.id { return }
        let n = UNMutableNotificationContent()
        n.title = chat.title
        let last = chat.items.last
        n.body = last?.kind == .error ? last!.text : last?.kind == .notice ? "\(last!.text) on \(p.machine.name)" : "Finished on \(p.machine.name)"
        n.subtitle = p.name
        n.sound = .default
        n.threadIdentifier = p.address
        n.userInfo = ["project": p.address, "chat": chat.id]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "\(p.address)#\(chat.id)#\(chat.meter.turns)", content: n, trigger: nil))
    }

    /// Back in front: links that gave up for a while try again at once.
    func resume() {
        active = true
        for p in projects.values { if case .failed(_, false) = p.state { p.retry() } }
        UNUserNotificationCenter.current().setBadgeCount(unread)
    }

    func open(project address: String, chat: String?) {
        guard let r = Remote(address: address) else { return }
        var routes: [Route] = [.machine(r.machine.address), .project(address)]
        if let chat { routes.append(.chat(address, chat)) }
        path = routes
    }
}
