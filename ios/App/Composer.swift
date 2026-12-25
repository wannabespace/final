import SwiftUI
import PhotosUI
import FinalKit

/// The composer: one glass surface floating over the transcript's foot (or centred in an empty
/// chat). The draft is kept per chat; images come from the library, the camera or a paste; @
/// names a file; while the agent works what is sent waits in the queue; the button is send, or
/// stop while the agent works and nothing is typed, morphing between the two.
struct Composer: View {
    let project: Project
    let id: String
    @Binding var sheet: ChatView.Sheet?
    var centered = false
    /// A / command the chat's screen does (a new chat or bot, Continue, Start Fresh, Rename).
    var command: (SlashRow) -> Void = { _ in }
    /// Its folder is gone: nothing is sent there, the draft stays for Continue.
    var gone = false
    @Environment(AppModel.self) private var model
    @State private var draft = Kept.Draft()
    @State private var loaded = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var camera = false
    @State private var files: [String]?
    @State private var making = false
    /// The person's own / commands, read from the machine as the list first opens, and what in
    /// that file was left out.
    @State private var yours: ([Yours], [String])?
    @State private var picking = false
    /// How far back Up has gone through what was sent (`recall` on the Mac), 0 for the draft.
    @State private var recall = 0
    /// What is uncommitted where the chat works (`changesNote`: "+128 −14"), from the folder's
    /// scan as the chat opens and after each turn; "" when clean.
    @State private var changes = ""
    /// The branch the chat works on, from the same scan, which the label sits beside.
    @State private var branch = ""
    @FocusState private var focused: Bool

    var key: String { project.address + "#" + id }
    var chat: Chat? { project.chat(id) }
    var busy: Bool { chat?.busy ?? false }
    var pick: String { chat.map { $0.pick.isEmpty ? $0.model : $0.pick }.flatMap { $0.isEmpty ? nil : $0 } ?? model.picks[key] ?? defaultPick }
    var defaultPick: String {
        let last = Kept.lastModel
        if !last.isEmpty, project.models.isEmpty || project.models.contains(where: { $0.series == splitLevel(last).0 }) { return last }
        return project.models.first?.series ?? ""
    }
    var canSend: Bool { !gone && (!draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !draft.images.isEmpty) }

