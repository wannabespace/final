import SwiftUI
import FinalKit

/// The model list: recent picks, then each agent's models in its own group (only the chat's
/// agent once it has started), each model with its reasoning levels.
struct ModelPicker: View {
    let project: Project
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var find = ""
    @State private var older = false

    var key: String { project.address + "#" + id }
    var current: String {
        if let c = project.chat(id) { return c.pick.isEmpty ? c.model : c.pick }
        return model.picks[key] ?? Kept.lastModel
    }

    var body: some View {
        let choices = project.choices(for: project.chat(id))
        let f = find.lowercased()
        let shown = choices.filter { f.isEmpty || $0.name.lowercased().contains(f) || $0.series.lowercased().contains(f) || $0.agent.title.lowercased().contains(f) }
        let recent = f.isEmpty ? Kept.recentModels.filter { r in choices.contains { $0.series == splitLevel(r).0 } } : []
        NavigationStack {
            List {
                if choices.isEmpty, let c = project.chat(id) {
                    // A started chat keeps its agent, and its machine's server has not listed that agent's models.
                    Text("\(c.agent.title) has not listed its models on \(project.machine.name). The chat goes on with \(c.model.isEmpty ? "its model" : modelLabel(c.model)).")
                        .font(Face.secondary).foregroundStyle(Ink.muted)
                }
                if !recent.isEmpty {
                    Section { ForEach(recent, id: \.self) { r in recentRow(r) } }
                    header: { SectionLabel(text: "Recent", rule: false) }
                }
                ForEach(Agent.allCases, id: \.self) { a in
                    let ms = shown.filter { $0.agent == a && (older || !$0.older || !f.isEmpty) }
                    if !ms.isEmpty {
                        Section {
                            ForEach(ms) { m in ModelRow(m: m, current: current, ran: ran(m)) { take($0) } }
                        } header: { SectionLabel(text: a.title, symbol: a.symbol, rule: false) }
                    }
                }
                if f.isEmpty, choices.contains(where: \.older), !older {
                    Button("Older Models") { withAnimation(Motion.room) { older = true } }.font(Face.line).foregroundStyle(Ink.muted)
                }
            }
            .scrollContentBackground(.hidden)
            .sheetPage("Model") { dismiss() }
            .searchable(text: $find, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find a model")
        }
        .presentationDetents([.medium, .large])
    }

    /// A recent pick as the Mac's list has it: the model's name now, its agent and level beside.
    private func recentRow(_ r: String) -> some View {
        let (series, level) = splitLevel(r)
        let a = Agent.of(r)
        let name = project.models.first { $0.series == series }?.name ?? modelLabel(series)
        return Button { take(r) } label: {
            Row(symbol: a.symbol, title: name, detail: level.isEmpty ? a.title : a.title + " · " + levelLabel(level), picked: r == current) { if r == current { Mark(symbol: "checkmark", ink: Ink.fg) } }
        }
        .listRowBackground(Ink.input)
    }

    /// A chat on its agent's default says what that turned out to be, as its chip does.
    private func ran(_ m: Model) -> String {
        guard m.series.isEmpty, splitLevel(current).0.isEmpty, let c = project.chat(id), !c.model.isEmpty else { return "" }
        return modelLabel(c.model)
    }

    private func take(_ pick: String) {
        if project.chat(id)?.items.isEmpty == false { project.pick(id, pick) } else { model.picks[key] = pick }
        Kept.use(pick)
        dismiss()
    }
}

/// A model: its name and what it is for; a model with reasoning levels offers them as a menu.
struct ModelRow: View {
    var m: Model
    var current: String
    /// What the agent's default turned out to be, for a chat on it.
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

