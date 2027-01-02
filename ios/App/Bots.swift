import SwiftUI
import FinalKit

/// A new seed for an avatar: different every time it is asked.
@MainActor func freshSeed() -> UInt64 {
    struct Count { @MainActor static var n: UInt64 = 0 }
    Count.n += 1
    return spread(UInt64(Date().timeIntervalSince1970 * 1e9) ^ (Count.n &* 0x9e3779b97f4a7c15))
}

/// A bot in the list: the chat row with its avatar before both lines, its name and status slot,
/// then its model and its state where a chat says its time.
struct BotRow: View {
    var bot: Chat
    var project: Project
    /// Whether its subagents are open under it, and what opens and shuts them; shut, the row says what needs
    /// the person in them.
    var open: Bool
    var fold: () -> Void

    var body: some View {
        let (st, n) = project.botState(bot)
        let under = !project.under(bot.id).isEmpty
        let (news, failed) = open ? ("", false) : project.carried(bot.id)
        HStack(spacing: Scale.space5) {
            Avatar(seed: bot.seed, side: 24)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(bot.title).font(Face.row).foregroundStyle(Ink.fg).lineLimit(1)
                    Spacer(minLength: 8)
                    if under {
                        Button(action: fold) { Mark(symbol: open ? "chevron.down" : "chevron.right").frame(width: 22).contentShape(Finger()) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(open ? "Hide subagents" : "Show subagents")
                    }
                    Group { if failed && !bot.busy && st != .needsYou { FailedMark() } else { Status(chat: bot) } }.frame(width: 22, alignment: .trailing)
                }
                HStack(spacing: 6) {
                    // The model gives way to what needs the person.
                    if news.isEmpty {
                        Mark(symbol: bot.agent.symbol, ink: Ink.muted)
                        Text(project.label(bot)).lineLimit(1)
                    }
                    Text(news.isEmpty ? botWords(st, n) : st == .idle ? news : "\(botWords(st, n)) · \(news)").foregroundStyle(st == .failed ? Ink.destructive : st == .needsYou ? Ink.fg : Ink.muted).lineLimit(1).layoutPriority(1)
                }
                .font(Face.secondary).foregroundStyle(Ink.muted)
            }
        }
        .frame(minHeight: Space.tall)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(under ? open ? "Expanded" : "Collapsed" : "")
    }
}

/// A bot's title strip under the bar (window/title_strip.blood's `header`): its folders (the first and
/// "+N"), its schedules (how many, when the soonest runs) and what it has at work ("2 working",
/// its spinner turning, else "3 subagents"), each a quiet chip that opens its list; nothing of one
/// that has nothing to say.
struct BotStrip: View {
    let project: Project
    var bot: Chat
    var open: (ChatView.Sheet) -> Void

    var body: some View {
        let timers = bot.timersLabel(now: Schedules.ns(), zone: Schedules.zone())
        let kids = project.kidsLabel(bot.id)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Scale.space2) {
                strip(label: bot.foldersLabel, said: "Folders", sheet: .folders) { Mark(symbol: "folder", ink: Ink.muted, side: 14) }
                // "in 2 min" counts down: read again each minute.
                if !timers.isEmpty { TimelineView(.everyMinute) { tl in strip(label: bot.timersLabel(now: Schedules.ns(tl.date), zone: Schedules.zone()), said: "Schedules", sheet: .schedules) { Mark(symbol: "clock", ink: Ink.muted, side: 14) } } }
                if !kids.isEmpty {
                    strip(label: kids, said: "Subagents", sheet: .agents, digits: false) {
                        if kids.hasSuffix(" working") { Spinner() } else { Mark(symbol: "person.2", ink: Ink.muted, side: 14) }
                    }
                }
            }
            .padding(.horizontal, Space.column - 8)
        }
        .padding(.vertical, Scale.space2)
        .background(Ink.body)
    }

    private func strip(label: String, said: String, sheet: ChatView.Sheet, digits: Bool = true, @ViewBuilder mark: () -> some View) -> some View {
        Button { open(sheet) } label: {
            HStack(spacing: 6) {
                mark()
                Text(label).font(digits ? Face.secondary.weight(.medium).monospacedDigit() : Face.secondary.weight(.medium)).foregroundStyle(Ink.muted).lineLimit(1)
            }
            .padding(.horizontal, 8).frame(minHeight: Tall.small)
        }
        .buttonStyle(ChipStyle())
        .accessibilityLabel("\(said): \(label)")
    }
}

