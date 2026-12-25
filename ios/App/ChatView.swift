import SwiftUI
import FinalKit
import CryptoKit

/// One piece of the transcript as the screen shows it.
enum Piece: Identifiable {
    case user(Item)
    case reply(Item)
    /// Part `n` of a long reply, laid out on its own (`replyParts`).
    case part(Item, Int, String)
    case thought(Item)
    case run([Item])
    case notice(Item)
    case error(Item)
    case wake(Item)
    case footer(turn: Int, reply: String, worked: String, commits: [Commit])

    var id: String {
        switch self {
        case let .user(i), let .reply(i), let .thought(i), let .notice(i), let .error(i), let .wake(i): "\(i.id)"
        case let .part(i, n, _): "\(i.id).\(n)"
        case let .run(items): "run\(items[0].id)"
        case let .footer(turn, _, _, _): "foot\(turn)"
        }
    }
}

/// The transcript as pieces: commands in a row (and the reasoning between them) are one run; a
/// turn that ended gets its footer.
func pieces(_ chat: Chat) -> [Piece] {
    var out: [Piece] = []
    var run: [Item] = []
    var reply = "", turnMs = 0, turn = 0, open = false, worked = ""
    var tools: [Item] = []
    func flushRun() { if !run.isEmpty { out.append(.run(run)); run = [] } }
    func foot() {
        // The commits its commands said they made, once the turn has ended (`turn_commits`).
        if open && (!reply.isEmpty || !worked.isEmpty) { out.append(.footer(turn: turn, reply: reply, worked: worked, commits: worked.isEmpty ? [] : turnCommits(tools))) }
        reply = ""; turnMs = 0; open = false; worked = ""; tools = []
    }
    for it in chat.items {
        if it.kind == .tool { tools.append(it) }
        switch it.kind {
        case .tool:
            run.append(it); turnMs += it.ms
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
            let parts = replyParts(it.text)
            if parts.count > 1 && chat.asking?.id != it.id { for (n, p) in parts.enumerated() { out.append(.part(it, n, p)) } } else { out.append(.reply(it)) }
        case .thinking: out.append(.thought(it))
        case .notice where it.text.hasPrefix("Worked for"): worked = it.text
        case .notice: out.append(.notice(it))
        case .error: out.append(.error(it))
        case .wake: foot(); turn += 1; open = true; out.append(.wake(it))
        case .tool: break
        }
    }
    flushRun()
    if !chat.busy { foot() }
    return out
}

