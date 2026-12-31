import SwiftUI
import FinalKit

/// The model list (models/models.blood's `model_rows`): recent picks, then a section for every agent in
/// one order, its models under its name, or one line saying why it lists none and what can be done
/// (the phone installs nothing and signs nothing in). A started chat stays on its agent: another's
/// models start a new chat in the same place with the draft (`elsewhere`). A bot takes any.
struct ModelPicker: View {
    let project: Project
    let id: String
    /// Another agent's model taken in a started chat.
    var elsewhere: (String) -> Void = { _ in }
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var find = ""
    @State private var older = false

    var key: String { project.address + "#" + id }
    var current: String {
        if let c = project.chat(id) { return c.chosen }
        return model.picks[key] ?? project.defaultModel
    }
    /// The agent a started chat keeps (`App.chat_agent`), none for a bot.
    var only: Agent? { project.chat(id).flatMap { $0.isBot || ($0.items.isEmpty && !$0.busy) ? nil : $0.agent } }

    var body: some View {
        let f = find.lowercased()
        let shown = project.models.filter { f.isEmpty || $0.name.lowercased().contains(f) || $0.series.lowercased().contains(f) || $0.agent.title.lowercased().contains(f) }
        let recent = f.isEmpty ? Kept.recentModels.filter { r in (only == nil || Agent.of(r) == only) && project.models.contains { $0.series == splitLevel(r).0 } } : []
        ScrollViewReader { reader in List {
            if !recent.isEmpty {
                Section { ForEach(recent, id: \.self) { r in recentRow(r) } }
                header: { SectionLabel(text: "Recent", rule: false) }
            }
            ForEach(Agent.allCases, id: \.self) { a in
                let ms = shown.filter { $0.agent == a && (older || !$0.older || !f.isEmpty) }
                let far = only.map { $0 != a } ?? false
                if !ms.isEmpty {
                    Section {
                        // One that lists its models signed out (Claude Code) says so once a turn here failed on it.
                        if let k = project.keys[a.command] { note("API key ••••\(k)", "") }
                        if project.cannotRun(a) { note("Signed out on \(project.machine.name)", "Sign in from Final on your Mac.") }
                        if a == Agent.of(current), project.chat(id).map({ $0.blank || $0.agent == a && !$0.far }) ?? true { account(a) }
                        ForEach(ms) { m in
                            ModelRow(m: m, current: current, ran: far ? "New chat" : ran(m)) { take($0, far: far) }
                        }
                    } header: {
                        HStack {
                            SectionLabel(text: a.title, symbol: a.symbol, rule: false)
                            Spacer()
                            // A subagent's on another machine are that machine's, which this server does not tell of.
                            if project.chat(id)?.far != true { Text(headLeft(project.limitsOf(a, project.accountOf(id, a)), now: Int64(Date().timeIntervalSince1970 * 1e9))).font(Face.micro.monospacedDigit()).foregroundStyle(Ink.muted).textCase(nil) }
                        }
                    }
                    .id(a)
                } else if !project.models.contains(where: { $0.agent == a }), f.isEmpty || a.title.lowercased().contains(f), project.agentState(a) != "listed" {
                    Section { whyNone(a) } header: { SectionLabel(text: a.title, symbol: a.symbol, rule: false) }
                    .id(a)
                }
            }
            if f.isEmpty, shown.contains(where: \.older), !older {
                Button("Older Models") { withAnimation(Motion.room) { older = true } }.font(Face.line).foregroundStyle(Ink.muted)
            }
        }
        #if DEBUG
        // `modelscroll <agent>` (its section to the top, as a scroll there: claude, codex, antigravity, grok).
        .onChange(of: Debug.Inject.shared.count) {
            let l = Debug.Inject.shared.line
            if l.hasPrefix("modelscroll "), let a = Agent(rawValue: String(l.dropFirst(12))) { reader.scrollTo(a, anchor: .top) }
        }
        #endif
        }
        .scrollContentBackground(.hidden)
        .searchable(text: $find, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find a model")
        .sheetPage("Model") { dismiss() }
        .task { project.askModels(id) }
        #if DEBUG
        // `takemodel <pick>` (a tap on that model's row, or its level in the row's menu), `modelretry`
        // (an agent's Retry).
        .onChange(of: Debug.Inject.shared.count) {
            let l = Debug.Inject.shared.line
            if l.hasPrefix("takemodel ") { let p = String(l.dropFirst(10)); take(p, far: only.map { $0 != Agent.of(p) } ?? false) }
            if l == "modelretry" { project.askModels(id, retry: true) }
        }
        #endif
    }

    /// Why agent `a` lists no models here, and what answers it: its maker's page for one
    /// not installed; the Mac, for one signed out; Retry, which asks it again, for one that stopped or was silent.
    @ViewBuilder private func whyNone(_ a: Agent) -> some View {
        // A failed sign-in here says it, whatever its list said (`App.cannot_run`).
        let m = project.machine.name, listed = project.agentState(a), state = listed != "missing" && project.cannotRun(a) ? "signedout" : listed
        let (said, then) = switch state {
        case "missing": ("Not installed on \(m)", "")
        case "signedout": ("Signed out on \(m)", "Sign in from Final on your Mac.")
        case "failed": ("Stopped before it listed its models", "")
        case "silent": ("Gave no models in 30 seconds", "")
        default: ("Asking for its models…", "")
        }
        note(said, then)
        if state == "missing" {
            Link(destination: a.page) { Row(symbol: "safari", title: "How to Install") }.listRowBackground(Ink.input)
        }
        if state == "failed" || state == "silent" {
            Button { project.askModels(id, retry: true) } label: { Row(symbol: "arrow.clockwise", title: "Retry") }
                .listRowBackground(Ink.input)
        }
    }

    /// Which of CLI `a`'s sign-ins the chat runs on, where there are several.
    @ViewBuilder private func account(_ a: Agent) -> some View {
        let all = project.accountsFor(a), who = project.accountOf(id, a)
        if !all.isEmpty {
            Menu {
                Picker("Account", selection: Binding(get: { who }, set: { project.useAccount(id, a, $0) })) { ForEach(all, id: \.id) { Text($0.title).tag($0.id) } }
            } label: {
                Row(symbol: "person.crop.circle", title: "Account", detail: all.first { $0.id == who }?.title ?? "") { Mark(symbol: "chevron.up.chevron.down") }
            }
            .listRowBackground(Ink.input)
        }
    }

    /// Why an agent cannot run here, and what answers it, in a muted line.
    private func note(_ said: String, _ then: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(said).font(Face.line).foregroundStyle(Ink.muted)
            if !then.isEmpty { Text(then).font(Face.secondary).foregroundStyle(Ink.muted) }
        }
        .frame(minHeight: Tall.small, alignment: .leading)
        .accessibilityElement(children: .combine)
        .listRowBackground(Ink.input)
    }