/// What a bot started (bots/bots_view.blood's `kids_list`, ⌘E on the Mac): the chats at work, then
/// those that ended unseen, then the rest (`kidsNow`); one row each, its mark, title, where it
/// works, what it used and its last line. A tap opens one (a message there steers it; its title
/// strip leads back), and a working one has Stop.
struct AgentsSheet: View {
    let project: Project
    let bot: String
    var open: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let kids = project.kidsNow(bot), said = project.kidsLabel(bot)
        List {
            ForEach(kids) { k in
                HStack(spacing: Scale.space4) {
                    Button { open(k.id) } label: {
                        HStack(spacing: Scale.space4) {
                            Status(chat: k).frame(width: 14)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(k.title).font(Face.line.weight(.medium)).foregroundStyle(Ink.fg).lineLimit(1)
                                let d = project.kidDetail(k)
                                if !d.isEmpty { Text(d).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1) }
                                // The last line is the news: the row's whole width under the title.
                                if !k.kidNow.isEmpty { Text(k.kidNow).font(Face.secondary).foregroundStyle(k.failed ? Ink.destructive : Ink.muted).lineLimit(2) }
                            }
                            Spacer(minLength: 4)
                        }
                        .frame(minHeight: Space.tall)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(k.title), \(k.kidState)")
                    .accessibilityHint("Opens it; a message there steers it")
                    if k.busy { IconButton(symbol: "stop.fill", label: "Stop \(k.title)") { project.interrupt(k.id) } }
                }
                .listRowBackground(Ink.input)
                .swipeActions(edge: .trailing) {
                    if k.busy { Button("Stop", systemImage: "stop.fill", role: .destructive) { project.interrupt(k.id) } }
                }
            }
            let sum = project.spent(bot).totals
            if !sum.isEmpty {
                Text("All together: " + sum).font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.muted)
                    .listRowBackground(Color.clear)
            }
        }
        .scrollContentBackground(.hidden)
        .overlay { if kids.isEmpty { Text("It has started nothing yet").font(Face.line).foregroundStyle(Ink.muted) } }
        .sheetPage(said.isEmpty ? "Subagents" : said.prefix(1).uppercased() + said.dropFirst()) { dismiss() }
    }
}

/// The subagents an agent started here (chat/agent_notes.blood's `kids_block`), in one column: how they stand, and
/// while any works, waits or asks a row each; once all ended, that one line, which a tap opens.
struct KidsBlock: View {
    let project: Project
    /// The agent's chat.
    let chat: String
    let item: Item
    var show: (String) -> Void
    @State private var opened = false
    @Environment(\.stay) private var stay
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let kids = project.kidsFrom(item), sum = project.kidsSum(kids)
        if kids.isEmpty { Text(item.text).font(Face.secondary).foregroundStyle(Ink.muted) } else {
            VStack(alignment: .leading, spacing: 4) {
                let head = HStack(spacing: 8) {
                    Mark(symbol: "person.2", ink: Ink.muted, side: 14)
                    Text("\(kids.count == 1 ? "1 subagent" : "\(kids.count) subagents") · \(sum.words)").font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.muted)
                    if sum.ended { Image(systemName: opened ? "chevron.down" : "chevron.right").font(.system(size: 10)).foregroundStyle(Ink.muted) }
                }
                .frame(minHeight: Tall.small).contentShape(Rectangle())
                // A line that opens nothing is no button: one disabled is drawn faint.
                if sum.ended { Button { stay(); moving { opened.toggle() } } label: { head }.buttonStyle(.plain) } else { head }
                if !sum.ended { TimelineView(.periodic(from: .now, by: 60)) { _ in ForEach(project.kidsWaiting(chat, at: item)) { waiting($0) } } }
                if !sum.ended || opened { ForEach(kids) { row($0) }.transition(.opacity) }
            }
            .opens()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Subagents that wait for one limit: one line, and the ways on taken for all of them (`kids_wait`).
    private func waiting(_ g: KidsWait) -> some View {
        let ways = project.waysOn(g.kids[0]), why = ways.isEmpty ? project.noWays(g.kids[0]) : ""
        return VStack(alignment: .leading, spacing: 6) {
            Text(g.words).font(Face.line.monospacedDigit()).foregroundStyle(Ink.fg)
            if !why.isEmpty { Text(why).font(Face.secondary).foregroundStyle(Ink.muted) }
            Wrap {
                Button("Try Now") { project.go(g.kids, .go) }.buttonStyle(.final(.outline, small: true))
                WayButtons(ways: ways) { project.go(g.kids, $0.how, $0.what) }
                Button("Stop Waiting") { project.go(g.kids, .stop) }.buttonStyle(.final(.ghost, small: true))
            }
        }
        .padding(.leading, 22).padding(.vertical, 4)
    }

