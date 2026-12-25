import SwiftUI
import FinalKit

/// Every chat of every machine kept, in one list, newest first: each row says where it is from
/// (its machine, then its worktree's branch or its folder), and opens in its own folder.
struct EverywhereView: View {
    @Environment(AppModel.self) private var model
    @State private var find = ""
    /// The same arrangement as a folder's list.
    @AppStorage("arrangement") private var arranged = Arrangement().text

    /// A row: the chat and the link of the machine it is on.
    private struct Line: Identifiable {
        var chat: Chat
        var project: Project
        var id: String
    }

    private var lines: [Line] {
        var out: [Line] = []
        for p in model.everywhere.values {
            for c in p.chats where !c.archived && (c.isBot || p.plain(c)) {
                out.append(Line(chat: c, project: p, id: p.machine.id + "#" + c.id))
            }
        }
        return out
    }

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
        let shelved = shelves(found.map(\.chat), Arrangement(arranged),
            model: { c in by[key(c)].map { $0.project.label(c) } ?? c.model },
            place: { c in by[key(c)].map { whereFrom(c, machine: named($0, all)) } ?? "" })
        return shelved.map { ($0.0, $0.1.compactMap { by[key($0)] }) }
    }

    /// The links that are not in, by machine name.
    private var troubled: [Project] {
        model.everywhere.values.filter { $0.state != .joined }.sorted { $0.machine.name < $1.machine.name }
    }

    var body: some View {
        List {
            ForEach(troubled) { p in
                LinkNote(state: p.state, machine: p.machine) { p.retry() }
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            let all = lines
            let many = manyStarts(all.map(\.chat))
            ForEach(groups, id: \.0) { g in
                Section {
                    ForEach(g.1) { l in
                        Button {
                            model.open(project: l.project.machine.remote.at(l.chat.home), chat: l.chat.id)
                        } label: {
                            ChatRow(chat: l.chat, model: l.project.label(l.chat), arranged: Arrangement(arranged), place: rowPlace(l.chat, Arrangement(arranged), many: many, machine: named(l, all), gone: l.project.machine.gone.contains(l.chat.cwd)), needsYou: l.project.needsYou(l.chat))
                        }
                        .buttonStyle(RowStyle())
                        .listRowBackground(Ink.surface)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 0, leading: Space.column, bottom: 0, trailing: Space.column))
                    }
                } header: { if !g.0.isEmpty { SectionLabel(text: g.0).padding(.top, 10) } }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Ink.surface)
        .navigationTitle("All Chats")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $find, prompt: "Search chats and places")
        .onChange(of: find) { _, f in for p in model.everywhere.values { p.search(f) } }
        // Which of the rows' worktrees are gone: one call a machine (`Script.goneAll`).
        .task(id: lines.filter(\.chat.inWorktree).map(\.id)) {
            for p in model.everywhere.values { await p.machine.lookGone(p.chats.filter(\.inWorktree).map(\.cwd)) }
        }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { ArrangeMenu(text: $arranged) } }
        .refreshable { for p in model.everywhere.values { p.retry() } }
        .overlay {
            if lines.isEmpty && troubled.isEmpty && find.isEmpty {
                Text("No chats on your machines yet").font(Face.line).foregroundStyle(Ink.muted)
            }
        }
    }
}