    /// A recent pick as the Mac's list has it: the model's name now, its agent and level beside.
    private func recentRow(_ r: String) -> some View {
        let (series, level) = splitLevel(r)
        let a = Agent.of(r)
        let name = project.models.first { $0.series == series }?.name ?? modelLabel(series)
        return Button { take(r, far: false) } label: {
            Row(symbol: a.symbol, title: name, detail: level.isEmpty ? a.title : a.title + " · " + levelLabel(level), picked: r == current) { if r == current { Mark(symbol: "checkmark", ink: Ink.fg) } }
        }
        .listRowBackground(Ink.input)
    }

    /// A chat on its agent's default says what that turned out to be, as its chip does.
    private func ran(_ m: Model) -> String {
        guard m.series.isEmpty, splitLevel(current).0.isEmpty, let c = project.chat(id), !c.model.isEmpty else { return "" }
        return modelLabel(c.model)
    }

    /// Picks a model; another agent's in a started chat goes on elsewhere.
    private func take(_ pick: String, far: Bool) {
        dismiss()
        if far { elsewhere(pick) } else { model.choose(pick, for: id, in: project) }
    }
}

/// A model: its name and what it is for, its maker's facts under them; a model with reasoning
/// levels offers them as a menu.
struct ModelRow: View {
    var m: Model
    var current: String
    /// What its detail says in place of what it is for: what the agent's default turned out to be,
    /// for a chat on it, or what picking it does ("New chat").
    var ran = ""
    var take: (String) -> Void
    var body: some View {
        let (series, level) = splitLevel(current)
        let picked = series == m.series
        Group {
            if m.levels.isEmpty {
                Button { take(m.series) } label: { row(picked, "") }
            } else {
                Menu {
                    // The agent's own default first, as the Mac's level steps start from it.
                    Button { take(m.series) } label: { if picked && level.isEmpty { Label("Default", systemImage: "checkmark") } else { Text("Default") } }
                    ForEach(m.levels, id: \.self) { l in
                        Button { take(m.series + "@" + l) } label: { if picked && level == l { Label(levelLabel(l), systemImage: "checkmark") } else { Text(levelLabel(l)) } }
                    }
                } label: { row(picked, picked && !level.isEmpty ? levelLabel(level) : "") }
            }
        }
        .listRowBackground(Ink.input)
    }

