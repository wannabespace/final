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
    /// How the list is arranged, as the Mac keeps it (`Arrangement`), one for every list.
    @AppStorage("arrangement") private var arranged = Arrangement().text
    /// The bots whose subagents are open under them (`unfolded`).
    @AppStorage("unfolded") private var opened = ""

    /// The chats not archived under the labels of their groups (`shelves`).
    private var groups: [(String, [Chat])] {
        let all = shown(project.listed)
        let names = projectNames(all, machine: { _ in nil })
        return shelves(all, Arrangement(arranged), model: { project.label($0) }, place: { names[projectKey($0)] ?? "" })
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
                } header: { if !g.0.isEmpty { SectionLabel(text: g.0).padding(.top, 10) } }
            }
            if !project.archived.isEmpty {
                Section {
                    ArchivedHeader(count: project.archived.count, open: $showArchived, finding: !find.isEmpty)
                    if showArchived || !find.isEmpty {
                        ForEach(shown(project.archived)) { c in row(c) }
                    }
                }
            }
        }
        .modifier(Reordered(order: groups.flatMap { $0.1.map(\.id) } + project.bots.map(\.id), finding: !find.isEmpty))
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Ink.surface)
        .navigationTitle(project.name)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $find, prompt: "Search chats")
        .onChange(of: find) { _, f in project.search(f) }
        // Which of the rows' worktrees are gone, asked once for all of them (`Script.goneAll`).
        .task(id: Set(project.chats.filter(\.inWorktree).map(\.cwd))) { await project.machine.lookGone(project.chats.filter(\.inWorktree).map(\.cwd)) }
        #if DEBUG
        .onChange(of: Debug.Inject.shared.count) {
            let l = Debug.Inject.shared.line
            if l.hasPrefix("search ") { find = String(l.dropFirst(7)) }
            if l.hasPrefix("archive ") { project.archive(String(l.dropFirst(8))) }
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
            ToolbarItem(placement: .topBarTrailing) { ArrangeMenu(text: $arranged) }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("New Chat", systemImage: "square.and.pencil") { model.go(.chat(project.address, project.newID())) }
                    Button("New Agent", systemImage: "person.crop.square") { newBot() }
                } label: { Image(systemName: "square.and.pencil") } primaryAction: {
                    model.go(.chat(project.address, project.newID()))
                }
                .accessibilityLabel("New chat")
                .keyboardShortcut("n")
            }
        }
        .overlay {
            if project.ready && project.chats.isEmpty {
                VStack(spacing: 12) {
                    Sunrise().frame(width: 200, height: 70)
                    Text("No chats here yet").font(Face.line).foregroundStyle(Ink.muted)
                    Button("New Chat") { model.go(.chat(project.address, project.newID())) }.buttonStyle(.final(.primary))
                }
            } else if !find.isEmpty && shown(project.bots + project.listed + project.archived).isEmpty && !project.looking(find) { NoneFound(find: find) }
        }
        .alert(renaming?.isBot == true ? "Rename Agent" : "Rename Chat", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(renaming?.isBot == true ? "Name" : "Title", text: $title)
            Button("Rename") { if let c = renaming { project.rename(c.id, title) }; renaming = nil }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .refreshable { project.retry() }
    }

    @ViewBuilder private func row(_ c: Chat, indent: CGFloat = 0) -> some View {
        ChatLink(project: project, id: c.id) { ChatRow(chat: c, model: project.label(c), arranged: Arrangement(arranged), place: rowPlace(c, Arrangement(arranged), many: manyStarts(project.listed), machine: nil, gone: project.machine.gone.contains(c.cwd)), needsYou: project.needsYou(c), found: project.foundIn(c, find)) }
            .listRowBackground(Ink.surface)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: Space.column + indent, bottom: 0, trailing: Space.column))
            .swipeActions(edge: .trailing) {
                if c.archived {
                    Button("Unarchive", systemImage: "arrow.uturn.backward") { project.unarchive(c.id) }
                } else {
                    Button("Archive", systemImage: "archivebox") { moving { project.archive(c.id) } }.tint(Ink.muted)
                }
            }
            .swipeActions(edge: .leading) {
                if project.canResume(c.id) { Button("Continue", systemImage: "play.fill") { project.resume(c.id) }.tint(Ink.button) }
                Button("Rename", systemImage: "pencil") { title = c.title; renaming = c }.tint(Ink.button)
            }
            .contextMenu {
                if project.canResume(c.id) { Button("Continue", systemImage: "play.fill") { project.resume(c.id) } }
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
        model.go(.chat(project.address, id))
    }

    /// Bots come first: each with what it started under it once the person opens it (`under`).
    @ViewBuilder private var bots: some View {
        Section {
            ForEach(shown(project.bots)) { b in
                ChatLink(project: project, id: b.id) { BotRow(bot: b, project: project, open: unfolded(opened, b.id)) { moving { opened = folding(opened, b.id) } } }
                    .listRowBackground(Ink.surface).listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: Space.column, bottom: 0, trailing: Space.column))
                    .swipeActions(edge: .trailing) {
                        Button("Archive", systemImage: "archivebox") { moving { project.archive(b.id) } }.tint(Ink.muted)
                    }
                    .swipeActions(edge: .leading) {
                        if project.canResume(b.id) { Button("Continue", systemImage: "play.fill") { project.resume(b.id) }.tint(Ink.button) }
                        Button("Rename", systemImage: "pencil") { title = b.title; renaming = b }.tint(Ink.button)
                    }
                    .contextMenu {
                        if project.canResume(b.id) { Button("Continue", systemImage: "play.fill") { project.resume(b.id) } }
                        Button("Rename", systemImage: "pencil") { title = b.title; renaming = b }
                        Button("New Avatar", systemImage: "shuffle") { project.shuffle(b.id, freshSeed()) }
                        Button("Archive", systemImage: "archivebox") { project.archive(b.id) }
                    }
                if unfolded(opened, b.id) { ForEach(project.under(b.id)) { k in row(k, indent: 34) } }
            }
        } header: {
            HStack {
                SectionLabel(text: "Agents")
                Button(action: newBot) { Mark(symbol: "plus", side: Tall.mini).contentShape(Finger()) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("New agent")
            }
            .padding(.top, 10)
        }
    }

    /// Chats whose title or words hold what is typed.
    /// What the server finds answers for the chats this device holds only as rows.
    private func shown(_ list: [Chat]) -> [Chat] { find.isEmpty ? list : list.filter { project.matches($0, find) } }
}

