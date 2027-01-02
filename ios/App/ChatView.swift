import SwiftUI
import FinalKit
import CryptoKit

/// One piece of the transcript as the screen shows it.
enum Piece: Identifiable {
    case user(Item)
    /// A reply, with the card it ends on when it asks with answers to pick from (`Chat.card`).
    case reply(Item, Asking?, Shown)
    /// Part `n` of a long reply, laid out on its own (`replyParts`).
    case part(Item, Int, String, Shown)
    case thought(Item)
    case run([Item])
    case notice(Item)
    case error(Item)
    case wake(Item)
    case carry(Item)
    case footer(turn: Int, reply: String, worked: String, commits: [Commit], coming: Bool)

    var id: String {
        switch self {
        case let .user(i), let .reply(i, _, _), let .thought(i), let .notice(i), let .error(i), let .wake(i), let .carry(i): "\(i.id)"
        case let .part(i, n, _, _): "\(i.id).\(n)"
        case let .run(items): "run\(items[0].id)"
        case let .footer(turn, _, _, _, _): "foot\(turn)"
        }
    }
}

/// Which of a reply's blocks show: the first `count`, those from `fresh` on fading in as they come.
struct Shown { var count = Int.max, fresh = Int.max, coming = false }

/// How the live reply comes in (`Reveal.revealed`): its item, how many of its `all` blocks show,
/// and the first that fades in.
struct Showing { var item: Int, shown: Int, fresh: Int, all: Int }

/// The transcript as pieces: commands in a row (and the reasoning between them) are one run; a
/// turn that ended gets its footer. The live reply (`show`) has only its blocks that came, and its
/// card and the footer wait for the last of them.
func pieces(_ chat: Chat, show: Showing? = nil) -> [Piece] {
    var out: [Piece] = []
    var run: [Item] = []
    var reply = "", turn = 0, open = false, worked = ""
    var tools: [Item] = []
    let held = show.map { $0.shown < $0.all } ?? false, coming = show.map { $0.fresh < $0.all } ?? false
    func flushRun() { if !run.isEmpty { out.append(.run(run)); run = [] } }
    // The live reply is the last turn's: no foot before it waits on it.
    func foot(last: Bool = false) {
        // The commits its commands said they made, once the turn has ended (`turn_commits`).
        if open && !(held && last) && (!reply.isEmpty || !worked.isEmpty) { out.append(.footer(turn: turn, reply: reply, worked: worked, commits: worked.isEmpty ? [] : turnCommits(tools), coming: coming && last)) }
        reply = ""; open = false; worked = ""; tools = []
    }
    // A hand-over being written shows only as its row (`Chat.in_carry`).
    let writing = chat.handing ? chat.items.lastIndex { $0.kind == .carry } ?? Int.max : Int.max
    for (n, it) in chat.items.enumerated() {
        if n > writing, it.kind == .assistant || it.kind == .thinking { continue }
        switch it.kind {
        case .tool:
            run.append(it); tools.append(it)
            continue
        case .thinking where !run.isEmpty:
            run.append(it)
            continue
        default: break
        }
        flushRun()
        switch it.kind {
        case .user: foot(); turn += 1; open = true; out.append(.user(it))
        case .assistant:
            reply = it.text
            let s = show?.item == n ? show : nil
            // Nothing whole yet: the working line under it says it is being written.
            if let s, s.shown == 0 { continue }
            // A reply that ends on a card is laid out whole, its card after its prose.
            // A long paragraph being written comes a sentence at a time (`replyText`).
            var it = it
            if s != nil { it.text = replyText(chat, n) }
            let card = s.map { $0.shown < $0.all } == true ? nil : chat.card(n), parts = replyParts(it.text)
            if parts.count > 1 && card == nil {
                var at = 0
                for (k, p) in parts.enumerated() {
                    let part = s.map { Shown(count: $0.shown - at, fresh: $0.fresh - at) } ?? Shown()
                    if part.count <= 0 { break }
                    if s != nil { at += revealCount(parseMarkdown(p)) }
                    out.append(.part(it, k, p, part))
                }
            } else {
                out.append(.reply(it, card, s.map { Shown(count: $0.shown, fresh: $0.fresh, coming: coming) } ?? Shown()))
            }
        case .thinking: out.append(.thought(it))
        case .notice where it.text.hasPrefix("Worked for"): worked = it.text
        case .notice: out.append(.notice(it))
        case .error: out.append(.error(it))
        case .wake: foot(); turn += 1; open = true; if it.detail != "carried" { out.append(.wake(it)) }
        case .carry: foot(); out.append(.carry(it))
        case .tool: break
        }
    }
    flushRun()
    if !chat.busy || chat.setsOut { foot(last: true) }
    return out
}

/// What changes the rows of chat `c`'s transcript: a row come or gone, a call or thought ended, its
/// work ended, a block of its reply whole. Text coming within a row is none of it.
func growKey(_ c: Chat) -> String {
    "\(c.items.count) \(c.items.filter(\.done).count) \(c.busy) \(c.items.last.map { sentencesEnd($0.text) } ?? 0)"
}

/// A chat: its transcript, the composer floating over its foot, the meter in the bar.
struct ChatView: View {
    let project: Project
    let id: String
    @Environment(AppModel.self) private var model
    @State private var sheet: Sheet?
    @State private var jobs: [Job] = []
    @State private var atEnd = true
    @State private var endSeen = true
    @State private var phase = ScrollPhase.idle
    /// The piece on top as earlier turns were asked for, kept in place once they come.
    @State private var anchor: String?
    /// Bumped when the screen puts text in the draft, so the composer reads it.
    @State private var handed = 0
    /// Bumped when a question's card asks for the person's own words, so the composer takes the keyboard.
    @State private var typing = 0
    /// Its worktree was removed (asked of the machine as it opens: `Script.goneAll`).
    @State private var gone = false
    /// How the live reply's blocks come in, and a beat a step, while they cascade.
    @State private var reveal = Reveal(step: Double(Motion.stepMs) / 1000, most: Motion.revealSteps)
    @State private var tick = 0
    /// How tall an empty chat is over its composer.
    @State private var above: CGFloat = 0
    /// How tall the scroll has its rows: on its way to `rows` as something comes at the end, so they are lifted
    /// there and not put there.
    @State private var tall: CGFloat?
    /// When its rows last came anew, and when something in them last opened under a tap.
    @State private var opened = Date()
    @State private var turned = Date.distantPast
    @Environment(\.accessibilityReduceMotion) private var still

