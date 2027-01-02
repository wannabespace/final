import SwiftUI
import FinalKit

/// The first level: the machines used before, then the providers a new one is reached through.
struct MachinesView: View {
    @Environment(AppModel.self) private var model
    @State private var adding: Provider?
    @State private var showKey = false
    @State private var find = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if model.kept.isEmpty {
                    Welcome { adding = .ssh }
                        .padding(.vertical, 32)
                } else {
                    // In two columns this list is a level over All Chats.
                    if !model.wide {
                        NavigationLink(value: Route.everywhere) {
                            let news = model.everywhereNews
                            Row(symbol: "tray.full", title: "All Chats", detail: model.kept.count == 1 ? "" : "\(min(model.kept.count, 8)) machines") {
                                if news.working > 0 { Text("\(news.working)").font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.muted); Spinner() }
                                else if news.ended > 0 { Text("\(news.ended)").font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.muted); if news.failed { FailedMark() } else { DoneDot() } }
                                Mark(symbol: "chevron.right")
                            }
                        }
                        .buttonStyle(RowStyle())
                        .padding(.top, 8)
                    }
                    SectionLabel(text: "Used before").padding(.horizontal, Space.column).padding(.top, 8).padding(.bottom, 6)
                    ForEach(shown) { m in
                        NavigationLink(value: Route.machine(m.address)) {
                            MachineRow(kept: m, machine: model.machines[m.address], disk: model.disks[m.address])
                        }
                        .buttonStyle(RowStyle())
                        .contextMenu {
                            Button("Forget \(m.name)", systemImage: "trash", role: .destructive) { model.forget(m.address) }
                        }
                    }
                }
                SectionLabel(text: "Providers").padding(.horizontal, Space.column).padding(.top, 24).padding(.bottom, 6)
                ForEach(Provider.allCases, id: \.self) { p in
                    Button { adding = p } label: {
                        Row(symbol: p.symbol, title: p.title, detail: p.about) { Mark(symbol: "chevron.right") }
                    }
                    .buttonStyle(RowStyle())
                    .accessibilityHint("Adds a machine reached through \(p.title)")
                }
                if model.kept.isEmpty {
                    Text("OrbStack and Boat machines live on a Mac: connect this \(thisDevice) to that Mac, and add it on the machine's page in Final there.")
                        .font(Face.secondary).foregroundStyle(Ink.muted)
                        .padding(.horizontal, Space.column).padding(.top, 12)
                }
                privacy
            }
            .padding(.horizontal, Space.inset)
        }
        .background(Ink.surface)
        .navigationTitle("Machines")
        .toolbarTitleDisplayMode(.inlineLarge)
        .searchable(text: $find, prompt: "Find a machine")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showKey = true } label: { Image(systemName: "key.horizontal") }
                    .accessibilityLabel("This \(thisDevice)'s key")
            }
        }
        .task { await model.measureAll() }
        .sheet(item: $adding) { p in AddMachine(provider: p) }
        .sheet(isPresented: $showKey) { DeviceKeySheet() }
    }

    /// The list's foot: whether usage is shared, where this build can send it, and the policy.
    private var privacy: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel(text: "Privacy").padding(.bottom, 6)
            if Usage.shared.available {
                Toggle("Share usage", isOn: Binding(get: { model.sharing == true }, set: { model.share($0) }))
                    .font(Face.row).foregroundStyle(Ink.fg).tint(Ink.done)
                    .frame(minHeight: Space.row)
                    .accessibilityHint(ShareUsage.what)
            }
            Link(destination: URL(string: "https://final.marrowkit.com/privacy")!) {
                HStack {
                    Text("Privacy Policy").font(Face.row).foregroundStyle(Ink.fg)
                    Spacer()
                    Mark(symbol: "chevron.right")
                }
                .frame(minHeight: Space.row).contentShape(Rectangle())
            }
            .buttonStyle(RowStyle())
        }
        .padding(.horizontal, Space.column).padding(.top, 24).padding(.bottom, 16)
    }

    private var shown: [Kept.Machine] {
        let f = find.trimmingCharacters(in: .whitespaces).lowercased()
        return f.isEmpty ? model.kept : model.kept.filter { $0.address.lowercased().contains(f) || $0.name.lowercased().contains(f) }
    }
}