    private func row(_ picked: Bool, _ level: String) -> some View {
        Row(symbol: nil, title: m.name, detail: ran.isEmpty ? m.about : ran, picked: picked) {
            if !level.isEmpty { Text(level).font(Face.secondary).foregroundStyle(Ink.muted) }
            if !m.levels.isEmpty { Mark(symbol: "chevron.up.chevron.down") } else if picked { Mark(symbol: "checkmark", ink: Ink.fg) }
        }
    }
}

/// Where a new chat works: the folder itself, a new worktree made from its first message, or a
/// worktree already there.
struct PlacePicker: View {
    let project: Project
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var trees: [(path: String, branch: String)] = []
    @State private var branch = ""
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
        NavigationStack {
            List {
                if !isBot { Section {
                    pickRow("Local", detail: branch.isEmpty ? project.path : branch, symbol: "laptopcomputer", value: project.path)
                    if git { pickRow("New worktree", detail: "A branch of its own, named from the first message", symbol: "plus", value: "+") }
                } footer: { if !git && !loading { Text("Not a git repository: chats work in the folder itself.").font(Face.secondary) } } }
                if !trees.isEmpty && !isBot {
                    Section {
                        ForEach(trees, id: \.path) { t in pickRow((t.path as NSString).lastPathComponent, detail: t.branch, symbol: "arrow.triangle.branch", value: t.path) }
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
        .presentationDetents([.medium, .large])
    }

    /// Starts it in folder `address` instead, its draft going along.
    private func go(_ address: String) {
        dismiss()
        model.move(project, id, to: address)
    }

    private func pickRow(_ title: String, detail: String, symbol: String, value: String) -> some View {
        Button { model.places[key] = value; dismiss() } label: {
            Row(symbol: symbol, title: title, detail: detail, picked: current == value) { if current == value { Mark(symbol: "checkmark", ink: Ink.fg) } }
        }
        .listRowBackground(Ink.input)
    }

    private func scan() async {
        let out = (try? await project.machine.run(Script.scan, [project.path])) ?? ""
        var t: [(String, String)] = []
        for l in out.components(separatedBy: "\n") {
            let f = l.components(separatedBy: "\t")
            if f.first == "branch", f.count > 1 { branch = f[1] }
            if f.first == "tree", f.count > 2, f[1] != project.path, f[1].hasPrefix(project.path + worktrees) { t.append((f[1], f[2])) }
        }
        git = out.contains("branch\t") && !branch.isEmpty
        trees = t
        loading = false
    }
}

/// The Changes view: the place's files changed against HEAD, each opening into its diff.
struct ChangesView: View {
    let project: Project
    let cwd: String
    @Environment(\.dismiss) private var dismiss
    @State private var files: [FileDiff]?
    @State private var why: String?

    var body: some View {
        NavigationStack {
            Group {
                if let files, files.isEmpty {
                    VStack(spacing: 10) {
                        DitherBox(level: 0.25, ink: Ink.grain).frame(width: 48, height: 48).clipShape(Notched(step: 2))
                        Text("No changes").font(Face.line).foregroundStyle(Ink.muted)
                    }
                } else if let files {
                    List {
                        Section {
                            ForEach(files) { f in
                                NavigationLink { DiffView(file: f) } label: {
                                    HStack(spacing: 8) {
                                        Text(f.change.letter).font(Face.command).foregroundStyle(f.change == .deleted ? Ink.destructive : f.change == .modified ? Ink.muted : Ink.done).frame(width: 14)
                                            .accessibilityLabel(f.change.word)
                                        Text(f.name).font(Face.row).foregroundStyle(Ink.fg).lineLimit(1)
                                        Text(f.folder).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1).truncationMode(.head)
                                        Spacer()
                                        Text(f.binary ? "binary" : "+\(f.added) −\(f.removed)").font(Face.micro.monospacedDigit()).foregroundStyle(Ink.muted)
                                    }
                                }
                                .listRowBackground(Ink.input)
                            }
                        } header: { SectionLabel(text: diffCounts(files), rule: false) }
                    }
                    .scrollContentBackground(.hidden)
                } else if let why {
                    AlertCard(title: why).padding()
                } else {
                    HStack { Spinner(); Text("Reading the changes…").font(Face.secondary).foregroundStyle(Ink.muted) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .sheetPage("Changes") { dismiss() }
            .refreshable { await load() }
            .task { await load() }
        }
    }

    private func load() async {
        do { files = takeDiff(try await project.machine.run(Script.diff, [cwd])) } catch { why = trouble(String(describing: error), project.machine.name) }
    }
}

/// One file's diff: hunks, the lines added and removed on their tints, the line numbers in the
/// margin; long lines scroll sideways with the rest.
struct DiffView: View {
    var file: FileDiff
    var body: some View {
        ScrollView([.vertical, .horizontal]) {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(file.lines.enumerated()), id: \.offset) { _, l in
                    HStack(spacing: 0) {
                        Text(l.mark == .removed ? "\(l.old)" : l.mark == .hunk || l.mark == .note ? "" : "\(l.new)")
                            .font(Face.micro.monospacedDigit()).foregroundStyle(Ink.faint).frame(width: 40, alignment: .trailing).padding(.trailing, 8)
                        Text(l.mark == .added ? "+" : l.mark == .removed ? "−" : " ").font(Face.command).foregroundStyle(l.mark == .added ? Ink.done : Ink.destructive).frame(width: 14)
                        Text(l.text.isEmpty ? " " : l.text).font(Face.command).foregroundStyle(l.mark == .hunk || l.mark == .note ? Ink.muted : Ink.fg).fixedSize()
                            .padding(.trailing, 16)
                    }
                    .frame(minHeight: 20)
                    .background(l.mark == .added ? Ink.diffAdded : l.mark == .removed ? Ink.diffRemoved : l.mark == .hunk ? Ink.accent : Color.clear)
                }
            }
            .padding(.vertical, 8)
        }
        .background(Ink.body)
        .navigationTitle(file.name)
        .navigationBarTitleDisplayMode(.inline)
        .overlay { if file.binary { Text("A binary file").font(Face.line).foregroundStyle(Ink.muted) } }
    }
}

/// The meter opened: how full the context is, what fills it, the heaviest items, and Continue
/// in a new chat (for a bot, Start Fresh: the same bot with an empty context).
struct MeterSheet: View {
    let project: Project
    let id: String
    var fresh: (String) -> Void
    var carry: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                if let c = project.chat(id) {
                    VStack(alignment: .leading, spacing: 16) {
                        // Against its window when the agent says one, as the Mac's head row: else its size alone.
                        HStack(alignment: .firstTextBaseline) {
                            Text(c.meter.window > 0 ? share(c.meter.context, c.meter.window) : count(c.meter.context)).font(Face.sans(34, .medium).monospacedDigit()).foregroundStyle(c.meter.fill == 2 ? Ink.destructive : Ink.fg)
                            Text(c.meter.window > 0 ? "\(count(c.meter.context)) of \(count(c.meter.window)) tokens" : "tokens in context").font(Face.line.monospacedDigit()).foregroundStyle(Ink.muted)
                        }
                        if c.meter.window > 0 { Gauge(share: c.meter.share, ink: c.meter.fill == 2 ? Ink.destructive : Ink.fg, width: nil, height: 10) }
                        // The chat's whole reading: tokens with the cached share, cost where the agent gives one, the time it worked.
                        if !c.meter.totals.isEmpty { used(c.isBot ? "Its own turns" : "Used", c.meter.totals) }
                        if c.isBot, !project.spent(id).totals.isEmpty {
                            used("Agents", project.spent(id).totals)
                            used("Total", c.meter.plus(project.spent(id)).totals)
                        }
                        SectionLabel(text: "What fills it")
                        ForEach(c.contextShares) { s in shareRow(s, c) }
                        let heavy = c.heaviest(5)
                        if !heavy.isEmpty {
                            SectionLabel(text: "Heaviest")
                            ForEach(heavy) { s in shareRow(s, c) }
                        }
                        if c.isBot {
                            Button("Start Fresh") { fresh(c.freshHandoff(pathThere: c.cwd)) }
                                .buttonStyle(.final(.primary))
                                .disabled(c.busy)
                                .padding(.top, 8)
                            Text("Same bot, empty context: its next message starts a new session, with a draft pointing it at its earlier turns and notes on \(project.machine.name).")
                                .font(Face.secondary).foregroundStyle(Ink.muted)
                        } else {
                            Button("Continue in a New Chat") { carry(c.handoff(pathThere: c.cwd)) }
                                .buttonStyle(.final(.primary))
                                .padding(.top, 8)
                            Text("A new chat starts empty, with a draft pointing the model at this chat's transcript on \(project.machine.name).")
                                .font(Face.secondary).foregroundStyle(Ink.muted)
                        }
                        Text("The total is \(c.agent.title)'s; its parts are estimated.").font(Face.micro).foregroundStyle(Ink.muted)
                    }
                    .padding(Space.column)
                }
            }
            .sheetPage("Context") { dismiss() }
        }
        .presentationDetents([.medium, .large])
    }