    var body: some View {
        VStack(spacing: 0) {
            if let q = chat?.queue, !q.isEmpty { Queue(items: q, stopping: chat?.stopping ?? false) { project.interrupt(id) }.padding(.horizontal, 12).padding(.bottom, 6) }
            if !centered { lists } else {
                // A centred composer's lists open over what is above it, as the Mac's popovers
                // do, so the composer stays where it is over the keyboard.
                Color.clear.frame(height: 0).overlay(alignment: .bottom) { lists.frame(height: 240, alignment: .bottom) }.zIndex(1)
            }
            VStack(alignment: .leading, spacing: 6) {
                if !draft.images.isEmpty { thumbs }
                TextField(placeholder, text: $draft.text, axis: .vertical)
                    .font(Face.reply).foregroundStyle(Ink.fg)
                    .lineLimit(1...8)
                    .focused($focused)
                    .padding(.horizontal, 8).padding(.top, 8)
                    .accessibilityLabel("Message")
                    // A keyboard's Up and Down go through what was sent, as on the Mac.
                    .onKeyPress(.upArrow) { step(true) ? .handled : .ignored }
                    .onKeyPress(.downArrow) { step(false) ? .handled : .ignored }
                HStack(spacing: 2) {
                    Menu {
                        PhotosPicker(selection: $photos, maxSelectionCount: 6, matching: .images) { Label("Photo Library", systemImage: "photo.on.rectangle") }
                        if UIImagePickerController.isSourceTypeAvailable(.camera) { Button("Camera", systemImage: "camera") { camera = true } }
                        Button("Paste Image", systemImage: "doc.on.clipboard") { pasteImage() }.disabled(!UIPasteboard.general.hasImages)
                        Button("Mention a File", systemImage: "at") { draft.text += (draft.text.isEmpty || draft.text.hasSuffix(" ") ? "@" : " @"); focused = true }
                    } label: { Mark(symbol: "plus", scale: 2).frame(width: 36, height: 36).contentShape(Rectangle()) }
                    .accessibilityLabel("Attach")
                    Button { sheet = .models } label: { Chip(symbol: Agent.of(pick).symbol, label: project.label(pick)) }
                        .buttonStyle(ChipStyle())
                        .accessibilityLabel("Model, \(project.label(pick))")
                    if chat?.blank ?? true {
                        Button { sheet = .place } label: { Chip(symbol: placeSymbol, label: placeLabel) }
                            .buttonStyle(ChipStyle())
                            .accessibilityLabel("Place, \(placeLabel)")
                    }
                    // As the Mac's: the lines added and removed, a label that opens nothing, beside
                    // the branch they are on, so it reads as what is uncommitted there.
                    if !changes.isEmpty {
                        HStack(spacing: Scale.space2) {
                            if !branch.isEmpty {
                                Mark(symbol: "arrow.triangle.branch", ink: Ink.muted, side: 14)
                                Text(branch).font(Face.micro).foregroundStyle(Ink.muted).lineLimit(1)
                            }
                            ForEach(changes.hasPrefix("+") || changes.hasPrefix("−") ? changes.split(separator: " ").map(String.init) : [changes], id: \.self) { w in
                                Text(w).font(Face.micro.monospacedDigit()).foregroundStyle(w.hasPrefix("+") ? Ink.done : w.hasPrefix("−") ? Ink.destructive : Ink.muted)
                            }
                        }
                        .padding(.horizontal, Scale.space4).frame(height: 36)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(branch.isEmpty ? changesSaid(changes) : "\(branch), \(changesSaid(changes))")
                    }
                    Spacer(minLength: 4)
                    if let c = chat, c.meter.context > 0 {
                        Button { sheet = .meter } label: {
                            HStack(spacing: 6) {
                                if c.meter.window > 0 { Gauge(share: c.meter.share, ink: fullInk(c.meter), width: 24, height: 6) }
                                Roll(value: c.meter.context) { Text(c.meter.window > 0 ? "\(Int(c.meter.share * 100))%" : count(c.meter.context)).font(Face.micro.monospacedDigit()).foregroundStyle(fullInk(c.meter)) }
                            }
                        }
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityLabel(c.meter.window > 0 ? "Context \(Int(c.meter.share * 100)) percent full" : "Context \(count(c.meter.context)) tokens")
                    }
                    SendStop(stop: busy && !canSend, enabled: canSend || busy, stopping: chat?.stopping ?? false, waits: busy) { act() }
                }
                .padding(.horizontal, 4).padding(.bottom, 4)
            }
            .glassEffect(.regular, in: Notched(step: 2))
            .padding(.horizontal, 8)
            .padding(.bottom, centered ? 0 : 6)
        }        .onAppear {
            guard !loaded else { return }
            draft = Kept.draft(key)
            loaded = true
            if centered { focused = true }
        }
        .task(id: project.state) {
            guard project.state == .joined, let text = Debug.pendingSend else { return }
            Debug.pendingSend = nil
            draft.text = text
            act()
        }
        .onChange(of: draft) { _, d in Kept.setDraft(key, d) }
        #if DEBUG
        // As the Mac's inject lines: `draft <text>` (a backslash-n a new line), `slashtake <name>`
        // (a row of the / list, as a tap), `recall up|down` (a keyboard's Up and Down).
        .onChange(of: Debug.Inject.shared.count) {
            let l = Debug.Inject.shared.line
            if l.hasPrefix("draft ") { draft.text = String(l.dropFirst(6)).replacingOccurrences(of: "\\n", with: "\n") }
            if l.hasPrefix("slashtake "), let t = slash, let r = slashRows(for: t).first(where: { $0.name == String(l.dropFirst(10)) }) { takeSlash(r, t) }
            if l.hasPrefix("recall ") { _ = step(l.hasSuffix("up")) }
        }
        #endif
        .task(id: "\(project.state)\(busy)") {
            // As the Mac's changes label: read as the chat opens and as each turn ends.
            guard project.state == .joined, !busy, chat != nil, place != "+" else { return }
            (branch, changes) = ((try? await project.machine.run(Script.scan, [place])).map(scanChanges)) ?? ("", "")
        }
        .onChange(of: photos) { _, items in Task { await load(items) } }
        .onChange(of: mention != nil) { _, on in if on && files == nil { Task { await loadFiles() } } }
        .sheet(isPresented: $camera) { CameraPicker { save($0) }.ignoresSafeArea() }
        .photosPicker(isPresented: $picking, selection: $photos, maxSelectionCount: 6, matching: .images)
        .onChange(of: slash != nil) { _, on in
            guard on, yours == nil else { return }
            Task { yours = readYours((try? await project.machine.run(Script.commands)) ?? "") }
        }
    }