/// A chat: its transcript, the composer floating over its foot, the meter in the bar.
struct ChatView: View {
    let project: Project
    let id: String
    @Environment(AppModel.self) private var model
    @State private var sheet: Sheet?
    @State private var jobs: [Job] = []
    @State private var atEnd = true
    /// The piece on top as earlier turns were asked for, kept in place once they come.
    @State private var anchor: String?
    /// Bumped when a bot's fresh start puts its hand-over in the draft, so the composer reads it.
    @State private var handed = 0
    /// Its worktree was removed (asked of the machine as it opens: `Script.gone`).
    @State private var gone = false
    @Namespace private var space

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
        Group {
            if let c, !c.blank {
                transcript(c)
            } else if c == nil && !project.ready && !project.isNew(id) {
                // A chat of the server's opened before its rows came (a banner tapped as the app
                // starts): it says it is coming, not that it is new.
                VStack(spacing: 18) {
                    Pending(text: "Opening chat").frame(maxWidth: .infinity).padding(.top, 120)
                    LinkNote(state: project.state, machine: project.machine) { project.retry() }
                    Spacer()
                }
                .padding(.horizontal, Space.column)
            } else {
                EmptyChat(project: project, id: id, sheet: $sheet, space: space, command: command)
            }
        }
        .background(Ink.body)
        #if DEBUG
        .onChange(of: Debug.Inject.shared.count) {
            let l = Debug.Inject.shared.line
            if l.hasPrefix("sheet ") { sheet = ["agents": .agents, "folders": .folders, "schedules": .schedules, "meter": .meter, "models": .models, "place": .place][String(l.dropFirst(6))] }
            if l.hasPrefix("botfolder ") {
                let w = l.split(separator: " ", maxSplits: 2).map(String.init)
                if w.count == 3, let op = ["first": FolderOp.first, "add": .add, "remove": .remove][w[1]] { project.botFolder(id, op, w[2]) }
            }
            if l.hasPrefix("unschedule "), let n = Int(l.dropFirst(11)) { project.unschedule(id, n) }
            if l.hasPrefix("quote ") { say(.quote(String(l.dropFirst(6)))) }
            if l == "tool", let t = chat?.items.last(where: { $0.kind == .tool }) { sheet = .tool(t) }
            if l.hasPrefix("tappath ") { tapped = (String(l.dropFirst(8)), 0) }
            if l.hasPrefix("again ") { say(.again(String(l.dropFirst(6)))) }
            if l.hasPrefix("selecttext ") { say(.select(String(l.dropFirst(11)).replacingOccurrences(of: "\\n", with: "\n"))) }
            if l.hasPrefix("where ") { sheet = nil; model.move(project, id, to: project.machine.remote.at(String(l.dropFirst(6)))) }
        }
        #endif
        .navigationTitle(c?.blank == false ? c!.title : "New Chat")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { header(c) }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if let c, c.isBot, !c.blank {
                        Button("New Avatar", systemImage: "shuffle") { project.shuffle(id, freshSeed()) }
                    }
                    if let c, !c.blank {
                        Button("Context", systemImage: "gauge.with.dots.needle.33percent") { sheet = .meter }
                        Button("Rename", systemImage: "pencil") { rename = c.title; renaming = true }
                        Button(c.archived ? "Unarchive" : "Archive", systemImage: "archivebox") { c.archived ? project.unarchive(id) : project.archive(id) }
                    }
                } label: { Image(systemName: "ellipsis") }
                .accessibilityLabel("More")
            }
        }
        .alert("Rename Chat", isPresented: $renaming) {
            TextField("Title", text: $rename)
            Button("Rename") { project.rename(id, rename) }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(item: $sheet) { s in
            switch s {
            case let .tool(i): ToolSheet(item: i)
            case .meter: MeterSheet(project: project, id: id, fresh: { startFresh($0) }) { carry($0) }
            case .models: ModelPicker(project: project, id: id)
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
            if let s = Debug.pendingSheet {
                Debug.pendingSheet = nil
                Task { try? await Task.sleep(for: .milliseconds(600)); sheet = s == "models" ? .models : s == "place" ? .place : s == "meter" ? .meter : nil }
            }
        }
        .onDisappear { if project.watching == id { project.watching = nil } }
        .onChange(of: chat?.unread) { _, now in if now == true && model.active { project.seen(id) } }
        .task(id: chat?.busy) { await loadJobs() }
    }

    @State private var renaming = false
    @State private var rename = ""
    /// A path tapped in a reply, with its line: Copy Path or Quote.
    @State private var tapped: (String, Int)?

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

    /// A bot's Start Fresh: a new agent session, its draft the hand-over.
    private func startFresh(_ text: String) {
        sheet = nil
        project.fresh(id)
        Kept.setDraft(project.address + "#" + id, Kept.Draft(text: text))
        handed += 1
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
        }
    }

    /// A / command the composer leaves to the screen.
    private func command(_ r: SlashRow) {
        guard let c = chat else { if r.name == "new" || r.name == "bot" { open(r.name) }; return }
        switch r.name {
        case "new", "bot": open(r.name)
        case "continue": carry(c.handoff(pathThere: c.cwd), in: gone ? c.home : nil)
        case "fresh" where !c.busy: startFresh(c.freshHandoff(pathThere: c.cwd))
        case "rename": rename = c.title; renaming = true
        default: break
        }
    }

    /// A new chat or a new bot in this one's place, as the list's buttons make them.
    private func open(_ what: String) {
        let new = what == "bot" ? project.newBot(freshSeed()) : project.newID()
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
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Started by \(b.title)")
            } else {
                Text(subtitle(c)).font(Face.micro).foregroundStyle(Ink.muted).lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Back to the bot that started this chat when it is the screen under it, else to it.
    private func toBot(_ bot: String) {
        if model.path.count >= 2, model.path[model.path.count - 2] == .chat(project.address, bot) { model.path.removeLast() }
        else { model.path.append(.chat(project.address, bot)) }
    }

    private func subtitle(_ c: Chat?) -> String {
        var parts = [project.name]
        if let c, !c.branch.isEmpty { parts.append(c.branch) }
        parts.append(project.machine.name)
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private func transcript(_ c: Chat) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Space.item) {
                    if !c.whole {
                        // Its row alone so far: its log is on its way (`open` .. `shown`).
                        Pending(text: "Opening \(c.title)").frame(maxWidth: .infinity).padding(.top, 80)
                    } else {
                        if c.earlier > 0 {
                            // Its earlier turns come in as the top nears (`page`), held where it is.
                            Pending(text: "Earlier turns", wait: false).frame(maxWidth: .infinity).frame(minHeight: 44)
                                .onAppear { anchor = pieces(c).first?.id; project.more(id) }
                        }
                        ForEach(pieces(c)) { p in
                            PieceView(piece: p, chat: c, project: project, open: { sheet = .tool($0) }, say: say)
                                .id(p.id)
                        }
                    }
                    if c.busy { Working(chat: c).id("working") }
                    if !jobs.isEmpty { JobsCard(jobs: jobs) { stop($0) } }
                    Color.clear.frame(height: 1).id("end")
                        .onAppear { atEnd = true }.onDisappear { atEnd = false }
                }
                .padding(.horizontal, Space.column)
                .padding(.top, 12)
                .padding(.bottom, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.bottom)
            // A path in a reply is on the chat's machine, which the phone cannot open: a tap offers its words.
            .environment(\.openURL, OpenURLAction { url in
                guard let p = linkedPath(url) else { return .systemAction }
                tapped = p
                return .handled
            })
            .confirmationDialog(tapped.map { $0.1 > 0 ? "\($0.0):\($0.1)" : $0.0 } ?? "", isPresented: Binding(get: { tapped != nil }, set: { if !$0 { tapped = nil } }), titleVisibility: .visible) {
                if let (p, l) = tapped {
                    Button("Copy Path") { UIPasteboard.general.string = l > 0 ? "\(p):\(l)" : p }
                    Button("Quote") { toDraft(l > 0 ? "\(p):\(l)" : p, quoted: true) }
                }
            } message: { Text("A file on \(project.machine.name)") }
            // A chat that was only a row starts again at its end once its log is in: a short one
            // would otherwise keep the offset of the placeholder it replaced.
            .id(c.whole)
            .onChange(of: c.whole) { Task { @MainActor in try? await Task.sleep(for: .milliseconds(150)); atEnd = true } }
            #if DEBUG
            .onChange(of: Debug.Inject.shared.count) {
                let l = Debug.Inject.shared.line
                if l == "top", let first = pieces(c).first?.id { reader.scrollTo(first, anchor: .top) }
                if l == "end" { reader.scrollTo("end", anchor: .bottom) }
            }
            #endif
            .onChange(of: c.earlier) { if let a = anchor { reader.scrollTo(a, anchor: .top); anchor = nil } }
            .onChange(of: c.items.count) { if atEnd { withAnimation(Motion.room) { reader.scrollTo("end", anchor: .bottom) } } }
            .onChange(of: c.items.last?.text.count) { if atEnd { reader.scrollTo("end", anchor: .bottom) } }
            .overlay(alignment: .bottomTrailing) {
                if !atEnd {
                    Button { withAnimation(Motion.room) { reader.scrollTo("end", anchor: .bottom) } } label: {
                        Mark(symbol: "arrow.down", ink: Ink.fg, side: 40)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .padding(Space.column)
                    .accessibilityLabel("Jump to the end")
                    .appear()
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if c.isBot { BotStrip(project: project, bot: c) { sheet = $0 } }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 6) {
                    if gone && !c.busy {
                        GoneCard(folder: (c.home as NSString).lastPathComponent) { carry(c.handoff(pathThere: c.cwd), in: c.home) }
                            .padding(.horizontal, 12)
                    }
                    Composer(project: project, id: id, sheet: $sheet, command: command, gone: gone && !c.busy)
                        .id(handed)
                        .matchedGeometryEffect(id: "composer", in: space)
                }
            }
            .task(id: c.cwd) {
                guard c.inWorktree, project.machine.id != Demo.address else { return }
                gone = ((try? await project.machine.run(Script.gone, [c.cwd])) ?? "").contains("gone")
                project.machine.markGone(c.cwd, gone)
            }
        }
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

/// An empty chat: the sunrise, "Let's build" and the folder, and the composer under them; the
/// first message sends the composer down to the foot.
struct EmptyChat: View {
    let project: Project
    let id: String
    @Binding var sheet: ChatView.Sheet?
    var space: Namespace.ID
    var command: (SlashRow) -> Void
    @State private var rise = 0.0
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Spacer(minLength: 40)
                if let b = project.chat(id), b.isBot {
                    BotSheet(project: project, bot: b)
                } else {
                    Sunrise(rise: rise).frame(width: 260, height: 92)
                    Text("Let's build").font(Face.pixelTitle).foregroundStyle(Ink.fg)
                    Text(project.name).font(Face.line).foregroundStyle(Ink.muted).padding(.top, -10)
                }
                Composer(project: project, id: id, sheet: $sheet, centered: true, command: command)
                    .matchedGeometryEffect(id: "composer", in: space)
                    .padding(.horizontal, -Space.column + 8)
                    .padding(.top, 8)
                LinkNote(state: project.state, machine: project.machine) { project.retry() }
            }
            .padding(.horizontal, Space.column)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        // The / and @ lists open over the composer: what is under it stays where it is, so the
        // composer stays over the keyboard and the sunrise goes up out of the way.
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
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
    var say: (Said) -> Void = { _ in }

    var body: some View {
        switch piece {
        case let .user(i): UserBubble(item: i, project: project, again: { say(.again($0)) }).land()
        case let .reply(i):
            if let a = chat.asking, a.id == i.id {
                AskView(ask: a.ask) { project.send(chat.id, text: $0) }
            } else {
                reply(i)
            }
        case let .part(i, _, text): reply(i, text)
        case let .thought(i): ThoughtLine(item: i)
        case let .run(items): RunView(items: items, open: open, folds: !(chat.busy && items.last?.id == chat.items.last?.id))
        case let .notice(i): Text(i.text).font(Face.secondary).foregroundStyle(Ink.muted).frame(maxWidth: .infinity, alignment: .center)
        case let .error(i): ErrorCard(item: i, chat: chat, project: project, last: i.id == chat.items.last?.id)
        case let .wake(i):
            HStack(spacing: 8) {
                Image(systemName: "bell").font(.system(size: 12)).foregroundStyle(Ink.muted)
                Text(i.text.isEmpty ? "The agent started this turn itself" : i.text).font(Face.secondary).foregroundStyle(Ink.muted)
            }
            .accessibilityElement(children: .combine)
        case let .footer(_, reply, worked, commits): Footer(reply: reply, worked: worked, commits: commits)
        }
    }

    /// A reply: its Markdown with what it names linked; held, Copy, Quote and Select Text….
    private func reply(_ i: Item, _ part: String? = nil) -> some View {
        MarkdownView(text: linkReply(part ?? i.text), answered: chat.items.firstIndex { $0.id == i.id }.map { chat.answered($0) } ?? []).padding(.vertical, 2)
            .contentShape(Rectangle())
            .contextMenu {
                Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = i.text }
                Button("Quote", systemImage: "text.quote") { say(.quote(i.text)) }
                Button("Select Text…", systemImage: "selection.pin.in.out") { say(.select(i.text)) }
            }
            .environment(\.pictureBase, (project.machine, chat.cwd))
            .environment(\.pictures, PictureSet(refs: namedPictures(i.text).compactMap { p in
                let at = pictureAt(p.dest, cwd: chat.cwd)
                return at.isEmpty ? nil : PictureRef(machine: project.machine, path: at, alt: p.alt)
            }))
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
}