    /// Its row, and under it what its maker's page says (`aboutLine`: the maker, the context, the
    /// list price an API key pays), the Mac's panel folded to a line.
    private func row(_ picked: Bool, _ level: String) -> some View {
        let facts = aboutLine(m)
        return VStack(alignment: .leading, spacing: 0) {
            Row(symbol: nil, title: m.name, detail: ran.isEmpty ? m.about : ran) {
                if !level.isEmpty { Text(level).font(Face.secondary).foregroundStyle(Ink.muted) }
                if !m.levels.isEmpty { Mark(symbol: "chevron.up.chevron.down") } else if picked { Mark(symbol: "checkmark", ink: Ink.fg) }
            }
            if !facts.isEmpty {
                Text(facts).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1).truncationMode(.middle)
                    .padding(.horizontal, 12).padding(.top, -6).padding(.bottom, 8)
            }
        }
        .background { if picked { Picked() } }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Where a new chat works: the folder itself, a new worktree made from its first message, or a
/// worktree already there.
struct PlacePicker: View {
    let project: Project
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var trees: [(path: String, branch: String, changes: String)] = []
    @State private var branch = ""
    /// What is uncommitted in the folder itself (`changesNote`), "" when clean.
    @State private var changes = ""
    @State private var git = true
    @State private var loading = true
    @State private var browsing: Machine?

    var key: String { project.address + "#" + id }
    var current: String { model.places[key] ?? project.path }
    /// A bot not started yet picks only its folder: its turns run there, never in a worktree.
    var isBot: Bool { project.chat(id)?.isBot ?? false }

    /// The folders of every machine kept here but this one, each machine's in its own section.
    private var elsewhere: [(machine: Kept.Machine, paths: [String])] {
        model.kept.map { m in (m, m.projects.filter { m.remote.at($0) != project.address }) }
    }

    var body: some View {
        // A bot with no other folder kept to pick from goes straight to its machine's folders.
        if isBot && elsewhere.count <= 1 && elsewhere.allSatisfy(\.paths.isEmpty) {
            FolderBrowser(machine: project.machine) { go(project.machine.remote.at($0)) }
        } else { list }
    }