    private func used(_ what: String, _ totals: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(what).font(Face.secondary).foregroundStyle(Ink.muted)
            Spacer()
            Text(totals).font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.fg).multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func shareRow(_ s: Share, _ c: Chat) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(s.label).font(Face.line).foregroundStyle(Ink.fg).lineLimit(2)
                if !s.note.isEmpty { Text(s.note).font(Face.micro).foregroundStyle(Ink.muted) }
            }
            Spacer()
            Gauge(share: c.meter.context > 0 ? Double(s.tokens) / Double(c.meter.context) : 0, width: 48, height: 6)
            Text("\(count(s.tokens)) · \(share(s.tokens, c.meter.context))").font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.muted).frame(minWidth: 72, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A reply as plain text to select part of: the selection's menu and the bar's button quote it
/// into the composer, as the Mac's ⇧⌘C quotes what is selected.
struct SelectSheet: View {
    var text: String
    var quote: (String) -> Void
    @State private var picked = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Selectable(text: text, picked: $picked, quote: quote)
                .padding(.horizontal, Space.column - 5)
                .sheetPage("Select Text") { dismiss() }
                .toolbar {
                    ToolbarItem(placement: .bottomBar) {
                        Button(picked.isEmpty ? "Quote All" : "Quote Selection", systemImage: "text.quote") { quote(picked.isEmpty ? text : picked) }
                            .labelStyle(.titleAndIcon)
                    }
                }
        }
        .presentationDetents([.large])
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