/// What the person sent: a bubble at the right, its images above it, held to make a context menu.
struct UserBubble: View {
    var item: Item
    var project: Project
    var again: (String) -> Void = { _ in }
    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            if !item.images.isEmpty {
                let refs = item.images.map { PictureRef(machine: project.machine, path: $0) }
                HStack { ForEach(refs) { Picture(ref: $0, all: refs, fill: true).frame(width: 88, height: 88).clipShape(Notched()) } }
            }
            if !item.text.isEmpty {
                Text(item.text).font(Face.reply).foregroundStyle(Ink.fg)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Notched().fill(Ink.bubble))
                    .contextMenu {
                        Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = item.text }
                        Button("Edit as New Message", systemImage: "arrow.uturn.up") { again(item.text) }
                    }
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.leading, 40)
        .padding(.top, 8)
    }
}

/// The model's reasoning: one muted line that opens into what it thought.
struct ThoughtLine: View {
    var item: Item
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { withAnimation(Motion.room) { open.toggle() } } label: {
                HStack(spacing: 6) {
                    Text(item.done ? "Thought" : "Thinking").font(Face.line).foregroundStyle(Ink.muted)
                    Mark(symbol: open ? "chevron.down" : "chevron.right")
                }
                .frame(minHeight: 28)
            }
            .buttonStyle(.plain)
            .accessibilityHint(open ? "Hides the reasoning" : "Shows the reasoning")
            if open { MarkdownView(text: item.text, muted: true).padding(.leading, 12).appear() }
        }
    }
}