    // MARK: The / list

    /// The @ list or the / list, over the composer.
    @ViewBuilder private var lists: some View {
        if let m = mention, let f = files {
            Mentions(files: f, typed: m) { take($0) }.padding(.horizontal, 12).padding(.bottom, 6).appear()
        } else if let t = slash, !slashRows(for: t).isEmpty {
            SlashList(rows: slashRows(for: t), note: t.name.isEmpty ? yoursNote : "") { takeSlash($0, t) }.padding(.horizontal, 12).padding(.bottom, 6).appear()
        }
    }

    private var slash: SlashAt? { slashAt(draft.text) }

    private func slashRows(for t: SlashAt) -> [SlashRow] {
        FinalKit.slashRows(t, on: slashOn(chat), yours: yours?.0 ?? []) { modelByWords($0, models: project.choices(for: chat), only: nil) }
    }

    /// The quiet line under the whole list: where the person's own go, or what was left out.
    private var yoursNote: String {
        guard let (mine, notes) = yours else { return "" }
        if !notes.isEmpty { return notes.joined(separator: "\n") }
        return mine.isEmpty ? "Add your own to ~/.final/commands on \(project.machine.name): a name, then its text." : ""
    }

    /// Takes a row as the Mac's `take_slash` does: the command leaves the draft and the rest
    /// stays; the person's own puts its text where it was typed; words after /model pick that
    /// model and after /rename give the title; the rest is done as its button does.
    private func takeSlash(_ r: SlashRow, _ t: SlashAt) {
        let rest = withoutSlash(draft.text, t)
        if !r.text.isEmpty { draft.text = rest + r.text; return }
        draft.text = rest
        let arg = t.arg.trimmingCharacters(in: .whitespaces)
        switch r.name {
        case "model" where !r.pick.isEmpty: choose(r.pick)
        case "model": sheet = .models
        case "rename" where !arg.isEmpty: project.rename(id, arg)
        case "stop": project.interrupt(id)
        case "context": sheet = .meter
        case "worktree": sheet = .place
        case "attach": picking = true
        default: command(r)
        }
    }

    /// Picks a model as the model list does.
    private func choose(_ p: String) {
        if chat?.items.isEmpty == false { project.pick(id, p) } else { model.picks[key] = p }
        Kept.use(p)
    }

    /// Up: the message sent before the one shown (from an empty draft, the last); Down: the one
    /// after, back to an empty draft. Only while the draft is empty or is what was recalled.
    private func step(_ up: Bool) -> Bool {
        guard let c = chat, draft.text.isEmpty || (recall > 0 && draft.text == c.sentBack(recall)) else { return false }
        let to = up ? recall + 1 : recall - 1
        if to < 0 { return false }
        if to == 0 { recall = 0; draft.text = ""; return true }
        guard let text = c.sentBack(to) else { return false }
        recall = to
        draft.text = text
        return true
    }

    /// The meter's reading near the window's end in full ink, at its very end in destructive.
    private func fullInk(_ m: Meter) -> Color { m.fill == 2 ? Ink.destructive : m.fill == 1 ? Ink.fg : Ink.muted }

    private var placeholder: String {
        let who = Agent.of(pick).who
        if making { return "Making a worktree…" }
        if busy { return "\(who) reads this at its next step" }
        if let c = chat, c.isBot, c.blank { return "Give \(c.bot.isEmpty ? "it" : c.bot) a task" }
        return chat?.items.isEmpty ?? true ? "Ask \(who) anything · @ adds a file" : "Reply to \(who)"
    }

    private var place: String { chat?.cwd ?? model.places[key] ?? project.path }
    private var placeLabel: String {
        if let c = chat, c.isBot { return c.foldersLabel }
        if place == "+" { return "New worktree" }
        if place == project.path { return "Local" }
        return (place as NSString).lastPathComponent
    }
    private var placeSymbol: String { chat?.isBot ?? false ? "folder" : place == project.path ? "laptopcomputer" : "arrow.triangle.branch" }