    private var list: some View {
        List {
            if !isBot { Section {
                // What can be made first, then what there is, as the Mac's Line list.
                if git { pickRow("New worktree", detail: "A branch of its own, named from the first message", symbol: "plus", value: "+") }
                pickRow("Local", detail: branch.isEmpty ? project.path : branch, symbol: "laptopcomputer", value: project.path, changes: changes)
            } footer: { if !git && !loading { Text("Not a git repository: chats work in the folder itself.").font(Face.secondary) } } }
            if !trees.isEmpty && !isBot {
                Section {
                    ForEach(trees, id: \.path) { t in pickRow((t.path as NSString).lastPathComponent, detail: t.branch, symbol: "arrow.triangle.branch", value: t.path, changes: t.changes) }
                } header: { SectionLabel(text: "Worktrees", rule: false) }
            }
            if loading && !isBot { HStack { Spinner(); Text("Looking…").font(Face.secondary).foregroundStyle(Ink.muted) }.listRowBackground(Color.clear) }
            // Another folder, on this machine or another: the chat starts there, by that
            // machine's link (`App.place_new`).
            ForEach(elsewhere, id: \.machine.address) { e in
                let m = model.machine(e.machine.address)
                Section {
                    if isBot && e.machine.address == project.machine.id {
                        Row(symbol: "folder", title: (project.path as NSString).lastPathComponent, detail: project.path, picked: true) { Mark(symbol: "checkmark", ink: Ink.fg) }
                            .listRowBackground(Ink.input)
                    }
                    ForEach(e.paths, id: \.self) { path in
                        Button { go(e.machine.remote.at(path)) } label: {
                            Row(symbol: "folder", title: (path as NSString).lastPathComponent, detail: (path as NSString).deletingLastPathComponent)
                        }
                        .listRowBackground(Ink.input)
                    }
                    Button { browsing = m } label: { Row(symbol: "folder.badge.plus", title: "Other Folder…") }
                        .listRowBackground(Ink.input)
                } header: { SectionLabel(text: m.name, rule: false) }
            }
        }
        .scrollContentBackground(.hidden)
        .sheetPage(isBot ? "Folder" : "Place") { dismiss() }
        .task { if !isBot { await scan() } }
        .sheet(item: $browsing) { m in
            FolderBrowser(machine: m) { path in browsing = nil; go(m.remote.at(path)) }
        }
    }

    /// Starts it in folder `address` instead, its draft going along.
    private func go(_ address: String) {
        dismiss()
        if address != project.address { model.move(project, id, to: address) }
    }

    /// A place to pick, what is uncommitted there (`changes`, as the Mac's Line list has it) at
    /// its end in small muted figures, before the check of the one chosen.
    private func pickRow(_ title: String, detail: String, symbol: String, value: String, changes: String = "") -> some View {
        Button { model.places[key] = value; dismiss() } label: {
            Row(symbol: symbol, title: title, detail: detail, picked: current == value) {
                if !changes.isEmpty { Text(changes).font(Face.micro.monospacedDigit()).foregroundStyle(Ink.muted).lineLimit(1).accessibilityLabel(changesSaid(changes)) }
                if current == value { Mark(symbol: "checkmark", ink: Ink.fg) }
            }
        }
        .listRowBackground(Ink.input)
    }