/// What a search says in place of a list with nothing in it, the typed cut before its closing quote.
struct NoneFound: View {
    var find: String

    var body: some View {
        Text("Nothing for “\(find.trimmingCharacters(in: .whitespaces))”").font(Face.line).foregroundStyle(Ink.muted)
            .lineLimit(1).truncationMode(.middle).padding(.horizontal, Space.column)
    }
}

/// A list whose rows come, go and change places moving, but for its first rows and what a search finds: those are
/// there at once.
struct Reordered: ViewModifier {
    var order: [String]
    var finding: Bool
    @State private var was: [String] = []
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        let now = finding ? [] : order
        content.animation(still || was.isEmpty || now.isEmpty ? nil : Motion.room, value: now)
            .onChange(of: now, initial: true) { was = now }
    }
}

/// A chat's row as a control: a level over the list, or where there are two columns the chat beside it,
/// its row marked while it is open there.
struct ChatLink<Label: View>: View {
    var project: Project
    var id: String
    @ViewBuilder var label: Label
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.wide { Button { model.go(.chat(project.address, id)) } label: { label.openMark(model.beside(project.machine.id, id)) }.buttonStyle(RowStyle()) }
        else { NavigationLink(value: Route.chat(project.address, id)) { label } }
    }
}

extension View {
    /// The row of the chat open beside the list: `selected`, a little wider than its words.
    func openMark(_ on: Bool) -> some View {
        background { if on { Notched().fill(Ink.selected).padding(.horizontal, -Space.inset) } }
            .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The Archived section's head: its count and a rule, a tap on which folds it (open while a
/// search finds in it).
struct ArchivedHeader: View {
    var count: Int
    @Binding var open: Bool
    var finding = false

    var body: some View {
        Button {
            moving { open.toggle() }
        } label: {
            HStack(spacing: 8) {
                Text("ARCHIVED").font(Face.micro).foregroundStyle(Ink.muted).lineLimit(1).fixedSize()
                Roll(value: count) { Text("\(count)").font(Face.micro.monospacedDigit()).foregroundStyle(Ink.muted) }
                DitherRule()
                Mark(symbol: open || finding ? "chevron.down" : "chevron.right")
            }
            .frame(minHeight: Space.label).contentShape(Finger())
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear).listRowSeparator(.hidden)
        .accessibilityLabel("Archived, \(count) chats")
    }
}

/// One chat in the list, two lines (the Mac's `chat_row_in`): the title with its status slot at the
/// end, then what the arrangement shows of the model, the time and a worktree's branch.
struct ChatRow: View {
    var chat: Chat
    var model: String
    var arranged: Arrangement
    /// Where it is from (`rowPlace`), "" when the row does not say it.
    var place = ""
    /// Its last turn ended asking the person, unseen (`Project.needsYou`): the time says so, as
    /// the Mac's row does, with how long ago after it.
    var needsYou = false
    /// The line a search found it in, in place of its second line (`Project.foundIn`).
    var found = ""

    /// What its second line shows: no model inside a model's own group (`row_meta`).
    private var showsModel: Bool { arranged.showModel && arranged.group != .model }
    private var showsLine: Bool { !found.isEmpty || showsModel || arranged.showTime || !place.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(chat.title).font(Face.row).foregroundStyle(Ink.fg).lineLimit(1)
                Spacer(minLength: 8)
                Status(chat: chat).frame(width: 22, alignment: .trailing)
            }
            if !found.isEmpty {
                Text(found).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1)
            } else if showsLine {
                TimelineView(.periodic(from: .now, by: chat.busy ? 1 : 30)) { t in
                    HStack(spacing: 6) {
                        if showsModel {
                            Mark(symbol: chat.agent.symbol, ink: Ink.muted)
                            Text(model).lineLimit(1)
                        }
                        if let held = chat.heldWords(now: t.date) {
                            Text(held).monospacedDigit().lineLimit(1).layoutPriority(1)
                        } else if arranged.showTime && needsYou {
                            Text("\(Text("Needs you").foregroundStyle(Ink.fg))\(chat.active.map { " · " + ago($0, now: t.date) } ?? "")").monospacedDigit().lineLimit(1).layoutPriority(1)
                        } else if arranged.showTime, let when = time(t.date) { Text(when).monospacedDigit().layoutPriority(1) }
                        if !place.isEmpty {
                            Image(systemName: place == "Removed" ? "folder.badge.minus" : "folder").font(.system(size: 11))
                            Text(place).lineLimit(1).truncationMode(.middle)
                        }
                    }
                    .font(Face.secondary).foregroundStyle(Ink.muted)
                }
            }
        }
        .frame(minHeight: showsLine ? Space.tall : Space.row)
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
    let cal = Calendar.current
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US")
    let day = cal.isDateInToday(d) ? "'Today'" : cal.isDateInYesterday(d) ? "'Yesterday'" : cal.component(.year, from: d) == cal.component(.year, from: Date()) ? "MMM d" : "MMM d, yyyy"
    f.dateFormat = day + " 'at' HH:mm"
    return f.string(from: d)
}