    private var thumbs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(draft.images, id: \.self) { path in
                    ZStack(alignment: .topTrailing) {
                        Picture(ref: PictureRef(path: path), all: draft.images.map { PictureRef(path: $0) }, fill: true).frame(width: 56, height: 56).clipShape(Notched())
                        Button { draft.images.removeAll { $0 == path } } label: { Mark(symbol: "xmark", ink: Ink.fg).frame(width: 20, height: 20).background(Ink.input).clipShape(Notched()) }
                            .buttonStyle(.plain).accessibilityLabel("Remove image")
                    }
                }
            }
            .padding(.horizontal, 8).padding(.top, 8)
        }
    }

    // MARK: Acts

    private func act() {
        if busy && !canSend { project.interrupt(id); return }
        guard canSend else { return }
        let text = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let images = draft.images
        let p = pick
        if !p.isEmpty { Kept.use(p) }
        model.askToNotify()
        draft = Kept.Draft()
        Kept.setDraft(key, draft)
        photos = []
        if chat == nil && place == "+" {
            making = true
            Task {
                // Named as the Mac names one it was not told the name of: a drawn readable name.
                let name = readableName(UInt64.random(in: 0...UInt64.max))
                let made = try? await project.machine.run(Script.tree, [project.path, project.path + worktrees + name, name, ""])
                let line = made?.components(separatedBy: "\n").first { $0.hasPrefix("final-made\t") }
                making = false
                guard let line else { return }
                withAnimation(Motion.room) { project.send(id, cwd: String(line.dropFirst(11)), text: text, images: images, pick: p) }
            }
        } else {
            withAnimation(Motion.room) { project.send(id, cwd: place, text: text, images: images, pick: chat?.blank ?? true ? p : "") }
        }
    }

    /// The word being typed after an @, if any.
    private var mention: String? {
        guard let at = draft.text.lastIndex(of: "@") else { return nil }
        if at > draft.text.startIndex, !draft.text[draft.text.index(before: at)].isWhitespace { return nil }
        let word = draft.text[draft.text.index(after: at)...]
        return word.contains(where: \.isWhitespace) ? nil : String(word)
    }

    private func take(_ file: String) {
        guard let at = draft.text.lastIndex(of: "@") else { return }
        draft.text = String(draft.text[..<at]) + "@" + file + " "
    }

    private func loadFiles() async {
        let out = (try? await project.machine.run(Script.files, [place == "+" ? project.path : place])) ?? ""
        files = out.components(separatedBy: "\n").map { $0.hasPrefix("./") ? String($0.dropFirst(2)) : $0 }.filter { !$0.isEmpty }
    }

    private func load(_ items: [PhotosPickerItem]) async {
        for it in items { if let data = try? await it.loadTransferable(type: Data.self) { save(data) } }
        photos = []
    }

    private func pasteImage() {
        if let i = UIPasteboard.general.image, let d = i.pngData() { save(d) }
    }

    /// Keeps an image's bytes for the next send: as JPEG unless it is small.
    private func save(_ data: Data) {
        var bytes = data
        if data.count > 1_500_000, let i = UIImage(data: data), let j = i.jpegData(compressionQuality: 0.8) { bytes = j }
        let png = bytes.starts(with: [0x89, 0x50])
        let url = Kept.images.appendingPathComponent(UUID().uuidString + (png ? ".png" : ".jpg"))
        guard (try? bytes.write(to: url)) != nil else { return }
        draft.images.append(url.path)
    }
}

/// Send, or stop while the agent works: the arrow and the square morph through the dither.
struct SendStop: View {
    var stop: Bool
    var enabled: Bool
    var stopping: Bool
    /// The agent works: what is sent waits for its next step.
    var waits = false
    var act: () -> Void
    var body: some View {
        Button(action: act) {
            Stepped(value: stop, steps: Motion.morphSteps) { step, _ in
                Group {
                    if let step { Morph(from: stop ? Glyph.up : Glyph.stop, to: stop ? Glyph.stop : Glyph.up, p: morphAt(step), ink: Ink.buttonFg) }
                    else { BitmapView(bits: stop ? Glyph.stop : Glyph.up, ink: Ink.buttonFg, scale: 2, level: stopping ? 0.5 : 1) }
                }
                .frame(width: 36, height: 36)
                .background(Notched().fill(enabled ? Ink.button : Ink.faint))
            }
        }
        .buttonStyle(PressDown())
        .disabled(!enabled)
        .accessibilityLabel(stop ? "Stop" : waits ? "Send at the next step" : "Send")
        .sensoryFeedback(.impact(weight: .light), trigger: stop)
    }
}