    enum Sheet: Identifiable {
        case tool(Item), meter, models, place, agents, folders, schedules, select(String)
        var id: String {
            if case let .tool(i) = self { return "tool\(i.id)" }
            if case .select = self { return "select" }
            return "\(self)"
        }
    }

    var chat: Chat? { project.chat(id) }

    var body: some View {
        let c = chat
        let coming = c == nil && !project.ready && !project.isNew(id)
        // No Group: what is put on one is put on each of its branches, and the composer would be another view in each.
        ZStack {
            if let c, !c.blank {
                transcript(c)
            } else if coming {
                // A chat of the server's opened before its rows came (a banner tapped as the app
                // starts): it says it is coming, not that it is new.
                VStack(spacing: 18) {
                    if case .failed = project.state { Color.clear.frame(height: 12) } else { Pending(text: "Opening chat").frame(maxWidth: .infinity).padding(.top, 120) }
                    LinkNote(state: project.state, machine: project.machine) { project.retry() }
                    Spacer()
                }
                .padding(.horizontal, Space.column)
            } else {
                EmptyChat(project: project, id: id, sheet: $sheet, tall: $above)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if !coming { foot(c) } }
        .background(Ink.body)
        #if DEBUG
        .onChange(of: Debug.Inject.shared.count) {
            let l = Debug.Inject.shared.line
            if l.hasPrefix("sheet "), let s = ["agents": Sheet.agents, "folders": .folders, "schedules": .schedules, "meter": .meter, "models": .models, "place": .place][String(l.dropFirst(6))] { show(s) }
            if l.hasPrefix("botfolder ") {
                let w = l.split(separator: " ", maxSplits: 2).map(String.init)
                if w.count == 3, let op = ["first": FolderOp.first, "add": .add, "remove": .remove][w[1]] { project.botFolder(id, op, w[2]) }
            }
            if l.hasPrefix("unschedule "), let n = Int(l.dropFirst(11)) { project.unschedule(id, n) }
            if l.hasPrefix("quote ") { say(.quote(String(l.dropFirst(6)))) }
            if l == "tool", let t = chat?.items.last(where: { $0.kind == .tool }) { sheet = .tool(t) }
            if l.hasPrefix("tappath ") { tapped = (String(l.dropFirst(8)), 0) }
            // `openpath <path>`: Open in that tap's list.
            if l.hasPrefix("openpath ") { bring(String(l.dropFirst(9))) }
            if l.hasPrefix("again ") { say(.again(String(l.dropFirst(6)))) }
            if l.hasPrefix("selecttext ") { say(.select(String(l.dropFirst(11)).replacingOccurrences(of: "\\n", with: "\n"))) }
            if l.hasPrefix("where ") { sheet = nil; model.move(project, id, to: project.machine.remote.at(String(l.dropFirst(6)))) }
        }
        #endif
        .navigationTitle(c?.blank == false ? c!.title : "New Chat")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { header(c) }
            if let c, !c.blank {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if c.isBot { Button("New Avatar", systemImage: "shuffle") { project.shuffle(id, freshSeed()) } }
                        Button("Context", systemImage: "gauge.with.dots.needle.33percent") { sheet = .meter }
                        Button("Rename", systemImage: "pencil") { rename = c.title; renaming = true }
                        Button(c.archived ? "Unarchive" : "Archive", systemImage: "archivebox") { c.archived ? project.unarchive(id) : project.archive(id) }
                    } label: { Image(systemName: "ellipsis") }
                    .accessibilityLabel("More")
                }
            }
        }
        .alert(c?.isBot == true ? "Rename Agent" : "Rename Chat", isPresented: $renaming) {
            TextField(c?.isBot == true ? "Name" : "Title", text: $rename)
            Button("Rename") { project.rename(id, rename) }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(item: $sheet) { s in
            switch s {
            case let .tool(i): ToolSheet(item: i)
            case .meter: MeterSheet(project: project, id: id)
            case .models: ModelPicker(project: project, id: id) { otherAgent($0) }
            case .place: PlacePicker(project: project, id: id)
            case .agents: AgentsSheet(project: project, bot: id) { kid in
                sheet = nil
                model.path.append(.chat(project.address, kid))
            }
            case .folders: FoldersSheet(project: project, id: id)
            case .schedules: Schedules(project: project, id: id)
            case let .select(text): SelectSheet(text: text) { sheet = nil; toDraft($0, quoted: true) }
            }
        }
        .onAppear {
            project.show(id)
            // A queued message taken back to edit is the draft again, ahead of what is there.
            project.gaveBack = { chat, q in
                let key = project.address + "#" + chat
                var d = Kept.draft(key)
                d.text = d.text.isEmpty ? q.text : q.text + "\n\n" + d.text
                d.images = q.images + d.images
                Kept.setDraft(key, d)
                handed += 1
            }
            if let s = Debug.pendingSheet {
                Debug.pendingSheet = nil
                Task { try? await Task.sleep(for: .milliseconds(600)); sheet = ["models": .models, "place": .place, "meter": .meter][s] }
            }
        }
        .onDisappear { if project.watching == id { project.watching = nil } }
        .onChange(of: chat?.unread) { _, now in if now == true && model.active { project.seen(id) } }
        // A chat its server does not have (gone since the app last ran, or a new one never sent)
        // goes back to the list it is in.
        .onChange(of: project.ready, initial: true) { _, ready in
            if ready, chat == nil, !project.isNew(id), model.path.last == .chat(project.address, id) { model.path.removeLast() }
        }
        .task(id: chat?.busy) { await loadJobs() }
    }

    @State private var renaming = false
    @State private var rename = ""
    /// A path tapped in a reply, with its line: Open, Copy Path or Quote.
    @State private var tapped: (String, Int)?
    /// The file of a path tapped, opened as one a reply shows.
    @State private var shown: PictureRef?

    private func bring(_ path: String) {
        tapped = nil
        shown = PictureRef(machine: chat.map(project.holder) ?? project.machine, path: pictureAt(path, cwd: ""), of: "\(Date().timeIntervalSince1970)")
    }

    /// Continue in a New Chat: a new chat in this one's place, its draft the hand-over.
    private func carry(_ text: String, in place: String? = nil) {
        sheet = nil
        let new = project.newID()
        Kept.setDraft(project.address + "#" + new, Kept.Draft(text: text))
        // The folder itself, when the worktree it was in is gone.
        if let place { model.places[project.address + "#" + new] = place }
        model.path.removeLast()
        model.path.append(.chat(project.address, new))
    }

    /// Fork From Here, Fork Chat and Edit in New Chat (`App.fork`, `App.edit_fork`): a copy of this
    /// chat without its last `after` messages opens at once, in its place and on its model, `text` its
    /// draft; with nothing to copy (nil), a new chat.
    private func fork(_ after: Int?, _ text: String) {
        guard let c = chat else { return }
        let place = gone ? c.home : c.cwd
        guard let new = after == nil ? project.newID() : project.fork(id, after: after!, place: place) else { return }
        sheet = nil
        let to = project.address + "#" + new
        Kept.setDraft(to, Kept.Draft(text: text))
        let pick = c.pick.isEmpty ? c.model : c.pick
        if !pick.isEmpty { model.picks[to] = pick }
        model.places[to] = place
        model.path.removeLast()
        model.path.append(.chat(project.address, new))
    }

    /// Another agent's model in a started chat (`App.continue_on`): it goes on in a
    /// new one in the same folder, the draft moved to it and nothing of this chat sent along.
    private func otherAgent(_ pick: String) {
        sheet = nil
        guard let c = chat else { return }
        Kept.use(pick)
        let key = project.address + "#" + id
        let new = project.newID(), to = project.address + "#" + new
        Kept.setDraft(to, c.stuck == nil ? c.carried(Kept.draft(key)) : c.movedOn(Kept.draft(key)))
        Kept.setDraft(key, Kept.Draft())
        model.picks[to] = pick
        project.picked(pick, for: new)
        model.places[to] = gone ? c.home : c.cwd
        model.path.removeLast()
        model.path.append(.chat(project.address, new))
    }

    /// Opens a sheet; a bot's agents with one alone opens that one instead, as the Mac's ⌘E does:
    /// a list of one would be a move for nothing.
    private func show(_ s: Sheet) {
        if case .agents = s, let c = chat, case let kids = project.kidsNow(c.id), kids.count == 1 {
            model.path.append(.chat(project.address, kids[0].id))
            return
        }
        sheet = s
    }

    /// Puts text in the composer's draft: in place of it (an earlier message again) or quoted
    /// after what is there, as the Mac's `quote`.
    private func toDraft(_ text: String, quoted: Bool) {
        let key = project.address + "#" + id
        var d = Kept.draft(key)
        d.text = quoted ? d.text + quoteBlock(text, before: d.text) : text
        Kept.setDraft(key, d)
        handed += 1
    }

    /// What a piece's menu asks of the composer: an earlier message again, a quote, or the
    /// sheet where part of a reply is selected to quote.
    private func say(_ s: Said) {
        switch s {
        case let .again(text): toDraft(text, quoted: false)
        case let .quote(text): toDraft(text, quoted: true)
        case let .select(text): sheet = .select(text)
        case .type: typing += 1
        case let .show(chat): toBot(chat)
        case .models: sheet = .models
        case let .elsewhere(pick):
            project.leftLimit(id)
            otherAgent(pick)
        case let .fork(item):
            if let c = chat, let at = c.index(of: item) { if let after = c.fork(at: at) { fork(after, "") } }
        case let .edit(item):
            if let c = chat, let at = c.index(of: item) { if let made = c.editFork(at: at) { fork(made.after, made.text) } }
        }
    }

    /// A / command the composer leaves to the screen.
    private func command(_ r: SlashRow) {
        guard let c = chat else { if r.name == "new" || r.name == "agent" { open(r.name) }; return }
        switch r.name {
        case "new", "agent": open(r.name)
        case "fork": if let after = c.fork() { fork(after, "") }
        case "rename": rename = c.title; renaming = true
        default: break
        }
    }

    /// A new chat or a new bot in this one's place, as the list's buttons make them.
    private func open(_ what: String) {
        let new = what == "agent" ? project.newBot(freshSeed()) : project.newID()
        model.path.removeLast()
        model.path.append(.chat(project.address, new))
    }

    /// The title strip: a bot leads with its avatar and says its state; a chat a bot started
    /// names its bot under its title, a tap on which goes back to it.
    @ViewBuilder private func header(_ c: Chat?) -> some View {
        let title = c?.blank == false || c?.isBot == true ? c!.title : c == nil && !project.ready && !project.isNew(id) ? "" : "New Chat"
        VStack(spacing: 1) {
            HStack(spacing: 6) {
                if let c, c.isBot { Avatar(seed: c.seed, side: 16) }
                Text(title).font(Face.line.weight(.medium)).foregroundStyle(Ink.fg).lineLimit(1)
            }
            if let c, c.isBot {
                let (st, n) = project.botState(c)
                Text(botWords(st, n) + " · " + project.machine.name).font(Face.micro).foregroundStyle(Ink.muted).lineLimit(1)
            } else if let c, let b = project.chat(c.parent), b.isBot {
                Button { toBot(b.id) } label: {
                    HStack(spacing: 4) {
                        Avatar(seed: b.seed, side: 8)
                        Text(b.title + " · " + subtitle(c)).font(Face.micro).foregroundStyle(Ink.muted).lineLimit(1)
                    }
                    .contentShape(Finger())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Started by \(b.title)")
            } else {
                Text(subtitle(c)).font(Face.micro).foregroundStyle(Ink.muted).lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Back to another agent's chat when it is the screen under this one, else to it.
    private func toBot(_ bot: String) {
        if model.path.count >= 2, model.path[model.path.count - 2] == .chat(project.address, bot) { model.path.removeLast() }
        else { model.path.append(.chat(project.address, bot)) }
    }

    private func subtitle(_ c: Chat?) -> String {
        var parts = [project.name]
        if let c, !c.branch.isEmpty { parts.append(c.branch) }
        parts.append(c.map(project.machineName) ?? project.machine.name)
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private func transcript(_ c: Chat) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                Rows(lazy: c.earlier > 0 || c.items.count > 60) {
                    if !c.whole {
                        // Its row alone so far: its log is on its way (`open` .. `shown`).
                        Pending(text: "Opening \(c.title)").frame(maxWidth: .infinity).padding(.top, 80)
                    } else {
                        if c.earlier > 0 {
                            // Its earlier turns come in as the top nears (`page`), held where it is.
                            Pending(text: "Earlier turns", wait: false).frame(maxWidth: .infinity).frame(minHeight: Space.row)
                                .onAppear { anchor = pieces(c).first?.id; project.more(id) }
                        }
                        if c.earlier == 0, let o = c.forkedFrom {
                            OriginLine(origin: o, open: project.chat(o.id) == nil ? nil : { model.path.append(.chat(project.address, o.id)) })
                        }
                        ForEach(pieces(c, show: showing(c))) { p in
                            PieceView(piece: p, chat: c, project: project, open: { sheet = .tool($0) }, say: say)
                                // A row moves as one: what of it is drawn anew on the way (a clock's second) would go ahead.
                                .geometryGroup()
                                .id(p.id)
                        }
                    }
                    ForEach(Array(c.unsent.enumerated()), id: \.offset) { k, it in Unsent(project: project, chat: id, k: k, item: it) }
                    // With no link, whether it still works is not known.
                    if c.busy, !c.setsOut, project.state == .joined { Working(chat: c).geometryGroup().id("working").transition(.asymmetric(insertion: .opacity, removal: .identity)) }
                    if !jobs.isEmpty { JobsCard(jobs: jobs) { stop($0) } }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(.horizontal, Space.column)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .frame(maxWidth: Space.reading).frame(maxWidth: .infinity)
                // Rows of the working turn open and close, the rows under them moving with them; only
                // on screen at its end, with motion allowed.
                .animation(model.active && atEnd && !still ? Motion.room : nil, value: growKey(c))
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { now in
                    // The scroll keeps its end as its content grows, at once: the rows make their room on a spring, and
                    // so does what it has for their height. Not as a chat opens, nor as old turns come in.
                    let lifts = tall != nil && model.active && !still && Date().timeIntervalSince(opened) > 1 && (atEnd || turning)
                    if lifts { withAnimation(Motion.room) { tall = now } } else { tall = now }
                }
                .modifier(Grown(tall: tall))
            }
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .defaultScrollAnchor(atEnd ? .bottom : nil, for: .sizeChanges)
            // A chat shorter than the screen begins at its top, as on the Mac.
            .defaultScrollAnchor(.top, for: .alignment)
            // Its end goes out of sight as a block lands too, and as the lazy stack learns the true
            // heights of what it guessed: only the person's own scroll takes the transcript off its
            // end, and till then it is kept there.
            .onScrollGeometryChange(for: Bool.self) { g in
                g.visibleRect.maxY - g.contentInsets.bottom >= g.contentSize.height - 24
            } action: { _, seen in
                endSeen = seen
                if seen { if !turning { atEnd = true } } else if phase == .idle && atEnd { settle(reader) } else if phase != .animating { atEnd = false }
            }
            .modifier(Resized { if atEnd, phase == .idle { settle(reader) } })
            .onScrollPhaseChange { old, p in
                phase = p
                if p == .idle && old != .animating { atEnd = endSeen }
            }
            // A path in a reply is on the chat's machine: a tap offers to bring it, and its words.
            .environment(\.openURL, OpenURLAction { url in
                guard let p = linkedPath(url) else { return .systemAction }
                tapped = p
                return .handled
            })
            .confirmationDialog(tapped.map { $0.1 > 0 ? "\($0.0):\($0.1)" : $0.0 } ?? "", isPresented: Binding(get: { tapped != nil }, set: { if !$0 { tapped = nil } }), titleVisibility: .visible) {
                if let (p, l) = tapped {
                    if kindByExt(p) != nil { Button("Open") { bring(p) } }
                    Button("Copy Path") { UIPasteboard.general.string = l > 0 ? "\(p):\(l)" : p }
                    Button("Quote") { toDraft(l > 0 ? "\(p):\(l)" : p, quoted: true) }
                }
            } message: { Text("A file on \(project.machineName(c))") }
            .sheet(item: $shown) { r in
                ScrollView { PathFile(ref: r).padding(16).padding(.top, 8) }.presentationDetents([.medium, .large]).presentationBackground(Ink.surface)
            }
            // A chat that was only a row starts again at its end once its log is in: a short one
            // would otherwise keep the offset of the placeholder it replaced, or the lazy stack's guess
            // of a taller row's height (a message with pictures), its last rows under the composer.
            .id(c.whole)
            .onChange(of: c.whole) { opened = Date(); Task { try? await Task.sleep(for: .milliseconds(150)); atEnd = true; settle(reader) } }
            .environment(\.stay, {
                turned = Date()
                atEnd = false
                // Followed again once it is open or shut, when its end is in sight.
                Task { try? await Task.sleep(for: .milliseconds(600)); if !turning, endSeen { atEnd = true } }
            })
            #if DEBUG
            .onChange(of: Debug.Inject.shared.count) {
                let l = Debug.Inject.shared.line
                if l == "top", let first = pieces(c).first?.id { atEnd = false; reader.scrollTo(first, anchor: .top) }
                if l == "end" { reader.scrollTo("end", anchor: .bottom) }
            }
            #endif
            .onChange(of: c.earlier) { if let a = anchor { reader.scrollTo(a, anchor: .top); anchor = nil } }
            // The reply's blocks come in as each is whole, a step apart, only on screen at the end.
            .onChange(of: "\(c.id) \(c.whole) \(c.earlier) \(c.items.count) \(c.items.last?.text.count ?? 0) \(c.items.last?.done ?? false) \(c.busy) \(atEnd) \(model.active)", initial: true) {
                reveal.notice(c, now: Date.timeIntervalSinceReferenceDate, lively: model.active && atEnd && !still)
            }
            .task(id: reveal.at) {
                for _ in 0..<reveal.steps {
                    try? await Task.sleep(for: Motion.step)
                    if Task.isCancelled { return }
                    tick += 1
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if !atEnd {
                    Button { moving { reader.scrollTo("end", anchor: .bottom) } } label: {
                        Mark(symbol: "arrow.down", ink: Ink.fg, side: Tall.control)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .padding(Space.column)
                    .accessibilityLabel("Jump to the end")
                    .appear()
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if c.isBot { BotStrip(project: project, bot: c) { show($0) } }
            }
            .task(id: c.cwd) {
                guard c.inWorktree, project.machine.id != Demo.address else { return }
                let out = (try? await project.machine.run(Script.goneAll, [c.cwd])) ?? ""
                gone = !goneOf(out, [c.cwd]).isEmpty
                project.machine.markGone(c.cwd, gone)
            }
        }
    }

    /// The composer and what stands over it. It is one view in an empty chat and in one that has begun, so the
    /// first message sends it down with its keyboard and what is typed.
    private func foot(_ c: Chat?) -> some View {
        let empty = c?.blank ?? true, gone = gone && c?.busy == false
        return Lifted(above: empty ? above : nil) {
            VStack(spacing: 6) {
                if !empty, project.state != .joined, project.state != .idle {
                    LinkNote(state: project.state, machine: project.machine) { project.retry() }
                        .frame(maxWidth: .infinity).padding(.vertical, 4).background(Ink.body).padding(.horizontal, 12)
                }
                if let c, gone {
                    GoneCard(folder: (c.home as NSString).lastPathComponent) { carry(c.handoff(pathThere: c.cwd), in: c.home) }
                        .padding(.horizontal, 12)
                }
                Composer(project: project, id: id, sheet: $sheet, centered: empty, command: command, gone: gone, typing: typing, handed: handed)
                if empty { LinkNote(state: project.state, machine: project.machine) { project.retry() }.padding(.top, 12) }
            }
            .frame(maxWidth: Space.reading).frame(maxWidth: .infinity)
        }
        .animation(still ? nil : Motion.room, value: c?.queue.count)
    }

    /// Something in the rows opens or shuts under a tap just now.
    private var turning: Bool { Date().timeIntervalSince(turned) < 0.5 }

    /// To the end at once, once what just changed is laid out: as a chat opens and as the lazy stack learns the
    /// heights it guessed.
    private func settle(_ reader: ScrollViewProxy) {
        DispatchQueue.main.async { if atEnd { reader.scrollTo("end", anchor: .bottom) } }
    }

    /// How the live reply comes in now (`tick` draws each step of a cascade).
    private func showing(_ c: Chat) -> Showing? {
        _ = tick
        guard let i = liveReply(c) else { return nil }
        let n = revealCount(parseMarkdown(c.items[i].text))
        let v = reveal.revealed(c, i, n, now: Date.timeIntervalSinceReferenceDate)
        return Showing(item: i, shown: v.shown, fresh: v.fresh, all: n)
    }

    private func loadJobs() async {
        guard let c = chat, !c.blank else { return }
        if let out = try? await project.machine.run(Script.jobs, [c.id]) { jobs = leftRunning(out) }
    }

    private func stop(_ job: Job) {
        Task {
            _ = try? await project.machine.run(Script.kill, ["-\(job.group)"])
            try? await Task.sleep(for: .milliseconds(300))
            await loadJobs()
        }
    }
}

/// A transcript's rows, laid out as they are seen only where there are many: a lazy stack guesses the heights
/// it has not measured, and of a few tall rows (a card of ways, a large text size) guessed so far off that the
/// chat opened with its end under the composer, or on nothing at all. Decided once, as a chat opens.
private struct Rows<Content: View>: View {
    @State private var lazy: Bool
    private let content: Content
    init(lazy: Bool, @ViewBuilder content: () -> Content) { _lazy = State(initialValue: lazy); self.content = content() }
    var body: some View {
        if lazy { LazyVStack(alignment: .leading, spacing: Space.item) { content } } else { VStack(alignment: .leading, spacing: Space.item) { content } }
    }
}

/// The transcript's rows in the height the scroll has for them, at each frame of its way to theirs: they are as
/// tall as they are, and what is past it is still under the composer.
private struct Grown: ViewModifier, Animatable {
    var tall: CGFloat?
    nonisolated var animatableData: CGFloat {
        get { tall ?? 0 }
        set { if tall != nil { tall = newValue } }
    }
    func body(content: Content) -> some View { content.fixedSize(horizontal: false, vertical: true).frame(height: tall, alignment: .top) }
}

/// The composer at the foot, or in an empty chat right under what stands `above` it, as far as there is room.
private struct Lifted: Layout {
    var above: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let s = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        guard let above, let h = proposal.height, h.isFinite else { return s }
        return CGSize(width: s.width, height: max(s.height, h - above))
    }

    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: b.origin, proposal: ProposedViewSize(width: b.width, height: nil))
    }
}

/// An empty chat over its composer: the sunrise, "Let's build" and the folder.
struct EmptyChat: View {
    let project: Project
    let id: String
    @Binding var sheet: ChatView.Sheet?
    @Binding var tall: CGFloat
    @State private var rise = 0.0
    @State private var at = ScrollPosition()
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Spacer(minLength: 40)
                if let b = project.chat(id), b.isBot {
                    BotSheet(project: project, bot: b) { sheet = .place }
                } else {
                    Sunrise(rise: rise).frame(width: 260, height: 92)
                    Text("Let's build").font(Face.pixelTitle).foregroundStyle(Ink.fg)
                    Text(project.name).font(Face.line).foregroundStyle(Ink.muted).padding(.top, -10)
                }
            }
            .padding(.bottom, 26)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
            .padding(.horizontal, Space.column)
            .frame(maxWidth: Space.reading).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        // The / and @ lists open over the composer: what is under it stays where it is, so the
        // composer stays over the keyboard and the sunrise goes up out of the way.
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .scrollPosition($at)
        // The keyboard takes from the room and not from what is in it, which the anchor does not follow.
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in at.scrollTo(edge: .bottom) }
        .task {
            guard !still else { rise = 1; return }
            for k in 1...Motion.dawnSteps {
                try? await Task.sleep(for: Motion.step)
                rise = Double(k) / Double(Motion.dawnSteps)
            }
        }
    }
}

