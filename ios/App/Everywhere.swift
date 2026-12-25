import SwiftUI
import FinalKit

/// Every chat of every machine kept, in one list, newest first: each row says where it is from
/// (its machine, then its worktree's branch or its folder), and opens in its own folder.
struct EverywhereView: View {
    @Environment(AppModel.self) private var model
    @State private var find = ""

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
                // By its title or words (the server finds those it holds as rows), or its place.
                if !p.matches(c, find) && !containsFolded(c.whereFrom(p.machine.name), find.trimmingCharacters(in: .whitespaces)) { continue }
                out.append(Line(chat: c, project: p, id: p.machine.id + "#" + c.id))
            }
        }
        return out.sorted { ($0.chat.active ?? .distantPast) > ($1.chat.active ?? .distantPast) }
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
            ForEach(lines) { l in
                Button {
                    model.open(project: l.project.machine.remote.at(l.chat.home), chat: l.chat.id)
                } label: {
                    ChatRow(chat: l.chat, model: l.project.label(l.chat.pick.isEmpty ? l.chat.model : l.chat.pick), shows: ["time", "place"], place: l.chat.whereFrom(l.project.machine.name))
                }
                .buttonStyle(RowStyle())
                .listRowBackground(Ink.surface)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 0, leading: Space.column, bottom: 0, trailing: Space.column))
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Ink.surface)
        .navigationTitle("All Chats")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $find, prompt: "Search chats and places")
        .onChange(of: find) { _, f in for p in model.everywhere.values { p.search(f) } }
        .refreshable { for p in model.everywhere.values { p.retry() } }
        .overlay {
            if lines.isEmpty && troubled.isEmpty && find.isEmpty {
                Text("No chats on your machines yet").font(Face.line).foregroundStyle(Ink.muted)
            }
        }
    }
}
