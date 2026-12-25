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

    var body: some View {
        let (st, n) = project.botState(bot)
        HStack(spacing: Scale.space5) {
            Avatar(seed: bot.seed, side: 24)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(bot.title).font(Face.row).foregroundStyle(Ink.fg).lineLimit(1)
                    Spacer(minLength: 8)
                    Status(chat: bot).frame(width: 22, alignment: .trailing)
                }
                HStack(spacing: 6) {
                    Mark(symbol: bot.agent.symbol, ink: Ink.muted)
                    Text(project.label(bot.pick.isEmpty ? bot.model : bot.pick)).lineLimit(1)
                    Text(botWords(st, n)).foregroundStyle(st == .failed ? Ink.destructive : st == .needsYou ? Ink.fg : Ink.muted).lineLimit(1).layoutPriority(1)
                }
                .font(Face.secondary).foregroundStyle(Ink.muted)
            }
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The board over a bot's transcript (view/bots.blood's `board`): the chats it started, working ones
/// first, then the newest four done, and "N earlier" for the rest; each opens, a working one stops.
struct Board: View {
    let project: Project
    let bot: Chat
    var open: (String) -> Void
    @State private var all = false

    var body: some View {
        let kids = project.kids(bot.id)
        let working = kids.filter(\.busy)
        let done = Array(kids.filter { !$0.busy }.reversed())
        let shown = working + (all ? done : Array(done.prefix(4)))
        let earlier = kids.count - shown.count
        let sum = project.spent(bot.id).totals
        if !kids.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 8) {
                    SectionLabel(text: "\(kids.count) \(kids.count == 1 ? "agent" : "agents")" + (working.isEmpty ? "" : " · \(working.count) working"), rule: false)
                    Spacer(minLength: 8)
                    if !sum.isEmpty { Text(sum).font(Face.micro.monospacedDigit()).foregroundStyle(Ink.muted).lineLimit(1) }
                }
                .padding(.bottom, Scale.space2)
                ForEach(shown) { k in BoardRow(project: project, kid: k) { open(k.id) } }
                if earlier > 0 || (all && done.count > 4) {
                    Button { withAnimation(Motion.room) { all.toggle() } } label: {
                        HStack(spacing: 6) {
                            Mark(symbol: all ? "chevron.up" : "chevron.down")
                            Text(all ? "Fewer" : "\(earlier) earlier").font(Face.secondary).foregroundStyle(Ink.muted)
                        }
                        .frame(minHeight: 32)
                    }
                    .buttonStyle(QuietButtonStyle())
                }
                DitherRule().padding(.top, Scale.space4)
            }
        }
    }
}

/// A bot's folders, as the window's title strip has them: the first, where its turns run, and how
/// many more, that opens their list, and its own folder with what it keeps there. Read-only: the
/// window changes them.
struct Folders: View {
    var bot: Chat
    @State private var open = false

    var body: some View {
        let places = bot.places
        do {
            VStack(alignment: .leading, spacing: 1) {
                Button { withAnimation(Motion.room) { open.toggle() } } label: {
                    HStack(spacing: 6) {
                        Mark(symbol: "folder", ink: Ink.muted)
                        Text(Folders.name(places[0]) + (places.count > 1 ? " +\(places.count - 1)" : "")).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1)
                        Mark(symbol: open ? "chevron.up" : "chevron.down", ink: Ink.muted)
                    }
                    .frame(minHeight: 32)
                }
                .buttonStyle(QuietButtonStyle())
                .accessibilityLabel("Folders: \(places.map(Folders.name).joined(separator: ", "))")
                if open {
                    ForEach(Array(places.enumerated()), id: \.offset) { i, p in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Folders.name(p)).font(Face.line).foregroundStyle(Ink.fg).lineLimit(1)
                            Text(i == 0 ? "Its turns run here" : p).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1).truncationMode(.head)
                        }
                        .padding(.horizontal, Scale.space5)
                        .frame(minHeight: 44, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                    // Its own folder, what it keeps across its contexts, as its server counts it.
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Its own folder").font(Face.line).foregroundStyle(Ink.fg).lineLimit(1)
                        Text(bot.keptFiles == 0 ? "Nothing yet" : "\(bot.keptFiles) \(bot.keptFiles == 1 ? "file" : "files") · \(Folders.size(bot.keptBytes))").font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1)
                    }
                    .padding(.horizontal, Scale.space5)
                    .frame(minHeight: 44, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    /// A size as the window says it (`size_words` in bots.blood): "812 bytes", "4 KB", "1.2 MB".
    static func size(_ b: Int) -> String {
        if b < 1024 { return "\(b) \(b == 1 ? "byte" : "bytes")" }
        if b < 1024 * 1024 { return "\((b + 512) / 1024) KB" }
        let tenths = (b * 10 + 512 * 1024) / (1024 * 1024)
        return "\(tenths / 10).\(tenths % 10) MB"
    }

    /// A folder's last name, as the window's place names say it.
    static func name(_ path: String) -> String {
        let trimmed = path.hasSuffix("/") ? String(path.dropLast()) : path
        return trimmed.split(separator: "/").last.map(String.init) ?? path
    }
}

/// A bot's schedules, as the window's title strip has them: one quiet line, a clock with how many
/// and when the soonest runs, that opens their list (each one's task, how often and when next).
/// Read-only: the bot sets them, and the window removes them.
struct Schedules: View {
    var bot: Chat
    @State private var open = false