struct PieceView: View {
    var piece: Piece
    var chat: Chat
    var project: Project
    var open: (Item) -> Void
    var say: (Said) -> Void

    var body: some View {
        switch piece {
        case let .user(i): UserBubble(item: i, project: project, at: project.holder(chat), again: { say(.again($0)) }, edit: { say(.edit(i)) }, show: { say(.show($0)) }).land()
        case let .reply(i, card, shown):
            // One stack either way, so the card coming after the last block leaves the prose in place.
            VStack(alignment: .leading, spacing: 12) {
                if !(card?.prose ?? i.text).isEmpty { reply(i, card?.prose, shown) }
                if let card { AskCard(ask: card, picked: project.answered, send: { project.send(chat.id, text: $0) }, other: { say(.type) }).appear(shown.coming) }
            }
        case let .part(i, _, text, shown): reply(i, text, shown)
        case let .thought(i): ThoughtLine(item: i)
        case let .run(items): RunView(items: items, open: open, folds: !(chat.busy && items.last?.id == chat.items.last?.id))
        case let .notice(i) where i.detail == "spawn": KidsBlock(project: project, chat: chat.id, item: i) { say(.show($0)) }
        case let .notice(i):
            // The turn the person stopped goes on from its line.
            let resumes = chat.pausedAt.map { chat.items[$0].id == i.id } ?? false && project.canResume(chat.id)
            HStack(spacing: 8) {
                Text(i.text).font(Face.secondary).foregroundStyle(Ink.muted)
                if resumes { Button("Continue") { project.resume(chat.id) }.buttonStyle(.final(.outline, small: true)).fixedSize() }
            }
            .frame(maxWidth: .infinity, alignment: .center)
        case let .error(i): ErrorCard(item: i, chat: chat, project: project, last: i.id == chat.items.last?.id, say: say)
        case let .wake(i):
            let asks = askKeys(i.callID).compactMap { k in chat.asks.first { $0.key == k } }
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "bell").font(.system(size: 12)).foregroundStyle(Ink.muted)
                    Text(i.text.isEmpty ? "Final started this turn" : i.text).font(Face.secondary).foregroundStyle(Ink.muted)
                }
                .accessibilityElement(children: .combine)
                ForEach(asks) { KidAskView(ask: $0, chat: chat, project: project, named: asks.count > 1) }
            }
        case let .carry(i): CarryLine(item: i)
        case let .footer(_, reply, worked, commits, coming): Footer(reply: reply, worked: worked, commits: commits).appear(coming)
        }
    }

    /// A reply: its Markdown with what it names linked; held, Copy, Quote and Select Text….
    private func reply(_ i: Item, _ part: String? = nil, _ shown: Shown = Shown()) -> some View {
        let machine = project.holder(chat)
        return MarkdownView(text: linkReply(part ?? i.text), shown: shown).padding(.vertical, 2)
            .contentShape(Rectangle())
            .contextMenu {
                if let at = chat.index(of: i), chat.forksAt(at) { Button("Fork From Here", systemImage: "arrow.triangle.branch") { say(.fork(i)) } }
                Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = i.text }
                Button("Quote", systemImage: "text.quote") { say(.quote(i.text)) }
                Button("Select Text…", systemImage: "selection.pin.in.out") { say(.select(i.text)) }
            }
            .environment(\.pictureBase, (machine, chat.cwd, "\(chat.id)#\(i.id)"))
            .environment(\.pictures, namedPictures(i.text).compactMap { p in
                let at = pictureAt(p.dest, cwd: chat.cwd)
                return at.isEmpty ? nil : PictureRef(machine: machine, path: at, alt: p.alt, of: "\(chat.id)#\(i.id)")
            })
    }
}

