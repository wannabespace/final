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
    /// A / command the chat's screen does (a new chat or bot, Continue, Rename).
    var command: (SlashRow) -> Void = { _ in }
    /// Its folder is gone: nothing is sent there, the draft stays for Continue.
    var gone = false
    /// Bumped when a question's card asks for the person's own words: the field takes the keyboard.
    var typing = 0
    /// Bumped when the screen has put text in the draft.
    var handed = 0
    @Environment(AppModel.self) private var model
    @State private var draft = Kept.Draft()
    @State private var loaded = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var camera = false
    @State private var files: [String]?
    /// The person's own / commands, read from the machine as the list first opens, and what in
    /// that file was left out.
    @State private var yours: ([Yours], [String])?
    @State private var picking = false
    /// How far back Up has gone through what was sent (`recall` on the Mac), 0 for the draft.
    @State private var recall = 0
    @FocusState private var focused: Bool

    var key: String { project.address + "#" + id }
    var chat: Chat? { project.chat(id) }
    var busy: Bool { chat?.busy ?? false }
    var pick: String { chat.map { $0.chosen }.flatMap { $0.isEmpty ? nil : $0 } ?? model.picks[key] ?? defaultPick }
    /// What this machine can run, the model last used here first (`App.default_pick`).
    var defaultPick: String { project.defaultModel }
    /// Its worktree is being made: the draft stays till there is one to go to.
    var making: Bool { project.making.contains(id) }
    var canSend: Bool { !gone && !making && (!draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !draft.images.isEmpty) }

    /// Nothing is written, and the person stopped it: its button goes on with it.
    var resumes: Bool { !canSend && !busy && project.canResume(id) }

    var body: some View {
        VStack(spacing: 0) {
            if let c = chat, !c.queue.isEmpty { Queue(project: project, chat: c).padding(.horizontal, 12).padding(.bottom, 6).transition(.opacity) }
            if !centered { lists } else {
                // A centred composer's lists open over what is above it, as the Mac's popovers
                // do, so the composer stays where it is over the keyboard.
                Color.clear.frame(height: 0).overlay(alignment: .bottom) { lists.frame(height: 240, alignment: .bottom) }.zIndex(1)
            }
            if making {
                HStack(spacing: 8) { Spinner(); Text("Making a worktree…").font(Face.secondary).foregroundStyle(Ink.muted) }
                    .accessibilityElement(children: .combine).padding(.bottom, 6)
            }
            if let unmade = project.unmade[id] { AlertCard(title: "Could not make a worktree for this chat.", raw: unmade) {}.padding(.horizontal, 12).padding(.bottom, 6) }
            VStack(alignment: .leading, spacing: 8) {
                if !draft.images.isEmpty { thumbs }
                TextField(placeholder, text: $draft.text, axis: .vertical)
                    .font(Face.reply).foregroundStyle(Ink.fg)
                    .lineLimit(1...8)
                    .focused($focused)
                    .disabled(making)
                    .padding(.horizontal, 10).padding(.top, 6)
                    .accessibilityLabel("Message")
                    // A keyboard's Up and Down go through what was sent, as on the Mac.
                    .onKeyPress(.upArrow) { step(true) ? .handled : .ignored }
                    .onKeyPress(.downArrow) { step(false) ? .handled : .ignored }
                    .onKeyPress(keys: [.return], phases: .down) { enter($0) }
                    // The field ends its editing on a keyboard's Return whatever was made of it.
                    .onSubmit { if sheet == nil { focused = true } }
                HStack(spacing: 2) {
                    Menu {
                        PhotosPicker(selection: $photos, maxSelectionCount: 6, matching: .images) { Label("Photo Library", systemImage: "photo.on.rectangle") }
                        if UIImagePickerController.isSourceTypeAvailable(.camera) { Button("Camera", systemImage: "camera") { camera = true } }
                        Button("Paste Image", systemImage: "doc.on.clipboard") { pasteImage() }.disabled(!UIPasteboard.general.hasImages)
                        Button("Mention a File", systemImage: "at") { draft.text += (draft.text.isEmpty || draft.text.hasSuffix(" ") ? "@" : " @"); focused = true }
                    } label: { Image(systemName: "plus").font(.system(size: 17, weight: .medium)).foregroundStyle(Ink.muted).frame(width: Space.row, height: Space.row).contentShape(Rectangle()) }
                    // A menu answers only inside its frame, so it is a finger's, laid out as its neighbours.
                    .padding((Tall.small - Space.row) / 2)
                    .accessibilityLabel("Attach")
                    Button { sheet = .models } label: { Chip(symbol: Agent.of(pick).symbol, label: project.label(pick)) }
                        .buttonStyle(ChipStyle())
                        .accessibilityLabel("Model, \(project.label(pick))")
                    if chat?.blank ?? true {
                        Button { sheet = .place } label: { Chip(symbol: placeSymbol, label: placeLabel) }
                            .buttonStyle(ChipStyle())
                            .accessibilityLabel("Place, \(placeLabel)")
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
                        .accessibilityLabel(c.meter.said(busy: c.busy))
                        .padding(.trailing, 4)
                    }
                    SendStop(stop: busy && !canSend, enabled: canSend || busy || resumes, resume: resumes, stopping: chat?.stopping ?? false, waits: busy) { act() }
                }
            }
            .padding(Space.inset)
            .glassEffect(.regular, in: floating)
            .padding(.horizontal, 8)
            .padding(.bottom, centered ? 0 : 6)
        }
        .onAppear {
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
        .onChange(of: making) { _, on in if !on { draft = Kept.draft(key) } }
        .onChange(of: typing) { focused = true }
        .onChange(of: handed) { draft = Kept.draft(key) }
        #if DEBUG
        // As the Mac's inject lines: `draft <text>` (a backslash-n a new line), `slashtake <name>`
        // (a row of the / list, as a tap), `recall up|down` (a keyboard's Up and Down), `send` (the send button).
        .onChange(of: Debug.Inject.shared.count) {
            let l = Debug.Inject.shared.line
            if l.hasPrefix("draft ") { draft.text = String(l.dropFirst(6)).replacingOccurrences(of: "\\n", with: "\n") }
            if l.hasPrefix("slashtake "), let t = slash, let r = slashRows(for: t).first(where: { $0.name == String(l.dropFirst(10)) }) { takeSlash(r, t) }
            if l.hasPrefix("recall ") { _ = step(l.hasSuffix("up")) }
            if l == "send", canSend { act() }
        }
        #endif
        .onChange(of: photos) { _, items in Task { await load(items) } }
        .onChange(of: mention != nil) { _, on in if on && files == nil { Task { await loadFiles() } } }
        .fullScreenCover(isPresented: $camera) { CameraPicker { attach([$0]) }.ignoresSafeArea() }
        .photosPicker(isPresented: $picking, selection: $photos, maxSelectionCount: 6, matching: .images)
        .onChange(of: slash != nil) { _, on in
            guard on, yours == nil else { return }
            Task { yours = readYours((try? await project.machine.run(Script.commands)) ?? "") }
        }
    }

    /// A keyboard's Return, as on the Mac: takes the first row of an open list, else sends; with Shift or
    /// Option it is a new line, and while a word is being composed (Japanese, Chinese) it is the keyboard's own.
    private func enter(_ press: KeyPress) -> KeyPress.Result {
        let field = typedIn()
        if field?.markedTextRange != nil { return .ignored }
        // Left to the field, Return with Shift ends its editing and types nothing.
        if !press.modifiers.isDisjoint(with: [.shift, .option]) { field?.insertText("\n"); return .handled }
        if let m = mention, let f = files, let first = Mentions.hits(f, m).first { take(first) }
        else if let t = slash, let r = slashRows(for: t).first { takeSlash(r, t) }
        else if canSend { act() }
        return .handled
    }

    // MARK: The / list

    /// The @ list or the / list, over the composer.
    @ViewBuilder private var lists: some View {
        if let m = mention, let f = files {
            Mentions(files: f, typed: m) { take($0) }.padding(.horizontal, 8).padding(.bottom, 6).appear()
        } else if let t = slash, !slashRows(for: t).isEmpty {
            SlashList(rows: slashRows(for: t), note: t.name.isEmpty ? yoursNote : "") { takeSlash($0, t) }.padding(.horizontal, 8).padding(.bottom, 6).appear()
        }
    }

    private var slash: SlashAt? { slashAt(draft.text) }

    private func slashRows(for t: SlashAt) -> [SlashRow] {
        FinalKit.slashRows(t, on: slashOn(chat, resumes: project.canResume(id)), yours: yours?.0 ?? []) { modelByWords($0, models: project.choices(for: chat), only: nil) }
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
        case "model" where !r.pick.isEmpty: model.choose(r.pick, for: id, in: project)
        case "model": sheet = .models
        case "rename" where !arg.isEmpty: project.rename(id, arg)
        case "stop": project.interrupt(id)
        case "continue": project.resume(id)
        case "context": sheet = .meter
        case "worktree": sheet = .place
        case "attach": picking = true
        default: command(r)
        }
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
        if busy { return "\(who) reads this at its next step" }
        if let c = chat, c.isBot, c.blank { return "Give \(c.bot.isEmpty ? "it" : c.bot) a task" }
        return chat?.items.isEmpty ?? true ? "Ask \(who) anything · @ adds a file" : "Reply to \(who)"
    }

    private var place: String { chat?.cwd ?? model.places[key] ?? project.path }
    private var placeLabel: String {
        if let c = chat, c.isBot { return c.foldersLabel }
        if place == "+" { return "New worktree" }
        if place == project.path { return "Local" }
        var c = Chat(id: "", cwd: place)
        c.repo = project.path
        return c.branch
    }
    private var placeSymbol: String { chat?.isBot ?? false ? "folder" : place == project.path ? "laptopcomputer" : "arrow.triangle.branch" }

    private var thumbs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(draft.images.enumerated()), id: \.element) { k, path in
                    ZStack(alignment: .topTrailing) {
                        Picture(ref: PictureRef(path: path, alt: "Image \(k + 1)"), all: draft.images.map { PictureRef(path: $0) }, fill: true).frame(width: 56, height: 56).clipShape(Notched()).numbered(k + 1)
                        Button { draft.detach(k) } label: { Mark(symbol: "xmark", ink: Ink.fg).frame(width: Tall.mini, height: Tall.mini).background(Ink.input).clipShape(Notched()).contentShape(Finger()) }
                            .buttonStyle(.plain).accessibilityLabel("Remove image \(k + 1)")
                    }
                }
            }
            .padding(.horizontal, 4).padding(.top, 4)
        }
    }

    // MARK: Acts

    private func act() {
        if busy && !canSend { project.interrupt(id); return }
        if resumes { project.resume(id); return }
        guard canSend else { return }
        let text = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let images = draft.images
        let p = pick
        if !p.isEmpty { Kept.use(p) }
        model.askToNotify()
        project.unmade[id] = nil
        if chat == nil && place == "+" {
            Task {
                // Named as the Mac names one it was not told the name of: a drawn readable name.
                guard let at = await project.newTree(readableName(UInt64.random(in: 0...UInt64.max)), for: id) else { return }
                clear()
                moving { project.send(id, cwd: at, text: text, images: images, pick: p) }
            }
        } else {
            clear()
            moving { project.send(id, cwd: place, text: text, images: images, pick: chat?.blank ?? true ? p : "") }
        }
    }

    private func clear() {
        draft = Kept.Draft()
        Kept.setDraft(key, draft)
        photos = []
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
        var all: [Data] = []
        for it in items { if let data = try? await it.loadTransferable(type: Data.self) { all.append(data) } }
        attach(all)
        photos = []
    }

    private func pasteImage() {
        if let i = UIPasteboard.general.image, let d = i.pngData() { attach([d]) }
    }

    /// Puts pictures in the draft, their tags at the caret, or at the end while the field has no keyboard.
    private func attach(_ pictures: [Data]) {
        let paths = pictures.compactMap(save)
        if paths.isEmpty { return }
        if focused, let f = typedIn(), let at = f.selectedTextRange,
           let before = f.textRange(from: f.beginningOfDocument, to: at.start), let after = f.textRange(from: at.end, to: f.endOfDocument) {
            f.insertText(draft.attach(paths, before: f.text(in: before) ?? "", after: f.text(in: after) ?? ""))
        } else {
            let tags = draft.attach(paths, before: draft.text, after: "")
            draft.text += tags
        }
    }

    /// Keeps an image's bytes for the next send: as JPEG unless it is small.
    private func save(_ data: Data) -> String? {
        var bytes = data
        if data.count > 1_500_000, let i = UIImage(data: data), let j = i.jpegData(compressionQuality: 0.8) { bytes = j }
        let png = bytes.starts(with: [0x89, 0x50])
        let url = Kept.images.appendingPathComponent(UUID().uuidString + (png ? ".png" : ".jpg"))
        guard (try? bytes.write(to: url)) != nil else { return nil }
        return url.path
    }
}