extension Provider: @retroactive Identifiable { public var id: String { rawValue } }

struct MachineRow: View {
    var kept: Kept.Machine
    var machine: Machine?
    /// What Final keeps there, once asked: a disk nearly full or something too large is the
    /// row's line, by the Mac's rule (`Disk.overs`).
    var disk: Disk? = nil

    var body: some View {
        let over = disk?.overs.first
        Row(symbol: "server.rack", title: kept.name, detail: over.map(overShort) ?? detail, warn: over != nil, under: kept.by != nil) {
            switch machine?.state {
            case .failed?: FailedMark()
            default:
                if over != nil { Mark(symbol: "externaldrive", ink: Ink.destructive, side: 16) }
                Mark(symbol: "chevron.right")
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        var parts = [kept.remote.via == "boat" ? "Boat" : kept.provider.title]
        if let by = kept.by { parts.append(kept.through == nil ? "Added by \(Kept.name(by))" : "Through \(Kept.name(by)), while it is awake") }
        let n = kept.projects.count
        if n > 0 { parts.append(n == 1 ? "1 project" : "\(n) projects") }
        if case let .failed(why, _)? = machine?.state { parts.append(why) }
        return parts.joined(separator: " · ")
    }
}

/// Asked once: whether to share how the person uses Final. Both answers look and weigh the same.
struct ShareUsage: View {
    static let what = "Final sends which features you use and how much each turn used, never what you write, names or paths."
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Share how you use Final?").font(Face.sans(20, .semibold)).foregroundStyle(Ink.fg)
                .accessibilityAddTraits(.isHeader)
            Text(Self.what).font(Face.line).foregroundStyle(Ink.muted)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Button { model.share(false) } label: { Text("Don't Share").frame(maxWidth: .infinity) }
                Button { model.share(true) } label: { Text("Share").frame(maxWidth: .infinity) }
            }
            .buttonStyle(.final(.outline))
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(Space.column).padding(.top, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Ink.body)
        .presentationDetents(size.isAccessibilitySize ? [.large] : [.height(210), .medium])
    }
}

/// The very first screen: the sunrise and what Final is for.
struct Welcome: View {
    var add: () -> Void
    var body: some View {
        VStack(spacing: 14) {
            Sunrise().frame(width: 240, height: 84)
            Text("Let's build").font(Face.pixelTitle).foregroundStyle(Ink.fg)
            Text("Your agents work on your own machines, so connect one that runs Final. On your Mac, choose File ▸ Machines…, then a machine and From a Phone…, and scan the code it shows; or add a machine here.")
                .font(Face.line).foregroundStyle(Ink.muted).multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Button("Add a Machine", action: add).buttonStyle(.final(.primary))
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Adds a machine reached through a provider: typed as ssh takes it.
struct AddMachine: View {
    var provider: Provider
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        let typed = Typed(text)
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Card {
                    HStack(spacing: 8) {
                        Mark(symbol: provider.symbol, ink: Ink.muted, side: 20)
                        TextField(provider.placeholder, text: $text, prompt: Text(provider == .ssh ? "user@host, host:port or an ssh command" : "user@device or user@device.tailnet.ts.net").foregroundStyle(Ink.muted))
                            .font(Face.row).foregroundStyle(Ink.fg)
                            .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                            .focused($focused)
                            .submitLabel(.go)
                            .onSubmit(take)
                    }
                    .padding(.horizontal, 12).frame(minHeight: Tall.control)
                }
                if !typed.hint.isEmpty { AlertCard(kind: .info, title: typed.hint) }
                if let r = Remote(address: typed.place) {
                    Text("Connects to \(r.bare) port \(r.port) as \(r.user.isEmpty ? "root" : r.user)\(r.path.isEmpty ? "" : ", in \(r.path)").")
                        .font(Face.secondary).foregroundStyle(Ink.muted)
                }
                Text(provider == .tailscale ? "With the Tailscale app on, this \(thisDevice) reaches your devices by name. Final signs in with this \(thisDevice)'s own key: add it on the machine first." : "Final signs in with this \(thisDevice)'s own key, never a password: add it to the machine's ~/.ssh/authorized_keys first.")
                    .font(Face.secondary).foregroundStyle(Ink.muted)
                KeyLine()
                Spacer()
            }
            .padding(Space.column)
            .background(Ink.body)
            .navigationTitle("Add \(provider.title) Machine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Add", action: take).disabled(typed.place.isEmpty) }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium, .large])
    }

    private func take() {
        guard let key = model.add(text, provider: provider) else { return }
        dismiss()
        model.visit(key)
    }
}

