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
    @Environment(AppModel.self) private var model
    @State private var draft = Kept.Draft()
    @State private var loaded = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var camera = false
    @State private var files: [String]?
    @State private var making = false
    @State private var ears = Listener()
    /// The draft as it was when listening began: what is heard goes after it.
    @State private var before = ""
    /// How many files are uncommitted where the chat works, from the Changes diff after each turn.
    @State private var changed = 0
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
    var canSend: Bool { !draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !draft.images.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            if let q = chat?.queue, !q.isEmpty { Queue(items: q).padding(.horizontal, 12).padding(.bottom, 6) }
            if let m = mention, let f = files {
                Mentions(files: f, typed: m) { take($0) }.padding(.horizontal, 12).padding(.bottom, 6).appear()
            }
            VStack(alignment: .leading, spacing: 6) {
                if !draft.images.isEmpty { thumbs }
                if ears.live {
                    HStack(spacing: 10) {
                        Waveform(bars: ears.bars)
                        Text("Listening · \(Agent.of(pick).ears)").font(Face.micro).foregroundStyle(Ink.muted)
                    }
                    .padding(.horizontal, 8).padding(.top, 10)
                    .appear()
                }
                if case let .denied(why) = ears.state { AlertCard(kind: .info, title: why).padding(.horizontal, 4).padding(.top, 4) }
                if case let .failed(why) = ears.state { AlertCard(title: why).padding(.horizontal, 4).padding(.top, 4) }
                TextField(placeholder, text: $draft.text, axis: .vertical)
                    .font(Face.reply).foregroundStyle(Ink.fg)
                    .lineLimit(1...8)
                    .focused($focused)
                    .padding(.horizontal, 8).padding(.top, 8)
                    .accessibilityLabel("Message")
                HStack(spacing: 2) {
                    Menu {
                        PhotosPicker(selection: $photos, maxSelectionCount: 6, matching: .images) { Label("Photo Library", systemImage: "photo.on.rectangle") }
                        if UIImagePickerController.isSourceTypeAvailable(.camera) { Button("Camera", systemImage: "camera") { camera = true } }
                        Button("Paste Image", systemImage: "doc.on.clipboard") { pasteImage() }.disabled(!UIPasteboard.general.hasImages)
                        Button("Mention a File", systemImage: "at") { draft.text += (draft.text.isEmpty || draft.text.hasSuffix(" ") ? "@" : " @"); focused = true }
                    } label: { Mark(symbol: "plus", scale: 2).frame(width: 36, height: 36).contentShape(Rectangle()) }
                    .accessibilityLabel("Attach")
                    Button { sheet = .models } label: { Chip(symbol: Agent.of(pick).symbol, label: pick.isEmpty ? "Model" : project.label(pick)) }
                        .buttonStyle(ChipStyle())
                        .accessibilityLabel("Model, \(pick.isEmpty ? "none" : project.label(pick))")
                    if chat?.items.isEmpty ?? true, !(chat?.isBot ?? false) {
                        Button { sheet = .place } label: { Chip(symbol: placeSymbol, label: placeLabel) }
                            .buttonStyle(ChipStyle())
                            .accessibilityLabel("Place, \(placeLabel)")
                    }
                    if changed > 0 {
                        Button { sheet = .changes } label: {
                            HStack(spacing: Scale.space2) {
                                BitmapView(bits: Glyph.dot, ink: Ink.muted, scale: 2)
                                Roll(value: changed) { Text("\(changed)").font(Face.micro.monospacedDigit()).foregroundStyle(Ink.muted) }
                            }
                            .padding(.horizontal, Scale.space4).frame(height: 36).contentShape(Rectangle())
                        }
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityLabel("Changes: \(changed) \(changed == 1 ? "file" : "files")")
                    }
                    Spacer(minLength: 4)
                    if let c = chat, c.meter.context > 0 {
                        Button { sheet = .meter } label: {
                            HStack(spacing: 6) {
                                if c.meter.window > 0 { Gauge(share: c.meter.share, width: 24, height: 6) }
                                Roll(value: c.meter.context) { Text(c.meter.window > 0 ? "\(Int(c.meter.share * 100))%" : count(c.meter.context)).font(Face.micro.monospacedDigit()).foregroundStyle(Ink.muted) }
                            }
                        }
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityLabel(c.meter.window > 0 ? "Context \(Int(c.meter.share * 100)) percent full" : "Context \(count(c.meter.context)) tokens")
                    }
                    Button {
                        if ears.live { ears.stop() } else { before = draft.text; Task { await ears.start() } }
                    } label: {
                        Mark(symbol: "mic", ink: ears.live ? Ink.fg : Ink.muted, scale: 2).frame(width: 36, height: 36).contentShape(Rectangle())
                    }
                    .buttonStyle(ChipStyle())
                    .accessibilityLabel(ears.live ? "Stop listening" : "Dictate")
                    SendStop(stop: busy && !canSend, enabled: canSend || busy, stopping: chat?.stopping ?? false, waits: busy) { if ears.live { ears.stop() }; act() }
                }
                .padding(.horizontal, 4).padding(.bottom, 4)
            }
            .glassEffect(.regular, in: Notched(step: 2))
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
        .task(id: "\(project.state)\(busy)") {
            // As the Mac's changes mark: counted as the chat opens and as each turn ends.
            guard project.state == .joined, !busy, chat != nil, place != "+" else { return }
            changed = ((try? await project.machine.run(Script.diff, [place])).map { takeDiff($0).count }) ?? 0
        }
        .onChange(of: ears.words) { _, w in
            guard !w.isEmpty else { return }
            draft.text = before.isEmpty ? w : before + (before.hasSuffix(" ") || before.hasSuffix("\n") ? "" : " ") + w
        }
        .onChange(of: photos) { _, items in Task { await load(items) } }
        .onChange(of: mention != nil) { _, on in if on && files == nil { Task { await loadFiles() } } }
        .sheet(isPresented: $camera) { CameraPicker { save($0) }.ignoresSafeArea() }
    }

    private var placeholder: String {
        let who = Agent.of(pick).who
        if making { return "Making a worktree…" }
        if ears.live { return "Listening…" }
        if busy { return "\(who) reads this at its next step" }
        if let c = chat, c.isBot, c.blank { return "Give \(c.bot.isEmpty ? "it" : c.bot) a task" }
        return chat?.items.isEmpty ?? true ? "Ask \(who) anything · @ adds a file" : "Reply to \(who)"
    }

    private var place: String { chat?.cwd ?? model.places[key] ?? project.path }
    private var placeLabel: String {
        if place == "+" { return "New worktree" }
        if place == project.path { return "Local" }
        return (place as NSString).lastPathComponent
    }
    private var placeSymbol: String { place == project.path ? "laptopcomputer" : "arrow.triangle.branch" }

    private var thumbs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(draft.images, id: \.self) { path in
                    ZStack(alignment: .topTrailing) {
                        if let i = UIImage(contentsOfFile: path) { Image(uiImage: i).resizable().scaledToFill().frame(width: 56, height: 56).clipShape(Notched()) }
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
        if !p.isEmpty {
            Kept.lastModel = p
            Kept.recentModels = [p] + Kept.recentModels.filter { $0 != p }
        }
        model.askToNotify()
        draft = Kept.Draft()
        Kept.setDraft(key, draft)
        photos = []
        if chat == nil && place == "+" {
            making = true
            Task {
                let made = try? await project.machine.run(Script.tree, [project.path, project.path + "/" + worktrees, slugify(text), ""])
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

/// Messages waiting for the agent's next step, each as a small card.
struct Queue: View {
    var items: [Item]
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(items) { it in
                HStack(spacing: 8) {
                    Image(systemName: "clock").font(.system(size: 12)).foregroundStyle(Ink.muted)
                    Text(it.text).font(Face.secondary).foregroundStyle(Ink.fg).lineLimit(2)
                    Spacer()
                    Text("Queued").font(Face.micro).foregroundStyle(Ink.muted)
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(Notched().fill(Ink.input))
                .overlay(Notched().strokeBorder(Ink.hairline, lineWidth: CELL))
                .land()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Queued messages")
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