/// A run of commands: while it runs each shows; once over it folds into one line ("Ran 4
/// commands · 1 error") that opens.
struct RunView: View {
    var items: [Item]
    var open: (Item) -> Void
    var folds: Bool
    @State private var shown = false

    var body: some View {
        let tools = items.filter { $0.kind == .tool }
        let failed = tools.filter(\.failed).count
        VStack(alignment: .leading, spacing: 2) {
            if folds && tools.count > 1 {
                Button { withAnimation(Motion.room) { shown.toggle() } } label: {
                    HStack(spacing: 6) {
                        Text("Ran \(tools.count) commands").font(Face.line).foregroundStyle(Ink.muted)
                        if failed > 0 { Text("· \(failed == 1 ? "1 error" : "\(failed) errors")").font(Face.line).foregroundStyle(Ink.destructive) }
                        Mark(symbol: shown ? "chevron.down" : "chevron.right")
                    }
                    .frame(minHeight: 32)
                }
                .buttonStyle(.plain)
            }
            if !folds || tools.count <= 1 || shown {
                ForEach(items) { it in
                    if it.kind == .tool { ToolLine(item: it) { open(it) } } else { ThoughtLine(item: it) }
                }
                .padding(.leading, folds && tools.count > 1 ? 10 : 0)
            }
        }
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
            .frame(minHeight: 30)
            .contentShape(Rectangle())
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
        NavigationStack {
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
        .presentationDetents([.medium, .large])
    }
}

/// The foot of a turn: a copy of the reply, then how long it worked on a dotted rule, then the
/// commits its commands made, quietly: one as its hash and subject, more behind "3 commits".
struct Footer: View {
    var reply: String
    var worked: String
    var commits: [Commit] = []
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                if !reply.isEmpty { CopyButton(text: reply, label: "Copy the reply") }
                Separator(label: worked.isEmpty ? nil : worked)
            }
            if commits.count == 1 { line(commits[0]) }
            else if commits.count > 1 {
                Button { withAnimation(Motion.room) { open.toggle() } } label: {
                    HStack(spacing: 6) {
                        Text("\(commits.count) commits").font(Face.secondary).foregroundStyle(Ink.muted)
                        Mark(symbol: open ? "chevron.up" : "chevron.down")
                    }
                    .frame(minHeight: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(commits.count) commits")
                .accessibilityHint(open ? "Hides them" : "Shows them")
                if open { ForEach(commits, id: \.hash) { line($0) }.appear() }
            }
        }
        .padding(.top, -6)
    }

