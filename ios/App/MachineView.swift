import SwiftUI
import FinalKit

/// A machine: the folders its server has chats in, those opened here before, and Open Folder.
struct MachineView: View {
    let machine: Machine
    @Environment(AppModel.self) private var model
    @State private var browsing = false
    @State private var storage = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                LinkNote(state: machine.state, machine: machine) { Task { await machine.loadProjects() } }
                    .padding(.horizontal, Space.inset).padding(.bottom, 12)
                if let k = model.kept.first(where: { $0.address == machine.id }), let by = k.by {
                    AlertCard(kind: .info, title: "Added by \(Kept.name(by)): \(k.name)", detail: k.through == nil ? "" : "Reached through \(Kept.name(by)), while it is awake.") {
                        Button("Remove") { model.path.removeAll(); model.forget(machine.id) }.buttonStyle(.final(.outline, small: true))
                    }
                    .padding(.horizontal, Space.inset).padding(.bottom, 12)
                }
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
                if let d = model.disks[machine.id] {
                    // What Final keeps there and the disk's free room, which opens what each part is.
                    let over = d.overs.first
                    SectionLabel(text: "Storage").padding(.horizontal, Space.column).padding(.top, 24).padding(.bottom, 6)
                    Button { storage = true } label: {
                        HStack(spacing: 10) {
                            Mark(symbol: "externaldrive", ink: over == nil ? Ink.muted : Ink.destructive, side: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(diskWords(d)).font(Face.row).foregroundStyle(Ink.fg)
                                // What warns, by the Mac's rule: a disk nearly full, or something too large.
                                if let o = over { Text(overShort(o) + (o.key == "free" ? "" : ", too large")).font(Face.secondary).foregroundStyle(Ink.destructive) }
                            }
                            Spacer(minLength: 8)
                            Mark(symbol: "chevron.right")
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: over == nil ? Space.row : Space.tall)
                        .contentShape(Rectangle())
                        .accessibilityElement(children: .combine)
                    }
                    .buttonStyle(RowStyle())
                    .accessibilityHint("Lists what Final keeps on \(machine.name)")
                }
            }
            .padding(.horizontal, Space.inset)
            .padding(.top, 8)
        }
        .background(Ink.surface)
        .navigationTitle(machine.name)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await machine.loadProjects() }
        .task {
            // A machine that does not answer is asked again, as its note says.
            await machine.loadProjects()
            while case .failed(_, false) = machine.state, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                await machine.loadProjects()
            }
        }
        .task { await model.measure(machine) }
        .sheet(isPresented: $storage) { if let d = model.disks[machine.id] { StorageSheet(name: machine.name, disk: d) } }
        #if DEBUG
        // `storage` and `browse`: a tap on the Storage row, on Open Folder.
        .onChange(of: Debug.Inject.shared.count) {
            if Debug.Inject.shared.line == "storage", model.disks[machine.id] != nil { storage = true }
            if Debug.Inject.shared.line == "browse" { browsing = true }
        }
        #endif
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

