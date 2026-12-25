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
    /// How the list is arranged, as the Mac keeps it: "date active show=model,time,place".
    @AppStorage("list") private var arrangement = "date active show=model,time,place"

    private var groupBy: String { arrangement.split(separator: " ").first.map(String.init) ?? "date" }
    private var sortBy: String { arrangement.split(separator: " ").count > 1 ? String(arrangement.split(separator: " ")[1]) : "active" }
    private var shows: Set<String> { Set((arrangement.components(separatedBy: "show=").last ?? "").split(separator: ",").map(String.init)) }
    private func arrange(group: String? = nil, sort: String? = nil, toggle: String? = nil) {
        var s = shows
        if let t = toggle { if s.contains(t) { s.remove(t) } else { s.insert(t) } }
        arrangement = "\(group ?? groupBy) \(sort ?? sortBy) show=" + ["model", "time", "place"].filter { s.contains($0) }.joined(separator: ",")
    }

    /// The chats not archived, in groups: by day (of last activity, or of starting under Created),
    /// by model, or one group; newest first inside each, a group where its first chat falls.
    private var groups: [(String, [Chat])] {
        let when = { (c: Chat) in (sortBy == "created" ? c.started : c.active) ?? c.active ?? .distantPast }
        let list = shown(project.listed).sorted { when($0) > when($1) }
        var out: [(String, [Chat])] = []
        for c in list {
            let key = groupBy == "date" ? dayGroup(when(c)) : groupBy == "model" ? project.label(c.pick.isEmpty ? c.model : c.pick) : "Chats"
            if let i = out.firstIndex(where: { $0.0 == key }) { out[i].1.append(c) } else { out.append((key, [c])) }
        }
        return out
    }

    var body: some View {
        List {
            if project.state != .joined {
                LinkNote(state: project.state, machine: project.machine) { project.retry() }
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            if !project.note.isEmpty {
                // What the server's start did to its store, till it is closed (`store`).
                AlertCard(kind: .info, title: "\(project.machine.name)'s chats", detail: project.note) {
                    Button("Close") { project.closeNote() }.buttonStyle(.final(.outline, small: true))
                }
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            if find.isEmpty || !shown(project.bots).isEmpty { bots }
            ForEach(groups, id: \.0) { g in
                Section {
                    ForEach(g.1) { c in row(c) }
                } header: { SectionLabel(text: g.0).padding(.top, 10) }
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
        .onChange(of: find) { _, f in project.search(f) }
        #if DEBUG
        .onChange(of: Debug.Inject.shared.count) {
            let l = Debug.Inject.shared.line
            if l.hasPrefix("search ") { find = String(l.dropFirst(7)) }
        }
        #endif
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text(project.name).font(Face.line.weight(.medium)).foregroundStyle(Ink.fg)
                    Text(project.machine.name).font(Face.micro).foregroundStyle(Ink.muted)
                }
                .accessibilityElement(children: .combine)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Group by", selection: Binding(get: { groupBy }, set: { arrange(group: $0) })) {
                        Text("Date").tag("date"); Text("Model").tag("model"); Text("None").tag("none")
                    }
                    .pickerStyle(.menu)
                    Picker("Sort by", selection: Binding(get: { sortBy }, set: { arrange(sort: $0) })) {
                        Text("Last Activity").tag("active"); Text("Created").tag("created")
                    }
                    .pickerStyle(.menu)
                    Section("Show") {
                        Toggle("Model", isOn: Binding(get: { shows.contains("model") }, set: { _ in arrange(toggle: "model") }))
                        Toggle("Time", isOn: Binding(get: { shows.contains("time") }, set: { _ in arrange(toggle: "time") }))
                        Toggle("Worktree", isOn: Binding(get: { shows.contains("place") }, set: { _ in arrange(toggle: "place") }))
                    }
                } label: { Image(systemName: "line.3.horizontal.decrease") }
                .accessibilityLabel("Group and sort chats")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("New Chat", systemImage: "square.and.pencil") { model.path.append(.chat(project.address, project.newID())) }
                    Button("New Bot", systemImage: "person.crop.square") { newBot() }
                } label: { Image(systemName: "square.and.pencil") } primaryAction: {
                    model.path.append(.chat(project.address, project.newID()))
                }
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

    @ViewBuilder private func row(_ c: Chat, indent: CGFloat = 0) -> some View {
        NavigationLink(value: Route.chat(project.address, c.id)) { ChatRow(chat: c, model: project.label(c.pick.isEmpty ? c.model : c.pick), shows: groupBy == "model" ? shows.subtracting(["model"]) : shows) }
            .listRowBackground(Ink.surface)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: Space.column + indent, bottom: 0, trailing: Space.column))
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
                Section {
                    if let a = c.active { Text("Last active " + exact(a)) }
                    if let s = c.started { Text("Started " + exact(s)) }
                }
            }
    }

    private func newBot() {
        let id = project.newBot(freshSeed())
        model.path.append(.chat(project.address, id))
    }

    /// Bots come first: each with what it started that works, has news or failed under it.
    @ViewBuilder private var bots: some View {
        Section {
            if project.bots.isEmpty {
                Button(action: newBot) {
                    // The Mac's invitation: the face that stands for a bot not made yet (`BOT_HINT_SEED`).
                    HStack(spacing: Scale.space5) {
                        Avatar(seed: 7, side: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("New bot").font(Face.row).foregroundStyle(Ink.fg)
                            Text("Takes tasks, starts agents").font(Face.secondary).foregroundStyle(Ink.muted)
                        }
                    }
                    .frame(minHeight: 56)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("New bot: it takes tasks and starts agents")
                }
                .buttonStyle(.plain)
                .listRowBackground(Ink.surface).listRowSeparator(.hidden)
            }
            ForEach(shown(project.bots)) { b in
                NavigationLink(value: Route.chat(project.address, b.id)) { BotRow(bot: b, project: project) }
                    .listRowBackground(Ink.surface).listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: Space.column, bottom: 0, trailing: Space.column))
                    .swipeActions(edge: .trailing) {
                        Button("Archive", systemImage: "archivebox") { withAnimation(Motion.room) { project.archive(b.id) } }.tint(Ink.muted)
                    }
                    .contextMenu {
                        Button("Rename", systemImage: "pencil") { title = b.title; renaming = b }
                        Button("New Avatar", systemImage: "shuffle") { project.shuffle(b.id, freshSeed()) }
                        Button("Archive", systemImage: "archivebox") { project.archive(b.id) }
                    }
                ForEach(project.under(b.id)) { k in
                    row(k, indent: 34)
                }
            }
        } header: {
            HStack {
                SectionLabel(text: "Bots")
                Button(action: newBot) { Mark(symbol: "plus", side: 28) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("New bot")
            }
            .padding(.top, 10)
        }
    }

    /// Chats whose title or words hold what is typed.
    /// What the server finds answers for the chats this device holds only as rows.
    private func shown(_ list: [Chat]) -> [Chat] { find.isEmpty ? list : list.filter { project.matches($0, find) } }
}

