import SwiftUI
import FinalKit

/// Every chat of every machine kept, in one list, newest first: each row says where it is from
/// (its machine, then its worktree's branch or its folder), and opens in its own folder.
struct EverywhereView: View {
    @Environment(AppModel.self) private var model
    @State private var find = ""
    @State private var showArchived = false
    /// The same arrangement as a folder's list; as the left of two columns one of its own, by project at first.
    @AppStorage private var arranged: String
    @State private var renaming: Line?
    @State private var title = ""

    init(aside: Bool = false) {
        var a = Arrangement()
        if aside { a.group = .place }
        _arranged = AppStorage(wrappedValue: a.text, aside ? "arrangement.aside" : "arrangement")
    }

    /// A row: the chat and the link of the machine it is on.
    private struct Line: Identifiable {
        var chat: Chat
        var project: Project
        var id: String
    }

    private var lines: [Line] { rows(archived: false) }

    private func rows(archived: Bool) -> [Line] {
        var out: [Line] = []
        for p in model.everywhere.values {
            for c in p.chats where c.archived == archived && (c.isBot || p.plain(c)) {
                out.append(Line(chat: c, project: p, id: p.machine.id + "#" + c.id))
            }
        }
        return out
    }

    /// The chat last active: a new one starts in its folder, on its machine.
    private var last: Line? { lines.max { ($0.chat.active ?? .distantPast) < ($1.chat.active ?? .distantPast) } }

    /// The machine's name when the list spans more than one, for where a row is from.
    private func named(_ l: Line, _ all: [Line]) -> String? {
        manyMachines(all.map(\.chat)) ? l.project.machine.name : nil
    }

    /// The rows the search finds (by title or words, the server finding those it holds as rows,
    /// or by place) under the labels of their groups (`shelves`).
    private var groups: [(String, [Line])] {
        let all = lines
        let by = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let key = { (c: Chat) in c.machine + "#" + c.id }
        let f = find.trimmingCharacters(in: .whitespaces)
        let found = all.filter { $0.project.matches($0.chat, find) || containsFolded(whereFrom($0.chat, machine: named($0, all)), f) }
        let names = projectNames(found.map(\.chat), machine: { c in by[key(c)].flatMap { named($0, all) } })
        let shelved = shelves(found.map(\.chat), Arrangement(arranged),
            model: { c in by[key(c)].map { $0.project.label(c) } ?? c.model },
            place: { names[projectKey($0)] ?? "" })
        return shelved.map { ($0.0, $0.1.compactMap { by[key($0)] }) }
    }

    /// The links that are not in, by machine name.
    private var troubled: [Project] {
        model.everywhere.values.filter { $0.state != .joined }.sorted { $0.machine.name < $1.machine.name }
    }