/// What a piece's menu asks of the composer.
enum Said {
    /// An earlier message, to edit and send again (the Mac's recall).
    case again(String)
    /// A reply, or part of one, quoted after the draft.
    case quote(String)
    /// A reply to select part of, to quote.
    case select(String)
    /// The person's own words: the keyboard to the composer (a card's foot).
    case type
    /// Fork From Here: a new chat that goes on from this reply.
    case fork(Item)
    /// The chat an agent's message came from.
    case show(String)
    /// Edit in New Chat: a new chat from just before this message, its words in the draft.
    case edit(Item)
    /// The model list, and another CLI's model to go on with in a new chat.
    case models
    case elsewhere(String)
}

/// A fork's first line (`origin_row`): where it came from and how it goes on from it; a tap opens
/// the origin while this machine has it.
struct OriginLine: View {
    var origin: Origin
    var open: (() -> Void)?
    var body: some View {
        let line = HStack(spacing: 6) {
            BitmapView(bits: Glyph.branch, ink: Ink.muted)
            Text(origin.from).font(Face.secondary).foregroundStyle(open == nil ? Ink.muted : Ink.fg).lineLimit(1)
            Text("· " + originHow(origin.kind)).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1).layoutPriority(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Finger())
        if let open {
            Button(action: open) { line }.buttonStyle(.plain).accessibilityLabel(origin.words).accessibilityHint("Opens it")
        } else {
            line.accessibilityElement(children: .combine)
        }
    }
}

