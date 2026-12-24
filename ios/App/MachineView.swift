import SwiftUI
import FinalKit

/// A machine: the folders its server has chats in, those opened here before, and Open Folder.
struct MachineView: View {
    let machine: Machine
    @Environment(AppModel.self) private var model
    @State private var browsing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                LinkNote(state: machine.state, machine: machine) { Task { await machine.loadProjects() } }
                    .padding(.horizontal, Space.inset).padding(.bottom, 12)
                SectionLabel(text: "Projects").padding(.horizontal, Space.column).padding(.bottom, 6)
                if machine.projects == nil, case .idle = machine.state {
                    HStack(spacing: 8) { Spinner(); Text("Asking \(machine.name)…").font(Face.secondary).foregroundStyle(Ink.muted) }
                        .padding(.horizontal, Space.column).padding(.vertical, 10)
                }
                ForEach(rows, id: \.path) { p in
                    NavigationLink(value: Route.project(machine.remote.at(p.path))) {
                        Row(symbol: "folder", title: (p.path as NSString).lastPathComponent, detail: detail(p)) {
                            // What works or ended unseen there, as a chat's status slot shows it.
                            let news = model.news(machine, p.path)
                            if news.count > 0 { Text("\(news.count)").font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.muted) }
                            if news.state == 0 { Spinner() } else if news.state == 2 { FailedMark() } else if news.state == 1 { DoneDot() }
                            Mark(symbol: "chevron.right")
                        }
                    }
                    .buttonStyle(RowStyle())
                }
                Button { browsing = true } label: { Row(symbol: "folder.badge.plus", title: "Open Folder on \(machine.name)…") }
                    .buttonStyle(RowStyle())
            }
            .padding(.horizontal, Space.inset)
            .padding(.top, 8)
        }
        .background(Ink.surface)
        .navigationTitle(machine.name)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await machine.loadProjects() }
        .task { await machine.loadProjects() }
        .sheet(isPresented: $browsing) {
            FolderBrowser(machine: machine) { path in
                browsing = false
                model.path.append(.project(machine.remote.at(path)))
            }
        }
    }

    /// The server's folders, then those opened from here that have no chats yet.
    private var rows: [(path: String, chats: Int)] {
        var out = machine.projects ?? []
        let kept = model.kept.first { $0.address == machine.id }?.projects ?? []
        for p in kept where !out.contains(where: { $0.path == p }) { out.append((p, 0)) }
        return out
    }

    private func detail(_ p: (path: String, chats: Int)) -> String {
        let dir = (p.path as NSString).deletingLastPathComponent
        let chats = p.chats == 0 ? "" : p.chats == 1 ? "1 chat" : "\(p.chats) chats"
        return [chats, dir].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// The folders on a machine, a level at a time: a folder goes into it, "Open" makes it the project.
struct FolderBrowser: View {
    let machine: Machine
    var open: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var stack: [String] = []

    var body: some View {
        NavigationStack(path: $stack) {
            FolderLevel(machine: machine, path: "", open: open)
                .navigationDestination(for: String.self) { FolderLevel(machine: machine, path: $0, open: open) }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

struct FolderLevel: View {
    let machine: Machine
    let path: String
    var open: (String) -> Void
    @State private var at = ""
    @State private var folders: [String] = []
    @State private var why: String?
    @State private var loading = true
    @State private var find = ""

    var body: some View {
        List {
            if let why { AlertCard(title: trouble(why, machine.name)).listRowBackground(Color.clear) }
            if !at.isEmpty {
                Button { open(at) } label: { Row(symbol: "arrow.right.circle", title: "Open \((at as NSString).lastPathComponent)", detail: at) }
                    .listRowBackground(Ink.input)
            }
            Section {
                if loading { HStack { Spinner(); Text("Listing…").font(Face.secondary).foregroundStyle(Ink.muted) } }
                ForEach(shown, id: \.self) { f in
                    NavigationLink(value: (at == "/" ? "" : at) + "/" + f) { Row(symbol: "folder", title: f) }
                }
            } header: { SectionLabel(text: "Folders", rule: false) }
        }
        .scrollContentBackground(.hidden)
        .background(Ink.body)
        .searchable(text: $find, placement: .navigationBarDrawer(displayMode: .always), prompt: "Narrow, or type a /path")
        .onSubmit(of: .search) { if find.hasPrefix("/") { open(find) } }
        .navigationTitle(at.isEmpty ? machine.name : (at as NSString).lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do {
                let f = try await machine.folders(path)
                at = f.at
                folders = f.folders
            } catch { why = String(describing: error) }
            loading = false
        }
    }

    private var shown: [String] {
        let f = find.lowercased()
        return f.isEmpty || f.hasPrefix("/") ? folders : folders.filter { $0.lowercased().contains(f) }
    }
}
