import SwiftUI
import UserNotifications
import FinalKit

@main
struct FinalApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var phase
    @UIApplicationDelegateAdaptor(Delegate.self) private var delegate

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .onAppear {
                    delegate.model = model
                    Debug.launch(model)
                }
                #if DEBUG
                .task { await Debug.poll(model) }
                #endif
                .onOpenURL { url in
                    if let l = PairLink(url: url) { model.pairing = l } else { Debug.open(url, model) }
                }
                .onChange(of: phase) { _, now in
                    if now == .active { model.resume() } else { model.active = false }
                    if now == .background { Background.hold() }
                }
        }
    }
}

/// Opening a notification goes to its chat.
final class Delegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    @MainActor var model: AppModel?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        guard let project = info["project"] as? String else { return }
        let chat = info["chat"] as? String
        await MainActor.run { model?.open(project: project, chat: chat) }
    }
}

/// The time iOS gives an app going to the background: the links stay up that long, so a turn
/// ending a moment after the person leaves still notifies.
@MainActor
enum Background {
    static var task: UIBackgroundTaskIdentifier = .invalid
    static func hold() {
        guard task == .invalid else { return }
        task = UIApplication.shared.beginBackgroundTask(withName: "final.links") {
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        ZStack {
            NavigationStack(path: $model.path) {
                MachinesView()
                    .navigationDestination(for: Route.self) { route in
                        switch route {
                        case let .machine(a): MachineView(machine: model.machine(a))
                        case let .project(a): ChatsView(project: model.project(a))
                        case let .chat(a, id): ChatView(project: model.project(a), id: id).id(a + "#" + id)
                        case .everywhere: EverywhereView()
                        }
                    }
            }
            .tint(Ink.fg)
            if model.hello { Hello { model.hello = false } }
        }
        .background(Ink.surface)
        .task { model.linkEverywhere() }
        .sheet(isPresented: Binding(get: { model.pairing != nil }, set: { if !$0 { model.pairing = nil } })) {
            if let l = model.pairing { PairSheet(link: l) }
        }
    }
}
