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

/// A bot's title strip under the bar (view/bots.blood's `header`): its folders (the first and
/// "+N"), its schedules (how many, when the soonest runs) and what it has at work ("2 working",
/// its spinner turning, else "3 agents"), each a quiet chip that opens its list; nothing of one
/// that has nothing to say.
struct BotStrip: View {
    let project: Project
    var bot: Chat
    var open: (ChatView.Sheet) -> Void

    var body: some View {
        let timers = bot.timersLabel(today: Schedules.today())
        let kids = project.kidsLabel(bot.id)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Scale.space2) {
                strip(symbol: "folder", label: bot.foldersLabel, said: "Folders") { open(.folders) }
                if !timers.isEmpty { strip(symbol: "clock", label: timers, said: "Schedules") { open(.schedules) } }
                if !kids.isEmpty {
                    Button { open(.agents) } label: {
                        HStack(spacing: 6) {
                            if kids.hasSuffix(" working") { Spinner() } else { Mark(symbol: "person.2", ink: Ink.muted, side: 14) }
                            Text(kids).font(Face.secondary.weight(.medium)).foregroundStyle(Ink.muted).lineLimit(1)
                        }
                        .padding(.horizontal, 8).frame(height: 32).contentShape(Rectangle())
                    }
                    .buttonStyle(ChipStyle())
                    .accessibilityLabel("Agents: \(kids)")
                }
            }
            .padding(.horizontal, Space.column - 8)
        }
        .padding(.vertical, Scale.space2)
        .background(Ink.body)
    }

    private func strip(symbol: String, label: String, said: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Mark(symbol: symbol, ink: Ink.muted, side: 14)
                Text(label).font(Face.secondary.weight(.medium).monospacedDigit()).foregroundStyle(Ink.muted).lineLimit(1)
            }
            .padding(.horizontal, 8).frame(height: 32).contentShape(Rectangle())
        }
        .buttonStyle(ChipStyle())
        .accessibilityLabel("\(said): \(label)")
    }
}

/// What a bot started (view/bots.blood's `kids_list`, ⌘E on the Mac): the chats at work, then
/// those that ended unseen, then the rest (`kidsNow`); one row each, its mark, title, where it
/// works, what it used and its last line. A tap opens one (a message there steers it; its title
/// strip leads back), and a working one has Stop.
struct AgentsSheet: View {
    let project: Project
    let bot: String
    var open: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            let kids = project.kidsNow(bot)
            List {
                ForEach(kids) { k in
                    HStack(spacing: Scale.space4) {
                        Button { open(k.id) } label: {
                            HStack(spacing: Scale.space4) {
                                Status(chat: k).frame(width: 14)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(k.title).font(Face.line.weight(.medium)).foregroundStyle(Ink.fg).lineLimit(1)
                                    let d = project.kidDetail(k)
                                    if !d.isEmpty { Text(d).font(Face.secondary).foregroundStyle(k.failed ? Ink.destructive : Ink.muted).lineLimit(2) }
                                }
                                Spacer(minLength: 4)
                            }
                            .frame(minHeight: 52)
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
            .sheetPage(project.kidsLabel(bot).isEmpty ? "Agents" : project.kidsLabel(bot).capitalizedFirst) { dismiss() }
        }
        .presentationDetents([.medium, .large])
    }
}

extension String {
    /// "2 working" as a title: "2 working"; "agents" as "Agents".
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// A bot's folders (view/bots.blood's `folder_list`): the first, where its turns run, the others
/// it works on, then its own folder with what it keeps there. Read-only: the Mac changes them.
struct FoldersSheet: View {
    var bot: Chat
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Array(bot.places.enumerated()), id: \.offset) { i, p in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(folderName(p)).font(Face.line).foregroundStyle(Ink.fg).lineLimit(1)
                            Text(i == 0 ? "Its turns run here · " + p : p).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1).truncationMode(.head)
                        }
                        .frame(minHeight: 44, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        .listRowBackground(Ink.input)
                    }
                    // Its own folder, what it keeps across its contexts, as its server counts it.
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Its own folder").font(Face.line).foregroundStyle(Ink.fg).lineLimit(1)
                        Text(bot.keptFiles == 0 ? "Nothing yet" : "\(bot.keptFiles) \(bot.keptFiles == 1 ? "file" : "files") · \(FoldersSheet.size(bot.keptBytes))").font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1)
                    }
                    .frame(minHeight: 44, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .listRowBackground(Ink.input)
                } footer: {
                    Text("Folders are set from Final on a Mac.").font(Face.micro).foregroundStyle(Ink.muted)
                }
            }
            .scrollContentBackground(.hidden)
            .sheetPage("Folders") { dismiss() }
        }
        .presentationDetents([.medium, .large])
    }

    /// A size as the window says it (`size_words` in bots.blood): "812 bytes", "4 KB", "1.2 MB".
    static func size(_ b: Int) -> String {
        if b < 1024 { return "\(b) \(b == 1 ? "byte" : "bytes")" }
        if b < 1024 * 1024 { return "\((b + 512) / 1024) KB" }
        let tenths = (b * 10 + 512 * 1024) / (1024 * 1024)
        return "\(tenths / 10).\(tenths % 10) MB"
    }
}

/// A bot's schedules (view/bots.blood's `schedule_list`): each one's task, how often in words
/// where that is plain, and when next. Read-only: the bot sets them, and the Mac removes them.
struct Schedules: View {
    var bot: Chat
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let today = Schedules.today()
        NavigationStack {
            List {
                ForEach(Array(bot.schedules.enumerated()), id: \.offset) { _, x in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(x.line).font(Face.line).foregroundStyle(Ink.fg).lineLimit(2)
                        Text(x.words(today: today)).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1)
                    }
                    .frame(minHeight: 44, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .listRowBackground(Ink.input)
                }
            }
            .scrollContentBackground(.hidden)
            .sheetPage("Schedules") { dismiss() }
        }
        .presentationDetents([.medium, .large])
    }

    /// Today's date on this phone's clock, as a machine's clock text starts ("2026-12-25").
    static func today() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}

/// A new bot's opening over its composer (view/bots.blood's `opening_row`): a reply of its own,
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
                    Text("\(project.machine.name) · \(bot.foldersLabel)").font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1)
                }
                .padding(.top, Scale.space4)
                .accessibilityElement(children: .combine)
                Opening(text: botOpening(bot, machine: project.machine.name, notes: notes), seed: bot.seed).padding(.top, Scale.space6)
            }
            .frame(maxWidth: 420)
        }
        .onAppear { notes = project.botNotes[bot.id] ?? "" }
    }
}