/// Send, or stop while the agent works: the arrow and the square morph through the dither. A circle on
/// the glass; with nothing to send only its arrow, faint, so an empty field has no heaviest thing in it.
struct SendStop: View {
    var stop: Bool
    var enabled: Bool
    /// The person stopped it, and nothing is written: it goes on.
    var resume = false
    var stopping: Bool
    /// The agent works: what is sent waits for its next step.
    var waits = false
    var act: () -> Void
    private var ink: Color { enabled ? Ink.buttonFg : Ink.faint }
    var body: some View {
        Button(action: act) {
            Group {
                if resume { Image(systemName: "play.fill").font(.system(size: 14)).foregroundStyle(Ink.buttonFg) }
                else { Stepped(value: stop, steps: Motion.morphSteps) { step, _ in
                    if let step { Morph(from: stop ? Glyph.up : Glyph.stop, to: stop ? Glyph.stop : Glyph.up, p: morphAt(step), ink: ink) }
                    else { BitmapView(bits: stop ? Glyph.stop : Glyph.up, ink: ink, scale: 2, level: stopping ? 0.5 : 1) }
                } }
            }
            .frame(width: Tall.small, height: Tall.small)
            .background(Circle().fill(enabled ? Ink.button : Color.clear))
            .contentShape(Finger())
        }
        .buttonStyle(PressDown())
        .keyboardShortcut(stop ? KeyboardShortcut(".") : nil)
        .disabled(!enabled)
        .accessibilityLabel(stop ? "Stop" : resume ? "Continue" : waits ? "Send at the next step" : "Send")
        .sensoryFeedback(.impact(weight: .light), trigger: stop)
    }
}