    private func row(_ k: Chat) -> some View {
        // Its machine, when another than its agent's, on a line of its own: a long name would hide the news.
        let on = project.kidOn(k)
        let most = size.isAccessibilitySize ? 3 : 1
        return Button { show(k.id) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Mark(symbol: k.agent.symbol, ink: Ink.muted, side: 14)
                VStack(alignment: .leading, spacing: 2) {
                    let head = most > 1 ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 6))
                    head {
                        Text(k.title).font(Face.line).foregroundStyle(Ink.fg).lineLimit(most).frame(maxWidth: .infinity, alignment: .leading)
                        TimelineView(.periodic(from: .now, by: k.busy ? 1 : 60)) { t in
                            Text(k.busy ? duration(Int(t.date.timeIntervalSince(k.since ?? t.date) * 1000)) : k.meter.ms >= 1000 ? duration(k.meter.ms) : "").font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.muted)
                        }
                        // Still: a spinner in each of sixteen would never let the eye rest.
                        if k.busy { BitmapView(bits: Glyph.ring, ink: Ink.muted, scale: 1) } else { Status(chat: k) }
                    }
                    if !on.isEmpty { Text(on).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(most) }
                    if !k.kidNow.isEmpty { Text(k.kidNow).font(Face.secondary).foregroundStyle(k.kidState == "asking" ? Ink.fg : Ink.muted).lineLimit(most) }
                    if !k.wrote.isEmpty { Text(k.wrote).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(most) }
                }
            }
            .padding(.vertical, 4).frame(minHeight: Space.tall).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(k.title)\(on.isEmpty ? "" : " on \(on)"), \(k.kidState)")
        .accessibilityHint("Opens it")
    }
}

/// A bot's folders (bots/bots_view.blood's `folder_list`): the first, where its turns run, the others
/// it works on; under them, apart, what it keeps in its own folder, which is no place it works.
struct FoldersSheet: View {
    let project: Project
    let id: String
    @Environment(\.dismiss) private var dismiss
    @State private var adding = false
    @State private var first: String?

    var body: some View {
        let bot = project.chat(id) ?? Chat(id: id, cwd: project.path)
        let list = bot.places
        List {
            Section {
                ForEach(Array(list.enumerated()), id: \.element) { i, p in
                    // A tap makes one the first, where its turns run (`folder_rows`).
                    Button { first = p } label: {
                        Row(symbol: "folder", title: folderName(p), detail: i == 0 ? "Its turns run here" : p, picked: i == 0) {
                            if i == 0 { Mark(symbol: "checkmark", ink: Ink.fg) }
                        }
                    }
                    .disabled(i == 0 || !bot.mayMove)
                    .listRowBackground(Ink.input)
                    .swipeActions(edge: .trailing) {
                        if list.count > 1 && (i > 0 || bot.mayMove) {
                            Button("Remove", systemImage: "minus.circle") { project.botFolder(id, .remove, p) }.tint(Ink.destructive)
                        }
                    }
                    .accessibilityHint(i == 0 ? "" : "Makes it the first folder")
                }
                if list.count < foldersMax {
                    Button { adding = true } label: { Row(symbol: "folder.badge.plus", title: "Add Folder…") }
                        .listRowBackground(Ink.input)
                }
            } footer: {
                VStack(alignment: .leading, spacing: Scale.space4) {
                    Text(bot.mayMove
                         ? "A new first folder begins a new session there, with a hand-over. Swipe a folder to remove it."
                         : "It works now: its first folder can change once its turn ends.")
                }
                .font(Face.micro).foregroundStyle(Ink.muted)
            }
        }
        .scrollContentBackground(.hidden)
        .sheetPage("Folders") { dismiss() }
        .sheet(isPresented: $adding) {
            FolderBrowser(machine: project.machine) { path in
                adding = false
                project.botFolder(id, .add, path)
            }
        }
        .confirmationDialog(first.map { "Make \(folderName($0)) the first folder?" } ?? "", isPresented: Binding(get: { first != nil }, set: { if !$0 { first = nil } }), titleVisibility: .visible) {
            Button("Make First") { if let p = first { project.botFolder(id, .first, p) }; first = nil }
        } message: {
            Text("\(bot.bot)'s turns run there from now on, in a new session that starts with a hand-over.")
        }
    }
}

/// A size as the window says it (`size_words` in bots/bots.blood): "812 bytes", "4 KB", "1.2 MB".
func sizeWords(_ b: Int) -> String {
    if b < 1024 { return "\(b) \(b == 1 ? "byte" : "bytes")" }
    if b < 1024 * 1024 { return "\((b + 512) / 1024) KB" }
    let tenths = (b * 10 + 512 * 1024) / (1024 * 1024)
    return "\(tenths / 10).\(tenths % 10) MB"
}