/// What Final keeps on a machine (read-only; the Mac shows only a disk nearly full): the disk's free room,
/// then each part with what it is and its size, the parts too large marked. The phone clears
/// nothing, and says where that is done.
struct StorageSheet: View {
    var name: String
    var disk: Disk
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                if disk.total > 0 {
                    line(name: "Free on the disk", about: "Of \(bytesWords(disk.total)) in all", size: disk.free, warn: disk.low)
                }
                ForEach(disk.rows, id: \.key) { h in
                    line(name: heldName(h.key), about: heldAbout(h.key), size: h.bytes, warn: disk.tooLarge(h.key, h.bytes))
                }
            } footer: {
                Text("Archiving a chat frees no space. Nothing is cleared from this iPhone: Final on a Mac clears that Mac's picture copies and server log.")
                    .font(Face.micro).foregroundStyle(Ink.muted)
            }
        }
        .scrollContentBackground(.hidden)
        .sheetPage("Final on \(name)", detents: [.large]) { dismiss() }
    }

    /// One part: its name and what it is, its size at the end, "Too large" (or "Nearly full") when it warns.
    private func line(name: String, about: String, size: Int, warn: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(Face.row).foregroundStyle(Ink.fg)
                Text(about).font(Face.secondary).foregroundStyle(Ink.muted)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(bytesWords(size)).font(Face.line.monospacedDigit()).foregroundStyle(warn ? Ink.destructive : Ink.fg)
                if warn { Text(name == "Free on the disk" ? "Nearly full" : "Too large").font(Face.micro).foregroundStyle(Ink.destructive) }
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(Ink.input)
        .accessibilityElement(children: .combine)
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
            FolderLevel(machine: machine, path: "", top: stack.isEmpty, open: open) { stack.append($0) }
                .navigationDestination(for: String.self) { p in FolderLevel(machine: machine, path: p, top: stack.last == p, open: open) { stack.append($0) } }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

/// One level of the browser (the machine list's `machine_picks`): Open, its folders, and a name
/// typed that none has offers to create it here; a path typed goes to it; one that is not there
/// says so in a plain sentence and offers to create it.
struct FolderLevel: View {
    let machine: Machine
    let path: String
    /// Whether it is the level on top, which the debug lines drive.
    var top = true
    var open: (String) -> Void
    var go: (String) -> Void
    @State private var at = ""
    @State private var folders: [String] = []
    @State private var why: String?
    @State private var said = Folders()
    @State private var loading = true
    @State private var making = false
    @State private var find = ""

    var body: some View {
        let typed = find.trimmingCharacters(in: .whitespaces)
        List {
            if why != nil || !said.trouble.isEmpty {
                Section {
                    if let why { AlertCard(title: trouble(why, machine.name)) }
                    if !said.trouble.isEmpty { AlertCard(title: said.trouble) }
                }
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            if !at.isEmpty && typed.isEmpty {
                Button { open(at) } label: { Row(symbol: "arrow.right.circle", title: "Open \((at as NSString).lastPathComponent)", detail: at) }
                    .listRowBackground(Ink.input)
            }
            // A path typed that is not there: one row makes it.
            if said.nofolder == "missing" && typed.isEmpty { create(path, title: "Create \((path as NSString).lastPathComponent)", detail: path) }
            // A name typed that no folder here has: one row makes it here and opens it.
            if newFolder(typed) && !at.isEmpty && !loading && !folders.contains(typed) {
                create((at == "/" ? "" : at) + "/" + typed, title: "Create \(typed) here", detail: (at as NSString).lastPathComponent)
            }
            if typed.hasPrefix("/") && typed != at {
                Button { go(typed) } label: { Row(symbol: "arrow.right", title: "Go to \(typed)") }.listRowBackground(Ink.input)
            }
            if loading || making || !shown.isEmpty { Section {
                if loading || making { HStack { Spinner(); Text(making ? "Creating…" : "Listing…").font(Face.secondary).foregroundStyle(Ink.muted) } }
                ForEach(shown, id: \.self) { f in
                    NavigationLink(value: (at == "/" ? "" : at) + "/" + f) { Row(symbol: "folder", title: f) }
                }
            } header: { SectionLabel(text: "Folders", rule: false) } }
        }
        .scrollContentBackground(.hidden)
        .background(Ink.body)
        .searchable(text: $find, placement: .navigationBarDrawer(displayMode: .always), prompt: "Narrow, or type a /path")
        .onSubmit(of: .search) { if typed.hasPrefix("/") { go(typed) } }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        #if DEBUG
        // `find <text>` (typed in the level's field, `find` alone clears it), `findenter` (its
        // Search key) and `create` (a tap on its Create row).
        .onChange(of: Debug.Inject.shared.count) {
            let l = Debug.Inject.shared.line
            guard top else { return }
            if l.hasPrefix("find ") { find = String(l.dropFirst(5)) }
            if l == "find" { find = "" }
            if l == "findenter", typed.hasPrefix("/") { go(typed) }
            if l == "create", !making {
                if said.nofolder == "missing" { make(path) } else if newFolder(typed), !at.isEmpty { make((at == "/" ? "" : at) + "/" + typed) }
            }
        }
        #endif
        .task {
            do {
                let f = try await machine.folders(path)
                at = f.at
                folders = f.folders
                said = f
            } catch { why = String(describing: error) }
            loading = false
        }
    }

    private var title: String {
        let name = ((at.isEmpty ? path : at) as NSString).lastPathComponent
        return name.isEmpty ? machine.name : name
    }

    private var shown: [String] {
        let f = find.trimmingCharacters(in: .whitespaces).lowercased()
        return f.isEmpty || f.hasPrefix("/") ? folders : folders.filter { $0.lowercased().contains(f) }
    }

    private func create(_ p: String, title: String, detail: String) -> some View {
        Button { make(p) } label: { Row(symbol: "folder.badge.plus", title: title, detail: detail) }
            .disabled(making)
            .listRowBackground(Ink.input)
    }

    /// Makes folder `p` there and opens it, or says why not.
    private func make(_ p: String) {
        making = true
        Task {
            do {
                let f = try await machine.folders(p, make: true)
                if f.trouble.isEmpty { open(f.at) } else { said = f }
            } catch { why = String(describing: error) }
            making = false
        }
    }
}