    private func line(_ c: Commit) -> some View {
        HStack(spacing: 8) {
            Text(c.hash.prefix(7)).font(Face.command).foregroundStyle(Ink.faint)
            Text(c.subject).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1)
        }
        .frame(minHeight: 24)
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
                if let s = chat.since { Text(duration(Int(t.date.timeIntervalSince(s) * 1000))).font(Face.line.monospacedDigit()).foregroundStyle(Ink.faint) }
                Spacer()
            }
        }
        .frame(minHeight: 28)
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

    var body: some View {
        let agent = chat.agent, m = project.machine.name
        let out = signedOut(item.detail + " " + item.text), missing = agentMissing(item.text)
        // What to run there, which the phone cannot: its sign-in, or its maker's install line.
        let run = out ? agent.login : missing ? agent.install : ""
        // What to do is prose; only the agent's own words and the command to run are mono.
        let detail = out ? "Run this once in a terminal on \(m) to sign in, then Retry."
            : missing ? (agent.install.isEmpty ? "Install it on \(m) and sign in there, then Retry." : "Run this in a terminal on \(m) to install it, sign in, then Retry.")
            : ""
        AlertCard(title: failureTitle(item, agent: agent, machine: m), detail: detail, raw: out || missing ? "" : item.detail) {
            if !run.isEmpty {
                Text(run).font(Face.command).foregroundStyle(Ink.fg).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                CopyButton(text: run, label: out ? "Copy the Sign-In Command" : "Copy the Install Line")
            }
            if last, let text = chat.sentBack(1) {
                Button("Retry") { project.send(chat.id, text: text) }.buttonStyle(.final(.outline, small: true))
            }
            if run.isEmpty { CopyButton(text: item.text + "\n" + item.detail, label: "Copy the Error") }
        }
    }
}