/// A chat's status slot: the spinner while it works, the stop square once the person stopped it, the done dot finished unseen, the failed
/// mark, else how long ago. A chat that stops working settles through a dithered morph.
struct Status: View {
    var chat: Chat
    var body: some View {
        let state = chat.busy ? 0 : chat.failed ? 2 : chat.unread && !chat.stoppedShort ? 1 : 3
        Stepped(value: state, steps: Motion.morphSteps) { step, before in
            Group {
                if let step, before == 0, state != 0 {
                    Morph(from: Glyph.ring, to: state == 2 ? Glyph.failed : state == 1 ? Glyph.dot : Glyph.check, p: morphAt(step), ink: state == 2 ? Ink.destructive : state == 1 ? Ink.done : Ink.muted, scale: 1)
                } else if chat.busy { Spinner() }
                else if chat.failed { FailedMark() }
                else if chat.stoppedShort { BitmapView(bits: Glyph.stop, ink: Ink.muted, scale: 1.5).accessibilityLabel("Stopped") }
                else if chat.unread { DoneDot() }
            }
        }
    }
}

/// The list's Group by, Sort by and Show, as the Mac's arrangement has them, kept as its text.
struct ArrangeMenu: View {
    @Binding var text: String

    var body: some View {
        let a = Arrangement(text)
        Menu {
            Picker("Group by", selection: Binding(get: { a.group }, set: { var b = a; b.group = $0; text = b.text })) {
                Text("Date").tag(Arrangement.Group.date)
                Text("Model").tag(Arrangement.Group.model)
                Text("Project").tag(Arrangement.Group.place)
                Text("None").tag(Arrangement.Group.none)
            }
            .pickerStyle(.menu)
            Picker("Sort by", selection: Binding(get: { a.created }, set: { var b = a; b.created = $0; text = b.text })) {
                Text("Last Activity").tag(false)
                Text("Created").tag(true)
            }
            .pickerStyle(.menu)
            Section("Show") {
                Toggle("Model", isOn: Binding(get: { a.showModel }, set: { var b = a; b.showModel = $0; text = b.text }))
                Toggle("Time", isOn: Binding(get: { a.showTime }, set: { var b = a; b.showTime = $0; text = b.text }))
                Toggle("Project", isOn: Binding(get: { a.showPlace }, set: { var b = a; b.showPlace = $0; text = b.text }))
            }
        } label: { Image(systemName: "line.3.horizontal.decrease") }
        .accessibilityLabel("Group and sort chats")
    }
}