struct PressDown: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.offset(y: configuration.isPressed ? 1 : 0) }
}

/// Messages sent while the agent works, until it takes them in at its next step, as the Mac's
/// queue card: "Next", then "Then", and Interrupt, which stops the turn so it reads them at once.
struct Queue: View {
    var items: [Item]
    var stopping: Bool
    var interrupt: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { k, it in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(k == 0 ? "Next" : "Then").font(Face.micro.weight(.medium)).foregroundStyle(Ink.muted).frame(minWidth: 32, alignment: .leading)
                    Text(it.text.isEmpty ? "Image" : it.text).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(2)
                    Spacer(minLength: 4)
                    if k == 0 {
                        Button(stopping ? "Interrupting…" : "Interrupt", action: interrupt)
                            .buttonStyle(.final(.outline, small: true)).disabled(stopping)
                            .accessibilityHint("Stops the turn so the agent reads these now")
                    }
                }
                .padding(.horizontal, 10).frame(minHeight: 36)
                .land()
            }
        }
        .padding(.vertical, 4)
        .background(Notched().fill(Ink.input))
        .overlay(Notched().strokeBorder(Ink.hairline, lineWidth: CELL))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Queued messages")
    }
}

/// The / list over the composer: a row a command, its glyph, its name and what it does; under
/// section labels while only the slash is typed, then a quiet line on the person's own.
struct SlashList: View {
    var rows: [SlashRow]
    var note: String
    var take: (SlashRow) -> Void
    var body: some View {
        // As tall as its rows, scrolling past what fits over the keyboard.
        ViewThatFits(in: .vertical) {
            list
            ScrollView { list }.frame(height: 300)
        }
        .frame(maxHeight: 300)
        .glassEffect(.regular, in: Notched(step: 2))
    }

    private var list: some View {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { k, r in
                    if !r.section.isEmpty, k == 0 || rows[k - 1].section != r.section {
                        SectionLabel(text: r.section, rule: false).padding(.horizontal, 12).padding(.top, k == 0 ? 8 : 4)
                    }
                    Button { take(r) } label: { Row(symbol: r.symbol, title: "/" + r.name, detail: r.words) }
                        .buttonStyle(RowStyle())
                        .accessibilityLabel("/\(r.name), \(r.words)")
                }
                if !note.isEmpty {
                    Text(note).font(Face.micro).foregroundStyle(Ink.muted).padding(.horizontal, 12).padding(.vertical, 8)
                }
            }
    }
}

/// The files that match what is typed after @.
struct Mentions: View {
    var files: [String]
    var typed: String
    var take: (String) -> Void
    var body: some View {
        let t = typed.lowercased()
        let hits = Array((t.isEmpty ? files : files.filter { $0.lowercased().contains(t) }).sorted { a, b in
            let an = (a as NSString).lastPathComponent.lowercased().hasPrefix(t), bn = (b as NSString).lastPathComponent.lowercased().hasPrefix(t)
            return an != bn ? an : a.count < b.count
        }.prefix(6))
        VStack(spacing: 0) {
            ForEach(hits, id: \.self) { f in
                Button { take(f) } label: { Row(symbol: "doc", title: (f as NSString).lastPathComponent, detail: (f as NSString).deletingLastPathComponent) }
                    .buttonStyle(RowStyle())
            }
            if hits.isEmpty { Text("No file matches").font(Face.secondary).foregroundStyle(Ink.muted).frame(minHeight: 40) }
        }
        .glassEffect(.regular, in: Notched(step: 2))
    }
}

/// The camera, as UIKit offers it.
struct CameraPicker: UIViewControllerRepresentable {
    var took: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ c: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ p: CameraPicker) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let i = info[.originalImage] as? UIImage, let d = i.jpegData(compressionQuality: 0.8) { parent.took(d) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