/// What the person sent: a bubble at the right, its images above it, held to make a context menu.
struct UserBubble: View {
    var item: Item
    var project: Project
    /// The machine its pictures are on, nil for one that has not gone: they are on this phone, and nothing goes on from it yet.
    var at: Machine?
    var again: (String) -> Void
    var edit: () -> Void
    /// Opens a chat, by its id.
    var show: (String) -> Void
    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            if !item.images.isEmpty {
                let refs = item.images.map { PictureRef(machine: at, path: $0) }
                HStack { ForEach(refs) { Picture(ref: $0, all: refs, fill: true).frame(width: 88, height: 88).clipShape(Notched()) } }
            }
            if !item.text.isEmpty {
                // A message from an agent (`final send`) reads under its name, which opens its chat, as on the Mac.
                let from = saidFrom(item.text)
                VStack(alignment: .leading, spacing: 4) {
                    if let from {
                        let name = Text("From \(from.name)").font(Face.secondary)
                        if project.chat(from.id) == nil { name.foregroundStyle(Ink.muted) }
                        else { Button { show(from.id) } label: { name.foregroundStyle(Ink.fg).contentShape(Finger()) }.buttonStyle(.plain).accessibilityHint("Opens its chat") }
                    }
                    Text(from?.text ?? item.text).font(Face.reply).foregroundStyle(Ink.fg)
                }
                    .textSelection(.enabled)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Notched().fill(Ink.bubble))
                    .contextMenu {
                        if at != nil { Button("Edit in New Chat", systemImage: "pencil") { edit() } }
                        Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = item.text }
                        if at != nil { Button("Edit as New Message", systemImage: "arrow.uturn.up") { again(item.text) } }
                    }
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.leading, 40)
        .padding(.top, 8)
    }
}

