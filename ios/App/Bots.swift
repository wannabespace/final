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
                Text("Give it a task below. It plans, starts agents with final spawn, and is told when each ends.").font(Face.secondary).foregroundStyle(Ink.muted)
            }
            .frame(maxWidth: 420)
        }
        .onAppear { notes = project.botNotes[bot.id] ?? "" }
    }
}