    private func scan() async {
        let out = (try? await project.machine.run(Script.scan, [project.path])) ?? ""
        (branch, changes) = scanChanges(out)
        git = !branch.isEmpty
        trees = scanTrees(out, under: project.path)
        loading = false
    }
}

/// The meter opened, as the Mac's panel, a person's four questions in their order: is there
/// room (a sentence with the percent, one gauge, and the one sentence that says what the number
/// is), what fills it (four parts, largest first, each its share in words), what it cost so far
/// (sentences; a bot's own and its subagents' apart), and what to do, with what it does under it:
/// Compact now.
struct MeterSheet: View {
    let project: Project
    let id: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            if let c = project.chat(id) {
                let m = c.meter
                let note = m.roomNote(who: c.isBot ? c.bot : Agent.of(c.pick).who)
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(m.says).font(Face.sans(22, .medium)).foregroundStyle(Ink.fg)
                            Spacer()
                            if m.window > 0 { Text(m.percent).font(Face.sans(22, .medium).monospacedDigit()).foregroundStyle(ink(m)) }
                        }
                        if m.window > 0 { Gauge(share: m.share, ink: ink(m), width: nil, height: 10) }
                        Text(note).font(Face.secondary).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(m.window > 0 ? "\(m.says), \(m.percent) full. \(note)" : "\(m.says). \(note)")
                    let shares = c.contextShares
                    if !shares.isEmpty {
                        Separator(label: "What fills it")
                        ForEach(shares) { s in
                            HStack(alignment: .firstTextBaseline) {
                                Text(s.label).font(Face.line).foregroundStyle(Ink.fg).lineLimit(1)
                                Spacer()
                                Text(shareWords(s.tokens, m.context)).font(Face.secondary).foregroundStyle(Ink.muted)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    if !c.far {
                        Separator(label: "Limits")
                        ForEach(Array(limitLines(c.agent, project.limitsOf(c.agent, project.accountOf(id, c.agent)), now: Int64(Date().timeIntervalSince1970 * 1e9)).enumerated()), id: \.offset) { _, l in
                            HStack(alignment: .firstTextBaseline) {
                                if !l.name.isEmpty { Text(l.name).font(Face.line).foregroundStyle(Ink.fg).lineLimit(1); Spacer() }
                                Text(l.words).font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    let lines = spentLines(m, kids: c.isBot ? project.spent(id) : Meter(), name: c.bot)
                    if !lines.isEmpty {
                        Separator(label: "So far")
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(lines.enumerated()), id: \.offset) { i, l in
                                Text(l).font(Face.secondary.monospacedDigit()).foregroundStyle(i == 0 ? Ink.fg : Ink.muted).lineLimit(1).truncationMode(.tail)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Separator()
                    VStack(alignment: .leading, spacing: 6) {
                        Button("Compact now") { project.compact(id); dismiss() }
                            .buttonStyle(.final(.primary)).disabled(!project.canCompact(id))
                        Text("A new session that starts with a hand-over").font(Face.secondary).foregroundStyle(Ink.muted)
                    }
                }
                .padding(Space.column)
            }
        }
        .sheetPage("Context") { dismiss() }
    }

    /// The reading's ink as the Mac's: muted, fg from 80%, destructive from 95%.
    private func ink(_ m: Meter) -> Color { m.fill == 2 ? Ink.destructive : m.fill == 1 ? Ink.fg : Ink.muted }
}

/// A reply as plain text to select part of: the selection's menu and the bar's button quote it
/// into the composer, as the Mac's ⇧⌘C quotes what is selected.
struct SelectSheet: View {
    var text: String
    var quote: (String) -> Void
    @State private var picked = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Selectable(text: text, picked: $picked, quote: quote)
            .padding(.horizontal, Space.column - 5)
            .toolbar {
                ToolbarItem(placement: .bottomBar) {
                    Button(picked.isEmpty ? "Quote All" : "Quote Selection", systemImage: "text.quote") { quote(picked.isEmpty ? text : picked) }
                        .labelStyle(.titleAndIcon)
                }
            }
            .sheetPage("Select Text", detents: [.large]) { dismiss() }
    }
}

/// UIKit's text view, read-only and selectable, whose selection menu has Quote.
struct Selectable: UIViewRepresentable {
    var text: String
    @Binding var picked: String
    var quote: (String) -> Void

    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.isEditable = false
        v.isSelectable = true
        v.backgroundColor = .clear
        v.adjustsFontForContentSizeCategory = true
        v.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: UIFont(name: "Geist-Regular", size: 16) ?? .systemFont(ofSize: 16))
        v.textColor = UIColor(Ink.fg)
        v.text = text
        v.delegate = context.coordinator
        return v
    }
    func updateUIView(_ v: UITextView, context: Context) { context.coordinator.parent = self }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: Selectable
        init(_ p: Selectable) { parent = p }
        func textViewDidChangeSelection(_ v: UITextView) {
            let r = v.selectedRange
            parent.picked = r.length > 0 ? (v.text as NSString).substring(with: r) : ""
        }
        func textView(_ v: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
            let picked = (v.text as NSString).substring(with: range)
            let q = UIAction(title: "Quote", image: UIImage(systemName: "text.quote")) { [weak self] _ in self?.parent.quote(picked) }
            return UIMenu(children: [q] + suggestedActions)
        }
    }
}