/// The chat's queue, as the Mac's card: the messages sent while the agent works, which go in between two of its
/// steps. Each has Interrupt, which has it read now (Send, with no turn to stop), and in its menu Edit and
/// Remove, until its CLI was given it.
struct Queue: View {
    var project: Project
    var chat: Chat
    var body: some View {
        // As tall as its rows, scrolling past what leaves the transcript its room.
        ViewThatFits(in: .vertical) {
            rows
            ScrollView { rows }.frame(height: 190)
        }
        .frame(maxHeight: 190)
        .fixedSize(horizontal: false, vertical: true)
        .background(Notched().fill(Ink.input))
        .overlay(Notched().strokeBorder(Ink.hairline, lineWidth: CELL))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Queued messages")
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(chat.queue.enumerated()), id: \.element.place) { k, it in
                Beside {
                    Text(chat.standsAs(k)).font(Face.micro.weight(.medium)).foregroundStyle(Ink.muted).frame(minWidth: 32, alignment: .leading)
                    Text(it.text.isEmpty ? "Image" : asRead(queuedWords(it.text))).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(2)
                } acts: {
                    act(k, it)
                    if project.canUnqueue(chat.id, k) {
                        Menu { edits(k) } label: { Image(systemName: "ellipsis").frame(width: Space.row, height: Space.row).contentShape(Rectangle()) }
                            .padding((Tall.small - Space.row) / 2)
                            .foregroundStyle(Ink.muted).accessibilityLabel("More for this message")
                    }
                }
                .padding(.horizontal, 10).frame(minHeight: Space.row)
                .contextMenu { if project.canUnqueue(chat.id, k) { edits(k) } }
                .transition(.opacity)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private func act(_ k: Int, _ it: Item) -> some View {
        let asked = chat.stopping && it.now
        if project.canUnqueue(chat.id, k) {
            Button(asked ? "Interrupting…" : chat.busy ? "Interrupt" : "Send") { project.interrupt(chat.id, k) }
                .buttonStyle(.final(.outline, small: true)).disabled(asked)
                .accessibilityHint(chat.busy ? "Stops the step so this is read now" : "Sends this now")
        }
    }

    @ViewBuilder private func edits(_ k: Int) -> some View {
        Button("Edit", systemImage: "pencil") { project.unqueue(chat.id, k, edit: true) }
        Button("Remove", systemImage: "xmark", role: .destructive) { project.unqueue(chat.id, k, edit: false) }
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
        .clipShape(floating)
        .glassEffect(.regular, in: floating)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { k, r in
                if !r.section.isEmpty, k == 0 || rows[k - 1].section != r.section {
                    SectionLabel(text: r.section, rule: false).padding(.horizontal, 18).padding(.top, k == 0 ? 8 : 4)
                }
                Button { take(r) } label: { Row(symbol: r.symbol, title: "/" + r.name, detail: r.words).padding(.horizontal, 4) }
                    .buttonStyle(RowStyle())
                    .accessibilityLabel("/\(r.name), \(r.words)")
            }
            if !note.isEmpty {
                Text(note).font(Face.micro).foregroundStyle(Ink.muted).padding(.horizontal, 18).padding(.vertical, 8)
            }
        }
    }
}