    var body: some View {
        let today = Schedules.today()
        let label = bot.timersLabel(today: today)
        if !label.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                Button { withAnimation(Motion.room) { open.toggle() } } label: {
                    HStack(spacing: 6) {
                        Mark(symbol: "clock", ink: Ink.muted)
                        Text(label).font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.muted).lineLimit(1)
                        Mark(symbol: open ? "chevron.up" : "chevron.down", ink: Ink.muted)
                    }
                    .frame(minHeight: 32)
                }
                .buttonStyle(QuietButtonStyle())
                .accessibilityLabel("Schedules: \(label)")
                if open {
                    ForEach(Array(bot.schedules.enumerated()), id: \.offset) { _, x in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(x.line).font(Face.line).foregroundStyle(Ink.fg).lineLimit(1)
                            Text(x.words(today: today)).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1)
                        }
                        .padding(.horizontal, Scale.space5)
                        .frame(minHeight: 44, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    /// Today's date on this phone's clock, as a machine's clock text starts ("2026-12-25").
    static func today() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}

/// One chat on a bot's board: status, title, model and place over its last line, what it used,
/// and Stop while it works.
struct BoardRow: View {
    let project: Project
    var kid: Chat
    var open: () -> Void

    var body: some View {
        let used = kid.meter.tokens > 0 ? count(kid.meter.tokens) + (kid.meter.priced ? " · " + money(kid.meter.cost) : "") : ""
        let about = project.label(kid.pick.isEmpty ? kid.model : kid.pick) + " · " + (kid.branch.isEmpty ? (kid.cwd as NSString).lastPathComponent : kid.branch)
        let last = kid.kidLast
        HStack(spacing: Scale.space4) {
            Button(action: open) {
                HStack(spacing: Scale.space4) {
                    Status(chat: kid).frame(width: 14)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(kid.title).font(Face.line.weight(.medium)).foregroundStyle(Ink.fg).lineLimit(1)
                            Text(about).font(Face.micro).foregroundStyle(Ink.muted).lineLimit(1)
                        }
                        if !last.isEmpty {
                            Text(last).font(Face.secondary).foregroundStyle(kid.failed ? Ink.destructive : Ink.muted).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 4)
                    if !used.isEmpty { Text(used).font(Face.micro.monospacedDigit()).foregroundStyle(Ink.muted) }
                }
                .padding(.horizontal, Scale.space5)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowStyle())
            .accessibilityLabel("\(kid.title), \(kid.kidState)")
            if kid.busy {
                IconButton(symbol: "stop.fill", label: "Stop \(kid.title)") { project.interrupt(kid.id) }
            }
        }
        .contextMenu {
            Button("Open", systemImage: "arrow.up.right") { open() }
            if kid.busy { Button("Stop", systemImage: "stop.fill", role: .destructive) { project.interrupt(kid.id) } }
        }
    }
}

/// A new bot before its first message (view/bots.blood's `bot_sheet`): its avatar and Shuffle, its
/// name, its standing instructions for its notes, where it lives, and what it does.
struct BotSheet: View {
    let project: Project
    var bot: Chat
    @State private var notes = ""

    var body: some View {
        VStack(spacing: Scale.space6) {
            Button { withAnimation(Motion.fade) { project.shuffle(bot.id, freshSeed()) } } label: {
                Avatar(seed: bot.seed, side: 64).padding(Scale.space4)
            }
            .buttonStyle(RowStyle())
            .accessibilityLabel("Draw a new avatar")
            Button("Shuffle", systemImage: "shuffle") { project.shuffle(bot.id, freshSeed()) }
                .buttonStyle(.final(.ghost, small: true))
            VStack(alignment: .leading, spacing: 6) {
                Text("Name").font(Face.micro.weight(.medium)).foregroundStyle(Ink.muted)
                TextField("Bot name", text: Binding(get: { bot.bot }, set: { project.nameBot(bot.id, $0) }))
                    .font(Face.sans(17, .medium)).foregroundStyle(Ink.fg)
                    .padding(.horizontal, Scale.space5).frame(height: 40)
                    .background(Ink.input).overlay(Notched().stroke(Ink.hairline, lineWidth: 1))
                Text("Standing instructions").font(Face.micro.weight(.medium)).foregroundStyle(Ink.muted).padding(.top, Scale.space2)
                TextField("Optional: how it works, what it knows", text: $notes, axis: .vertical)
                    .font(Face.line).foregroundStyle(Ink.fg).lineLimit(1...4)
                    .padding(.horizontal, Scale.space5).padding(.vertical, Scale.space4)
                    .background(Ink.input).overlay(Notched().stroke(Ink.hairline, lineWidth: 1))
                    .onChange(of: notes) { _, n in project.botNotes[bot.id] = n }
                Text("Kept in its own notes file, which the bot reads and rewrites itself.").font(Face.micro).foregroundStyle(Ink.muted)
                HStack(spacing: 6) {
                    Image(systemName: "server.rack").font(.system(size: 11)).foregroundStyle(Ink.muted)
                    Text("Lives on \(project.machine.name) · \(project.name)").font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1)
                }
                .padding(.top, Scale.space4)
                Text("Give it a task below. It plans, starts agents, sets its own schedules, and is told when each agent ends.").font(Face.secondary).foregroundStyle(Ink.muted)
            }
            .frame(maxWidth: 420)
        }
        .onAppear { notes = project.botNotes[bot.id] ?? "" }
    }
}