/// A message that has not gone (`Chat.unsent`), where it will stand: it says so, and until it goes it can be
/// taken back to edit or removed, as a queued one.
struct Unsent: View {
    var project: Project
    var chat: String
    var k: Int
    var item: Item
    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            UserBubble(item: item, project: project, at: nil, again: { _ in }, edit: {}, show: { _ in })
            HStack(spacing: 0) {
                Text(item.lot == .given || project.state == .joined ? "Sending…" : "Not sent").font(Face.secondary).foregroundStyle(Ink.muted)
                Menu {
                    Button("Edit", systemImage: "pencil") { project.unsend(chat, k, edit: true) }
                    Button("Remove", systemImage: "xmark", role: .destructive) { project.unsend(chat, k, edit: false) }
                } label: { Image(systemName: "ellipsis").frame(width: Space.row, height: Space.row).contentShape(Rectangle()) }
                    .foregroundStyle(Ink.muted).accessibilityLabel("More for this message")
            }
        }
    }
}

/// Where Final compacted the chat: one muted line that opens to the hand-over, written by the model.
struct CarryLine: View {
    var item: Item
    @Environment(\.stay) private var stay
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { stay(); moving { open.toggle() } } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.uturn.forward").font(.system(size: 12)).foregroundStyle(Ink.muted)
                    Text(item.carryWords).font(Face.secondary).monospacedDigit().foregroundStyle(Ink.muted)
                    if !item.text.isEmpty { Mark(symbol: open ? "chevron.down" : "chevron.right") }
                }
                .frame(minHeight: Tall.small).contentShape(Finger())
            }
            .buttonStyle(.plain).disabled(item.text.isEmpty)
            .accessibilityHint(item.text.isEmpty ? "" : open ? "Hides the hand-over" : "Shows the hand-over")
            if open { MarkdownView(text: item.text, muted: true).padding(.leading, 12).transition(.opacity) }
        }
        .opens()
    }
}

