import SwiftUI
import UserNotifications
import BackgroundTasks
import FinalKit

@main
struct FinalApp: App {
    @State private var model = AppModel.shared
    @Environment(\.scenePhase) private var phase
    @UIApplicationDelegateAdaptor(Delegate.self) private var delegate

    init() { if UIDevice.current.userInterfaceIdiom == .pad { thisDevice = "iPad" } }

    var body: some Scene {
        WindowGroup {
            RootView()
                .modifier(Debug.Window())
                .environment(model)
                .onAppear { Debug.launch(model) }
                #if DEBUG
                .task { await Debug.poll(model) }
                #endif
                .onOpenURL { url in
                    if let l = PairLink(url: url) { model.pairing = l } else { Debug.open(url, model) }
                }
                .onChange(of: phase) { _, now in
                    if now == .active { model.resume() } else { model.active = false }
                    if now == .background { Background.hold(); Background.schedule(); Usage.shared.back() }
                }
        }
    }
}

/// Opening a notification goes to its chat.
final class Delegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Background.register()
        // The copies fetched from machines are kept under their most as the app opens, too.
        let dir = Kept.copies
        Task.detached(priority: .background) {
            pruneCopies(dir)
            Kept.dropImages()
            // Where both were kept before 0.1.6.
            try? FileManager.default.removeItem(at: dir.deletingLastPathComponent().appendingPathComponent("images"))
        }
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        guard let project = info["project"] as? String else { return }
        let chat = info["chat"] as? String
        await MainActor.run { AppModel.shared.open(project: project, chat: chat) }
    }
}

/// The time iOS gives an app going to the background: the links stay up that long, so a turn
/// ending a moment after the person leaves still notifies.
@MainActor
enum Background {
    static var task: UIBackgroundTaskIdentifier = .invalid
    /// The background check's identifier (Info.plist's BGTaskSchedulerPermittedIdentifiers).
    static let refresh = "com.wannabespace.final.refresh"

    /// A background check, when iOS grants one (`BGAppRefreshTask`: about 30 seconds, as often as
    /// iOS decides from how the app is used; never after the person swipes the app away, in Low
    /// Power Mode, or with Background App Refresh off): each machine kept is linked again and what
    /// ended unseen rings and counts on the badge. The next is asked for first.
    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: refresh, using: .main) { task in
            MainActor.assumeIsolated {
                schedule()
                Background.log("refresh began")
                let work = Task { @MainActor in
                    await AppModel.shared.catchUp()
                    Background.log("refresh ended")
                    task.setTaskCompleted(success: true)
                }
                task.expirationHandler = { work.cancel(); Background.log("refresh expired") }
            }
        }
    }

    /// Asks for the next background check, at least fifteen minutes on (iOS may give it much later).
    static func schedule() {
        let r = BGAppRefreshTaskRequest(identifier: refresh)
        r.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do { try BGTaskScheduler.shared.submit(r); log("refresh asked") } catch { log("refresh refused: \(error.localizedDescription)") }
    }

    /// When iOS granted each check, kept in Documents/background (DEBUG builds), to measure it.
    static func log(_ s: String) {
        #if DEBUG
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("background")
        let line = "\(ISO8601DateFormatter().string(from: Date()))\t\(s)\n"
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() } else { try? line.write(to: url, atomically: true, encoding: .utf8) }
        #endif
    }

    static func hold() {
        guard task == .invalid else { return }
        task = UIApplication.shared.beginBackgroundTask(withName: "final.links") {
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
    }
}

/// The screen of a level.
struct Screen: View {
    let route: Route
    @Environment(AppModel.self) private var model

    var body: some View {
        switch route {
        case let .machine(a): MachineView(machine: model.machine(a))
        case let .project(a): ChatsView(project: model.project(a))
        case let .chat(a, id): ChatView(project: model.project(a), id: id).id(a + "#" + id)
        case .everywhere: EverywhereView()
        case .machines: MachinesView()
        }
    }
}

/// An iPad's window or an open iPhone Duo: every chat at the left, as the Mac's sidebar, with the machines
/// a level over it, and the chat at the right. Both are read from the one `path` (`AppModel.aside`, `chats`).
struct Columns: View {
    @Environment(AppModel.self) private var model
    @State private var shown = NavigationSplitViewVisibility.all

    var body: some View {
        @Bindable var model = model
        NavigationSplitView(columnVisibility: $shown) {
            NavigationStack(path: $model.aside) {
                Group { if model.kept.isEmpty { MachinesView() } else { EverywhereView(aside: true) } }
                    .navigationDestination(for: Route.self) { Screen(route: $0) }
            }
            .navigationSplitViewColumnWidth(min: 290, ideal: 330, max: 420)
        } detail: {
            NavigationStack(path: Binding(get: { Array(model.chats.dropFirst()) }, set: { over in
                model.path = model.path.filter { !$0.isChat } + model.chats.prefix(1) + over
            })) {
                Group {
                    if let c = model.chats.first { Screen(route: c) } else if model.kept.isEmpty { Ink.body.ignoresSafeArea() } else { NoChat() }
                }
                .navigationDestination(for: Route.self) { Screen(route: $0) }
            }
        }
        .navigationSplitViewStyle(.balanced)
    }
}

/// The right column before a chat is chosen.
struct NoChat: View {
    var body: some View {
        VStack(spacing: 14) {
            Sunrise().frame(width: 260, height: 92)
            Text("Let's build").font(Face.pixelTitle).foregroundStyle(Ink.fg)
            Text("Choose a chat, or start a new one.").font(Face.line).foregroundStyle(Ink.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Ink.body)
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var size

    var body: some View {
        @Bindable var model = model
        ZStack {
            GeometryReader { g in
                let room = size == .regular && g.size.width >= Space.columns
                Group {
                    if model.wide { Columns() } else {
                        NavigationStack(path: $model.path) { MachinesView().navigationDestination(for: Route.self) { Screen(route: $0) } }
                    }
                }
                .onChange(of: room, initial: true) { model.widen(room) }
            }
            .tint(Ink.fg)
            if model.hello { Hello { model.hello = false } }
        }
        .background(Ink.surface)
        .task { model.linkEverywhere() }
        .sheet(isPresented: Binding(get: { model.pairing != nil }, set: { if !$0 { model.pairing = nil } })) {
            if let l = model.pairing { PairSheet(link: l) }
        }
        // Swiped away without an answer is no.
        .sheet(isPresented: Binding(get: { model.asksToShare }, set: { if !$0, model.asksToShare { model.share(false) } })) { ShareUsage() }
    }
}