/// The files that match what is typed after @.
struct Mentions: View {
    var files: [String]
    var typed: String
    var take: (String) -> Void
    static func hits(_ files: [String], _ typed: String) -> [String] {
        let t = typed.lowercased()
        return Array((t.isEmpty ? files : files.filter { $0.lowercased().contains(t) }).sorted { a, b in
            let an = (a as NSString).lastPathComponent.lowercased().hasPrefix(t), bn = (b as NSString).lastPathComponent.lowercased().hasPrefix(t)
            return an != bn ? an : a.count < b.count
        }.prefix(6))
    }

    var body: some View {
        let hits = Self.hits(files, typed)
        VStack(spacing: 0) {
            ForEach(hits, id: \.self) { f in
                Button { take(f) } label: { Row(symbol: "doc", title: (f as NSString).lastPathComponent, detail: (f as NSString).deletingLastPathComponent).padding(.horizontal, 4) }
                    .buttonStyle(RowStyle())
            }
            if hits.isEmpty { Text("No file matches").font(Face.secondary).foregroundStyle(Ink.muted).frame(minHeight: Space.row) }
        }
        .padding(.vertical, 4)
        .clipShape(floating)
        .glassEffect(.regular, in: floating)
    }
}

/// The field that has the keyboard: its marked text is what an input method has not settled yet.
@MainActor private func typedIn() -> UITextInput? {
    func field(_ v: UIView) -> UIView? { v.isFirstResponder ? v : v.subviews.lazy.compactMap(field).first }
    let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    return window.flatMap(field) as? UITextInput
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