/// A bot's schedules (bots/bots_view.blood's `schedule_list`): each one's task, how often in words
/// where that is plain, and when next. The bot adds them (`final schedule`); a swipe removes one,
/// as the Mac's button does (`unschedule`), and a refusal says the server's words.
struct Schedules: View {
    let project: Project
    let id: String
    @Environment(\.dismiss) private var dismiss
    @State private var removing: Int?

    var body: some View {
        let bot = project.chat(id) ?? Chat(id: id, cwd: project.path)
        List {
            if let why = project.refused[id] {
                AlertCard(title: "Not removed", detail: why).listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            Section {
                ForEach(Array(bot.schedules.enumerated()), id: \.offset) { n, x in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(x.line).font(Face.line).foregroundStyle(Ink.fg).lineLimit(2)
                        TimelineView(.everyMinute) { tl in Text(x.words(now: Schedules.ns(tl.date), zone: Schedules.zone())).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1) }
                    }
                    .frame(minHeight: Space.row, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .listRowBackground(Ink.input)
                    .swipeActions(edge: .trailing) {
                        Button("Remove", systemImage: "trash") { removing = n }.tint(Ink.destructive)
                    }
                    .accessibilityAction(named: "Remove") { removing = n }
                }
            } footer: {
                Text("\(bot.bot) sets its schedules itself. Swipe one to remove it.").font(Face.micro).foregroundStyle(Ink.muted)
            }
        }
        .scrollContentBackground(.hidden)
        .sheetPage("Schedules") { dismiss() }
        .confirmationDialog(removing.flatMap { n in n < bot.schedules.count ? "Remove “\(bot.schedules[n].line)”?" : nil } ?? "", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            Button("Remove Schedule", role: .destructive) { if let n = removing { project.unschedule(id, n) }; removing = nil }
        } message: {
            Text("It will not run again.")
        }
    }

    /// A moment in nanoseconds, as the server's records count it (a schedule's `next`).
    static func ns(_ d: Date = Date()) -> Int64 { Int64(d.timeIntervalSince1970 * 1e9) }

    /// This phone's offset from UTC, in seconds: a schedule says when on this clock.
    static func zone() -> Int { TimeZone.current.secondsFromGMT() }
}

/// A new bot's opening over its composer (bots/bots_view.blood's `opening_row`): a reply of its own,
/// its face beside its words, so the composer under it reads as the answer.
struct Opening: View {
    var text: String
    var seed: UInt64
    var body: some View {
        HStack(alignment: .top, spacing: Scale.space4) {
            Avatar(seed: seed, side: 24).padding(.top, 2)
            Text(text).font(Face.reply).foregroundStyle(Ink.fg).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A new bot before its first message (bots/bots_view.blood's `bot_sheet`): its avatar and Shuffle, its
/// name, where it lives (its one folder, picked in the Place sheet its composer's chip opens too),
/// and what it does. What the person wants of it is its first message, in the composer under it.
struct BotSheet: View {
    let project: Project
    var bot: Chat
    var place: () -> Void

    var body: some View {
        VStack(spacing: Scale.space6) {
            Button { moving(Motion.fade) { project.shuffle(bot.id, freshSeed()) } } label: {
                Avatar(seed: bot.seed, side: 64).padding(Scale.space4)
            }
            .buttonStyle(RowStyle())
            .accessibilityLabel("Draw a new avatar")
            Button("Shuffle", systemImage: "shuffle") { project.shuffle(bot.id, freshSeed()) }
                .buttonStyle(.final(.ghost, small: true))
            VStack(alignment: .leading, spacing: 6) {
                Text("Name").font(Face.micro.weight(.medium)).foregroundStyle(Ink.muted)
                TextField("Agent name", text: Binding(get: { bot.bot }, set: { project.nameBot(bot.id, $0) }))
                    .font(Face.sans(17, .medium)).foregroundStyle(Ink.fg)
                    .padding(.horizontal, Scale.space5).frame(minHeight: Tall.control)
                    .background(Ink.input).overlay(Notched().stroke(Ink.hairline, lineWidth: 1))
                Button(action: place) {
                    HStack(spacing: 6) {
                        Image(systemName: "server.rack").font(.system(size: 11)).foregroundStyle(Ink.muted)
                        Text("\(project.machine.name) · \(bot.foldersLabel)").font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1)
                        Mark(symbol: "chevron.right", ink: Ink.muted)
                    }
                    .frame(minHeight: Tall.small).contentShape(Finger())
                }
                .buttonStyle(.plain)
                .padding(.top, Scale.space4)
                .accessibilityLabel("Folder: \(project.machine.name), \(bot.foldersLabel)")
                Opening(text: botOpening(bot, machine: project.machine.name), seed: bot.seed).padding(.top, Scale.space6)
            }
            .frame(maxWidth: 420)
        }
    }
}