/// The model's reasoning: one muted line that opens into what it thought.
struct ThoughtLine: View {
    var item: Item
    @Environment(\.stay) private var stay
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { stay(); moving { open.toggle() } } label: {
                HStack(spacing: 6) {
                    Text(item.done ? "Thought" : "Thinking").font(Face.line).foregroundStyle(Ink.muted)
                    Mark(symbol: open ? "chevron.down" : "chevron.right")
                }
                .frame(minHeight: Tall.small).contentShape(Finger())
            }
            .buttonStyle(.plain)
            .accessibilityHint(open ? "Hides the reasoning" : "Shows the reasoning")
            if open {
                Group { if item.done { MarkdownView(text: item.text, muted: true) } else { Streaming(text: item.text) } }
                    .padding(.leading, 12).transition(.opacity)
            }
        }
        .opens()
    }
}

/// A thought being written, a sentence at a time: its whole sentences, and the rest once it has
/// held still for `sentenceQuiet` (`released`), each sentence fading in as it comes.
struct Streaming: View {
    var text: String
    @State private var grew = Date()
    @State private var shown = 0
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { t in
            let cut = max(shown, released(text, quiet: t.date.timeIntervalSince(grew) >= sentenceQuiet))
            MarkdownView(text: cutText(text, cut), muted: true)
                .animation(still ? nil : Motion.fade, value: cut)
                .onChange(of: cut) { shown = cut }
        }
        .onChange(of: text) { grew = Date() }
    }
}

/// A run of commands: while it runs each shows; once over it folds into one line ("Ran 4
/// commands · 1 error") that opens.
struct RunView: View {
    var items: [Item]
    var open: (Item) -> Void
    var folds: Bool
    @Environment(\.stay) private var stay
    @State private var shown = false

    var body: some View {
        let tools = items.filter { $0.kind == .tool }
        let failed = tools.filter(\.failed).count
        VStack(alignment: .leading, spacing: 2) {
            if folds && tools.count > 1 {
                Button { stay(); moving { shown.toggle() } } label: {
                    HStack(spacing: 6) {
                        Text("Ran \(tools.count) commands").font(Face.line).foregroundStyle(Ink.muted)
                        if failed > 0 { Text("· \(failed == 1 ? "1 error" : "\(failed) errors")").font(Face.line).foregroundStyle(Ink.destructive) }
                        Mark(symbol: shown ? "chevron.down" : "chevron.right")
                    }
                    .frame(minHeight: Tall.small).contentShape(Finger())
                }
                .buttonStyle(.plain)
            }
            if !folds || tools.count <= 1 || shown {
                ForEach(items) { it in
                    Group { if it.kind == .tool { ToolLine(item: it) { open(it) } } else { ThoughtLine(item: it) } }.transition(.opacity)
                }
                .padding(.leading, folds && tools.count > 1 ? 10 : 0)
            }
        }
        .opens()
    }
}

/// A command: its plain label (or the agent's description of it) and its status; a tap opens the
/// command and its output.
struct ToolLine: View {
    var item: Item
    var tap: () -> Void
    var body: some View {
        Button(action: tap) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Group {
                    if !item.done { Spinner() } else if item.failed { FailedMark() } else { Text("$").font(Face.command).foregroundStyle(Ink.faint) }
                }
                .frame(width: 14)
                Text(label).font(Face.command).foregroundStyle(item.done ? Ink.muted : Ink.fg).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 4)
                if item.done && item.ms >= 1000 { Text(duration(item.ms)).font(Face.micro.monospacedDigit()).foregroundStyle(Ink.faint) }
                if item.failed && item.exit != 0 { Text("exit \(item.exit)").font(Face.micro.monospacedDigit()).foregroundStyle(Ink.destructive) }
            }
            .frame(minHeight: Tall.small)
            .contentShape(Finger())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.failed ? "Failed command" : item.done ? "Command" : "Running command"): \(label)")
        .accessibilityHint("Shows the command and its output")
    }

    var label: String { !item.text.isEmpty ? item.text : commandLabel(item.detail) }
}

/// A command and what it printed, whole.
struct ToolSheet: View {
    var item: Item
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SectionLabel(text: "Command")
                CodeBlock(lang: "sh", text: item.detail.isEmpty ? item.text : item.detail)
                SectionLabel(text: item.failed ? "Output · exit \(item.exit)" : "Output")
                if item.output.isEmpty { Text(item.done ? "No output" : "Running…").font(Face.secondary).foregroundStyle(Ink.muted) }
                else { CodeBlock(lang: "", text: item.output, tints: item.tints) }
            }
            .padding(Space.column)
        }
        .sheetPage(item.text.isEmpty ? commandLabel(item.detail) : item.text) { dismiss() }
    }
}

/// The foot of a turn: a copy of the reply, then how long it worked on a dotted rule, then the
/// commits its commands made, quietly: one as its hash and subject, more behind "3 commits".
struct Footer: View {
    var reply: String
    var worked: String
    var commits: [Commit] = []
    @Environment(\.stay) private var stay
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                if !reply.isEmpty { CopyButton(text: reply, label: "Copy the reply") }
                Separator(label: worked.isEmpty ? nil : worked)
            }
            if commits.count == 1 { line(commits[0]) }
            else if commits.count > 1 {
                Button { stay(); moving { open.toggle() } } label: {
                    HStack(spacing: 6) {
                        Text("\(commits.count) commits").font(Face.secondary).foregroundStyle(Ink.muted)
                        Mark(symbol: open ? "chevron.up" : "chevron.down")
                    }
                    .frame(minHeight: Tall.small).contentShape(Finger())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(commits.count) commits")
                .accessibilityHint(open ? "Hides them" : "Shows them")
                if open { ForEach(commits, id: \.hash) { line($0) }.transition(.opacity) }
            }
        }
        .opens()
        .padding(.top, -6)
    }

    private func line(_ c: Commit) -> some View {
        HStack(spacing: 8) {
            Text(c.hash.prefix(7)).font(Face.command).foregroundStyle(Ink.faint)
            Text(c.subject).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1)
        }
        .frame(minHeight: Tall.mini)
        .contextMenu { Button("Copy Hash", systemImage: "doc.on.doc") { UIPasteboard.general.string = c.hash } }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Commit \(c.hash.prefix(7)): \(c.subject)")
    }
}

