import SwiftUI
import FinalKit

/// A project's chats (the Mac's sidebar): newest first, each with its status or how long ago it
/// was last active; search, rename, archive, and the Archived section at the foot.
struct ChatsView: View {
    let project: Project
    @Environment(AppModel.self) private var model
    @State private var find = ""
    @State private var showArchived = false
    @State private var renaming: Chat?
    @State private var title = ""

    var body: some View {
        List {
            if project.state != .joined {
                LinkNote(state: project.state, machine: project.machine) { project.retry() }
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            Section {
                ForEach(shown(project.listed)) { c in row(c) }
            } header: {
                if !project.listed.isEmpty { SectionLabel(text: "Chats").padding(.top, 4) }
            }
            if !project.archived.isEmpty {
                Section {
                    Button {
                        withAnimation(Motion.room) { showArchived.toggle() }
                    } label: {
                        HStack(spacing: 8) {
                            Text("ARCHIVED").font(Face.micro).foregroundStyle(Ink.muted)
                            Roll(value: project.archived.count) { Text("\(project.archived.count)").font(Face.micro.monospacedDigit()).foregroundStyle(Ink.muted) }
                            DitherRule()
                            Mark(symbol: showArchived || !find.isEmpty ? "chevron.down" : "chevron.right")
                        }
                        .frame(minHeight: 32)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    .accessibilityLabel("Archived, \(project.archived.count) chats")
                    if showArchived || !find.isEmpty {
                        ForEach(shown(project.archived)) { c in row(c) }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Ink.surface)
        .navigationTitle(project.name)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $find, prompt: "Search chats")
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text(project.name).font(Face.line.weight(.medium)).foregroundStyle(Ink.fg)
                    Text(project.machine.name).font(Face.micro).foregroundStyle(Ink.muted)
                }
                .accessibilityElement(children: .combine)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { model.path.append(.chat(project.address, project.newID())) } label: { Image(systemName: "square.and.pencil") }
                    .accessibilityLabel("New chat")
            }
        }
        .overlay {
            if project.ready && project.chats.isEmpty {
                VStack(spacing: 12) {
                    Sunrise().frame(width: 200, height: 70)
                    Text("No chats here yet").font(Face.line).foregroundStyle(Ink.muted)
                    Button("New Chat") { model.path.append(.chat(project.address, project.newID())) }.buttonStyle(.final(.primary))
                }
            }
        }
        .alert("Rename Chat", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Title", text: $title)
            Button("Rename") { if let c = renaming { project.rename(c.id, title) }; renaming = nil }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .refreshable { project.retry() }
    }

    @ViewBuilder private func row(_ c: Chat) -> some View {
        NavigationLink(value: Route.chat(project.address, c.id)) { ChatRow(chat: c, model: project.label(c.pick.isEmpty ? c.model : c.pick)) }
            .listRowBackground(Ink.surface)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: Space.column, bottom: 0, trailing: Space.column))
            .simultaneousGesture(TapGesture().onEnded { if c.archived { project.unarchive(c.id) } })
            .swipeActions(edge: .trailing) {
                if c.archived {
                    Button("Unarchive", systemImage: "arrow.uturn.backward") { project.unarchive(c.id) }
                } else {
                    Button("Archive", systemImage: "archivebox") { withAnimation(Motion.room) { project.archive(c.id) } }.tint(Ink.muted)
                }
            }
            .swipeActions(edge: .leading) {
                Button("Rename", systemImage: "pencil") { title = c.title; renaming = c }.tint(Ink.button)
            }
            .contextMenu {
                Button("Rename", systemImage: "pencil") { title = c.title; renaming = c }
                if c.archived { Button("Unarchive", systemImage: "arrow.uturn.backward") { project.unarchive(c.id) } }
                else { Button("Archive", systemImage: "archivebox") { project.archive(c.id) } }
            }
    }

    /// Chats whose title or words hold what is typed.
    private func shown(_ list: [Chat]) -> [Chat] {
        let f = find.trimmingCharacters(in: .whitespaces).lowercased()
        guard !f.isEmpty else { return list }
        return list.filter { c in c.title.lowercased().contains(f) || c.items.contains { $0.text.lowercased().contains(f) } }
    }
}

/// One chat in the list: its title, a branch glyph for a worktree chat, and at its end its status
/// (working, finished unseen, failed) or how long ago it was last active.
struct ChatRow: View {
    var chat: Chat
    var model: String

    var body: some View {
        HStack(spacing: 10) {
            if !chat.branch.isEmpty { Image(systemName: "arrow.triangle.branch").font(.system(size: 13)).foregroundStyle(Ink.muted).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: 2) {
                Text(chat.title).font(Face.row).foregroundStyle(Ink.fg).lineLimit(1)
                Text(meta).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1)
            }
            Spacer(minLength: 8)
            Status(chat: chat)
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// The second line: the model, and a worktree's branch.
    private var meta: String {
        var parts = [chat.pick.isEmpty && chat.model.isEmpty ? chat.agent.title : model]
        if !chat.branch.isEmpty { parts.append(chat.branch) }
        if chat.archived { parts.append("Archived") }
        return parts.joined(separator: " · ")
    }
}

/// A chat's status slot: the spinner while it works, the done dot finished unseen, the failed
/// mark, else how long ago. A chat that stops working settles through a dithered morph.
struct Status: View {
    var chat: Chat
    var body: some View {
        let state = chat.busy ? 0 : chat.failed ? 2 : chat.unread ? 1 : 3
        Stepped(value: state, steps: Motion.morphSteps) { step, before in
            Group {
                if let step, before == 0, state != 0 {
                    Morph(from: Glyph.ring, to: state == 2 ? Glyph.failed : state == 1 ? Glyph.dot : Glyph.check, p: morphAt(step), ink: state == 2 ? Ink.destructive : state == 1 ? Ink.done : Ink.muted, scale: 1)
                } else if chat.busy { Spinner() }
                else if chat.failed { FailedMark() }
                else if chat.unread { DoneDot() }
                else if let a = chat.active { TimelineView(.periodic(from: .now, by: 30)) { t in Text(ago(a, now: t.date)).font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.muted) } }
            }
            .frame(minWidth: 24, alignment: .trailing)
        }
    }
}