/// Over the composer of a chat whose worktree was removed: it sends nothing there, and Continue
/// goes on in the project's folder (`gone_card` in view/composer.blood).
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
                    HStack {
                        Text(shortCommand(j.command)).font(Face.command).foregroundStyle(Ink.fg).lineLimit(1)
                        Text(duration(j.secs * 1000)).font(Face.micro.monospacedDigit()).foregroundStyle(Ink.muted)
                        Spacer()
                        Button("Stop") { stop(j) }.buttonStyle(.final(.destructive, small: true))
                    }
                    .padding(.horizontal, 12).frame(minHeight: 44)
                }
            }
        }
    }
}

/// A reply that ends asking the person to pick (lib/asks.blood): its words, then its choices as
/// buttons where its list was, a tap sending that answer. Several questions show one at a time,
/// sliding sideways as each is picked, and go as one message after the last.
struct AskView: View {
    var ask: Asking
    var send: (String) -> Void
    @State private var step = 0
    @State private var picks: [String] = []
    @State private var forward = true
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !ask.body.isEmpty { MarkdownView(text: linkReply(ask.body)).padding(.vertical, 2) }
            if ask.several.isEmpty {
                options(ask.choices) { send($0) }
            } else {
                let q = ask.several[min(step, ask.several.count - 1)]
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(q.lead).font(Face.reply).foregroundStyle(Ink.fg).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Text("\(step + 1) of \(ask.several.count)").font(Face.micro.monospacedDigit()).foregroundStyle(Ink.muted)
                    }
                    options(q.choices, picked: step < picks.count ? picks[step] : "") { take($0) }
                    if step > 0 {
                        Button { forward = false; withAnimation(still ? nil : Motion.room) { step -= 1 } } label: {
                            Label("Previous Question", systemImage: "chevron.left").font(Face.secondary)
                        }
                        .buttonStyle(.plain).foregroundStyle(Ink.muted).frame(minHeight: 32)
                    }
                }
                .id(step)
                .transition(still ? .opacity : .push(from: forward ? .trailing : .leading))
                .clipped()
            }
        }
        #if DEBUG
        // `askpick <choice>`: a tap on that choice.
        .onChange(of: Debug.Inject.shared.count) {
            let l = Debug.Inject.shared.line
            guard l.hasPrefix("askpick ") else { return }
            let c = String(l.dropFirst(8))
            if ask.several.isEmpty { send(c) } else { take(c) }
        }
        #endif
    }

    private func take(_ c: String) {
        if picks.count < ask.several.count { picks = Array(repeating: "", count: ask.several.count) }
        picks[step] = c
        if step + 1 < ask.several.count {
            forward = true
            withAnimation(still ? nil : Motion.room) { step += 1 }
        } else {
            send(answersText(ask.several, picks))
        }
    }

    /// The choices as rows that look like what they are: buttons, each sending its words.
    private func options(_ cs: [String], picked: String = "", tap: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(cs, id: \.self) { c in
                Button { tap(c) } label: {
                    HStack(spacing: 10) {
                        Text(c).font(Face.reply).foregroundStyle(Ink.fg).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Image(systemName: c == picked ? "checkmark" : "arrow.up").font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.muted)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .background(Notched().fill(Ink.input))
                    .overlay(Notched().strokeBorder(c == picked ? Ink.fg : Ink.hairlineHover, lineWidth: CELL))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressDown())
                .accessibilityLabel(c)
                .accessibilityHint(ask.several.isEmpty || step + 1 == ask.several.count ? "Sends this as your answer" : "Picks this and shows the next question")
            }
        }
    }
}