/// One chat in the list, two lines (the Mac's `chat_row`): the title with its status slot at the
/// end, then what the arrangement shows of the model, the time and a worktree's branch.
struct ChatRow: View {
    var chat: Chat
    var model: String
    var shows: Set<String>
    /// Where it is from, for a list of several machines (`Chat.whereFrom`): in place of the branch.
    var place = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(chat.title).font(Face.row).foregroundStyle(Ink.fg).lineLimit(1)
                Spacer(minLength: 8)
                Status(chat: chat).frame(width: 22, alignment: .trailing)
            }
            if !shows.isEmpty {
                TimelineView(.periodic(from: .now, by: chat.busy ? 1 : 30)) { t in
                    HStack(spacing: 6) {
                        if shows.contains("model") {
                            Mark(symbol: chat.agent.symbol, ink: Ink.muted)
                            Text(model).lineLimit(1)
                        }
                        if shows.contains("time"), let when = time(t.date) { Text(when).monospacedDigit().layoutPriority(1) }
                        if shows.contains("place"), !place.isEmpty {
                            Text(place).lineLimit(1).truncationMode(.middle)
                        } else if shows.contains("place"), !chat.branch.isEmpty {
                            Image(systemName: "arrow.triangle.branch").font(.system(size: 11))
                            Text(chat.branch).lineLimit(1).truncationMode(.middle)
                        }
                    }
                    .font(Face.secondary).foregroundStyle(Ink.muted)
                }
            }
        }
        .frame(minHeight: shows.isEmpty ? 44 : 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// How long ago it was last active, or while it works how long it has worked.
    private func time(_ now: Date) -> String? {
        if chat.busy, let s = chat.since { return duration(Int(now.timeIntervalSince(s) * 1000)) }
        return chat.active.map { ago($0, now: now) }
    }
}

/// "Today at 14:05", "Dec 20 at 09:12": the row's menu says when exactly.
func exact(_ d: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US")
    f.dateFormat = "HH:mm"
    let cal = Calendar.current
    let day: String
    if cal.isDateInToday(d) { day = "Today" } else if cal.isDateInYesterday(d) { day = "Yesterday" } else {
        let g = DateFormatter()
        g.locale = Locale(identifier: "en_US")
        g.dateFormat = cal.component(.year, from: d) == cal.component(.year, from: Date()) ? "MMM d" : "MMM d, yyyy"
        day = g.string(from: d)
    }
    return day + " at " + f.string(from: d)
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
            }

        }
    }
}