    var body: some View {
        List {
            if model.wide {
                Button { model.path = model.chats; model.browsing = true } label: {
                    Row(symbol: "server.rack", title: "Machines", detail: model.kept.count == 1 ? model.kept[0].name : "\(model.kept.count)") { Mark(symbol: "chevron.right") }
                }
                .buttonStyle(RowStyle())
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 0, leading: Space.column - 12, bottom: 0, trailing: Space.column - 12))
            }
            ForEach(troubled) { p in
                LinkNote(state: p.state, machine: p.machine) { p.retry() }
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            let all = lines
            let many = manyStarts(all.map(\.chat))
            ForEach(groups, id: \.0) { g in
                Section {
                    ForEach(g.1) { l in row(l, all: all, many: many) }
                } header: { if !g.0.isEmpty { SectionLabel(text: g.0).padding(.top, 10) } }
            }
            let away = rows(archived: true).filter { find.isEmpty || $0.project.matches($0.chat, find) }
                .sorted { ($0.chat.active ?? .distantPast) > ($1.chat.active ?? .distantPast) }
            if !away.isEmpty {
                Section {
                    ArchivedHeader(count: away.count, open: $showArchived, finding: !find.isEmpty)
                    if showArchived || !find.isEmpty { ForEach(away) { l in row(l, all: all, many: many) } }
                }
            }
        }
        .modifier(Reordered(order: groups.flatMap { $0.1.map(\.id) }, finding: !find.isEmpty))
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Ink.surface)
        .navigationTitle("All Chats")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $find, prompt: "Search chats and places")
        .onChange(of: find) { _, f in for p in model.everywhere.values { p.search(f) } }
        #if DEBUG
        // `search <text>` as in a folder's list; `newchat`: a tap on the compose button.
        .onChange(of: Debug.Inject.shared.count) {
            let l = Debug.Inject.shared.line
            if l.hasPrefix("search ") { find = String(l.dropFirst(7)) }
            if l == "newchat", let last { compose(last) }
        }
        #endif
        // Which of the rows' worktrees are gone: one call a machine (`Script.goneAll`).
        .task(id: lines.filter(\.chat.inWorktree).map(\.id)) {
            for p in model.everywhere.values { await p.machine.lookGone(p.chats.filter(\.inWorktree).map(\.cwd)) }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { ArrangeMenu(text: $arranged) }
            if let l = last {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { compose(l) } label: { Image(systemName: "square.and.pencil") }
                    .accessibilityLabel("New chat in \((l.chat.home as NSString).lastPathComponent)")
                    .keyboardShortcut("n")
                }
            }
        }
        .refreshable { for p in model.everywhere.values { p.retry() } }
        .alert(renaming?.chat.isBot == true ? "Rename Agent" : "Rename Chat", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(renaming?.chat.isBot == true ? "Name" : "Title", text: $title)
            Button("Rename") { if let l = renaming { l.project.rename(l.chat.id, title) }; renaming = nil }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .overlay {
            let archived = rows(archived: true)
            if lines.isEmpty && troubled.isEmpty && archived.isEmpty {
                Text("No chats on your machines yet").font(Face.line).foregroundStyle(Ink.muted)
            } else if !find.isEmpty && groups.isEmpty && !archived.contains(where: { $0.project.matches($0.chat, find) }) && !model.everywhere.values.contains(where: { $0.looking(find) }) { NoneFound(find: find) }
        }
    }

    /// A new chat in the folder of chat `l`, on its machine.
    private func compose(_ l: Line) {
        let at = l.project.machine.remote.at(l.chat.home)
        model.open(project: at, chat: model.project(at).newID())
    }

    /// A row: it opens in the folder it started in, on its machine's link.
    private func row(_ l: Line, all: [Line], many: Bool) -> some View {
        Button {
            model.open(project: l.project.machine.remote.at(l.chat.home), chat: l.chat.id)
        } label: {
            ChatRow(chat: l.chat, model: l.project.label(l.chat), arranged: Arrangement(arranged), place: rowPlace(l.chat, Arrangement(arranged), many: many, machine: named(l, all), gone: l.project.machine.gone.contains(l.chat.cwd)), needsYou: l.project.needsYou(l.chat), found: l.project.foundIn(l.chat, find))
                .openMark(model.beside(l.project.machine.id, l.chat.id))
        }
        .buttonStyle(RowStyle())
        .swipeActions(edge: .trailing) {
            if l.chat.archived { Button("Unarchive", systemImage: "arrow.uturn.backward") { l.project.unarchive(l.chat.id) } }
            else { Button("Archive", systemImage: "archivebox") { moving { l.project.archive(l.chat.id) } }.tint(Ink.muted) }
        }
        .swipeActions(edge: .leading) {
            if l.project.canResume(l.chat.id) { Button("Continue", systemImage: "play.fill") { l.project.resume(l.chat.id) }.tint(Ink.button) }
            Button("Rename", systemImage: "pencil") { title = l.chat.title; renaming = l }.tint(Ink.button)
        }
        .contextMenu {
            if l.project.canResume(l.chat.id) { Button("Continue", systemImage: "play.fill") { l.project.resume(l.chat.id) } }
            Button("Rename", systemImage: "pencil") { title = l.chat.title; renaming = l }
            if l.chat.archived { Button("Unarchive", systemImage: "arrow.uturn.backward") { l.project.unarchive(l.chat.id) } }
            else { Button("Archive", systemImage: "archivebox") { l.project.archive(l.chat.id) } }
        }
        .listRowBackground(Ink.surface)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 0, leading: Space.column, bottom: 0, trailing: Space.column))
    }
}