/// This iPhone's public key, to copy onto a machine.
struct KeyLine: View {
    var body: some View {
        let line = KeyStore.publicLine()
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("THIS \(thisDevice.uppercased())'S KEY").font(Face.micro).foregroundStyle(Ink.muted)
                    Spacer()
                    CopyButton(text: line)
                    ShareLink(item: line) { Image(systemName: "square.and.arrow.up").font(.system(size: 14, weight: .medium)).foregroundStyle(Ink.muted).frame(width: Tall.small, height: Tall.small).contentShape(Finger()) }
                        .accessibilityLabel("Share the key")
                }
                Text(line).font(Face.command).foregroundStyle(Ink.fg).textSelection(.enabled).lineLimit(4)
                Text(fingerprint(line)).font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.muted)
            }
            .padding(12)
        }
    }
}

struct DeviceKeySheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Final made this key on this \(thisDevice) and keeps it in the Keychain; it never leaves the device. A machine lets this \(thisDevice) in once its public half is a line of ~/.ssh/authorized_keys there.")
                .font(Face.line).foregroundStyle(Ink.muted)
            KeyLine()
            VStack(alignment: .leading, spacing: 4) {
                Text("On the machine:").font(Face.line).foregroundStyle(Ink.muted)
                Text("echo '<the key>' >> ~/.ssh/authorized_keys").font(Face.command).foregroundStyle(Ink.fg).textSelection(.enabled)
            }
            Spacer()
        }
        .padding(Space.column)
        .sheetPage("This \(thisDevice)'s Key", detents: [.medium]) { dismiss() }
    }
}

/// How a link stands, where the person reads it: connecting, why it failed and what helps, or a
/// machine's key to trust the first time.
struct LinkNote: View {
    var state: LinkState
    var machine: Machine
    var retry: () -> Void

    var body: some View {
        switch state {
        case let .connecting(note):
            HStack(spacing: 8) {
                Spinner()
                Text(note).font(Face.secondary).foregroundStyle(Ink.muted)
            }
            .accessibilityElement(children: .combine)
        case let .failed(why, lasting):
            // One that is not lasting says it is trying again, and does.
            if !lasting { AlertCard(title: why) } else { AlertCard(title: why) {
                Button("Try Again", action: retry).buttonStyle(.final(.outline, small: true))
                if why.contains("refused") { ShareLink(item: KeyStore.publicLine()) { Text("Share This \(thisDevice)'s Key") }.buttonStyle(.final(.outline, small: true)) }
            } }
        case let .newHost(name, print, _):
            let _ = Debug.trustOnce(machine, retry)
            AlertCard(kind: .info, title: "\(name) is new to this \(thisDevice): trust it once.", detail: "Its key is \(print). Check it on the machine with:", raw: "ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub") {
                Button("Trust \(name)") {
                    machine.trust()
                    retry()
                }
                .buttonStyle(.final(.outline, small: true))
            }
        default: EmptyView()
        }
    }
}