/// The working line under a turn in progress: the spinner, what it does now and for how long.
struct Working: View {
    var chat: Chat
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { t in
            HStack(spacing: 10) {
                Spinner()
                Text(chat.stopping ? "Stopping" : chat.waiting ? "Starting \(chat.agent.title)" : "Working").font(Face.line).foregroundStyle(Ink.muted)
                    // One word in another's place at once: the two fading through each other are neither.
                    .contentTransition(.identity)
                if let s = chat.since { Text(duration(Int(t.date.timeIntervalSince(s) * 1000))).font(Face.line.monospacedDigit()).foregroundStyle(Ink.faint) }
                Spacer()
            }
        }
        .frame(minHeight: Tall.mini)
        .accessibilityElement(children: .combine)
    }
}

/// An error that ended a turn: the cause in words, the raw text, and Retry; a sign-in problem
/// says how to sign in on that machine.
struct ErrorCard: View {
    var item: Item
    var chat: Chat
    var project: Project
    var last: Bool
    var say: (Said) -> Void

    var body: some View {
        let ends = last && !chat.busy && chat.unsent.isEmpty
        if (Stop(rawValue: item.stop) ?? .other).waits {
            // A limit or a throttle: not a failure but a wait, said with when it goes on.
            let held = ends && chat.hold != nil
            TimelineView(.periodic(from: .now, by: 60)) { t in
                AlertCard(kind: .info, title: item.text, detail: [limitNow(chat, item, held: held, now: t.date), ends ? none(t.date) : ""].filter { !$0.isEmpty }.joined(separator: " "), raw: item.detail == item.text ? "" : item.detail) {
                    if held { Button("Try Now") { project.go([chat], .go) }.buttonStyle(.final(.outline, small: true)) }
                    else if ends, chat.lastSent != nil { Button("Retry") { project.again(chat.id) }.buttonStyle(.final(.outline, small: true)) }
                    if ends { ways }
                    if held { Button("Stop Waiting") { project.go([chat], .stop) }.buttonStyle(.final(.ghost, small: true)) }
                }
            }
        } else { failure }
    }

    /// The ways on from a stop (`on_ways`); with none, the model list.
    @ViewBuilder private var ways: some View {
        let all = project.waysOn(chat)
        WayButtons(ways: all) { w in if project.opensNew(chat, w) { say(.elsewhere(w.what)) } else { project.go([chat], w.how, w.what) } }
        if all.isEmpty, chat.stuck != nil { Button("Choose a Model…") { say(.models) }.buttonStyle(.final(.outline, small: true)) }
    }

    private func none(_ now: Date) -> String { chat.stuck != nil && project.waysOn(chat, now: now).isEmpty ? project.noWays(chat, now: now) : "" }

    private var failure: some View {
        let agent = chat.agent, m = project.machineName(chat)
        let out = signedOut(item.detail + " " + item.text), missing = agentMissing(item.text)
        // What to run there, which the phone cannot: its sign-in.
        let run = out ? agent.login : ""
        // What to do is prose; only the agent's own words and the command to run are mono.
        let detail = out ? "Run this once in a terminal on \(m) to sign in, then Retry."
            : missing ? "Install it on \(m) and sign in there, then Retry."
            : last && !chat.busy ? none(Date()) : ""
        return AlertCard(title: failureTitle(item, agent: agent, machine: m, last4: project.keys[agent.command] ?? ""), detail: detail, raw: out || missing ? "" : item.detail) {
            if !run.isEmpty {
                Text(run).font(Face.command).foregroundStyle(Ink.fg).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                CopyButton(text: run, label: "Copy the Sign-In Command")
            }
            if missing { Link("How to Install", destination: agent.page).buttonStyle(.final(.outline, small: true)) }
            if last, chat.unsent.isEmpty, chat.lastSent != nil {
                Button(item.stop == Stop.cut.rawValue ? "Continue" : "Retry") { project.again(chat.id) }.buttonStyle(.final(.outline, small: true))
            }
            if last, !chat.busy, run.isEmpty, !missing { ways }
            if run.isEmpty, !missing { CopyButton(text: item.text + "\n" + item.detail, label: "Copy the Error") }
        }
    }
}

/// A button for each way on from a limit.
struct WayButtons: View {
    var ways: [GoOn]
    var take: (GoOn) -> Void
    var body: some View {
        ForEach(ways) { w in
            Button { take(w) } label: { HStack(spacing: 6) { Mark(symbol: w.agent.symbol, ink: Ink.fg, side: 12); Text(w.label) } }.buttonStyle(.final(.outline, small: true))
        }
    }
}

/// Over the composer of a chat whose worktree was removed: it sends nothing there, and Continue
/// goes on in the project's folder (`gone_card` in chat/composer_cards.blood).
struct GoneCard: View {
    var folder: String
    var go: () -> Void
    var body: some View {
        AlertCard(kind: .info, title: "This chat's worktree was removed.", detail: "Its transcript stays. Continue goes on in \(folder), in a new chat that reads this one first.") {
            Button("Continue in \(folder)", action: go).buttonStyle(.final(.outline, small: true))
        }
    }
}

/// What a chat's commands left running, each with Stop.
struct JobsCard: View {
    var jobs: [Job]
    var stop: (Job) -> Void
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                Text("LEFT RUNNING").font(Face.micro).foregroundStyle(Ink.muted).padding(.horizontal, 12).padding(.top, 10)
                ForEach(jobs) { j in
                    Beside {
                        Text(shortCommand(j.command)).font(Face.command).foregroundStyle(Ink.fg).lineLimit(1)
                        Text(duration(j.secs * 1000)).font(Face.micro.monospacedDigit()).foregroundStyle(Ink.muted)
                    } acts: {
                        Button("Stop") { stop(j) }.buttonStyle(.final(.destructive, small: true))
                    }
                    .padding(.horizontal, 12).frame(minHeight: Space.row)
                }
            }
        }
    }
}

/// Turned or unfolded, a chat shorter than the screen can keep the offset of the old size, its rows out
/// of sight over the top: `settle` runs once the new size stands.
private struct Resized: ViewModifier {
    var settle: @MainActor () -> Void

    func body(content: Content) -> some View {
        content.onScrollGeometryChange(for: CGSize.self) { $0.containerSize } action: { _, _ in
            Task { try? await Task.sleep(for: .milliseconds(300)); settle() }
        }
    }
}
