import SwiftUI
import AVKit
import PDFKit
import WebKit
import UniformTypeIdentifiers
import QuickLook
import FinalKit

// A reply's file that is no picture (FinalKit's Kinds and Sheets, the twins of lib/kinds.blood,
// lib/table.blood and lib/text_head.blood): a table's or a text's head drawn as the Mac draws it,
// fetched as it shows, as a picture is; anything else a card that says its size and fetches only on a
// tap, since the phone may be on cellular, with how far it is and Cancel, and opens full screen: a PDF
// in PDFKit, a video or a sound in AVKit's player (nothing plays before the person presses play, and it
// stops as it closes), a table sortable, the rest in Quick Look. What cannot be shown says so in a
// sentence, and a tap offers what can still be done with it. A page is never run here: its source shows
// as a text's does, and the Mac runs it. A local server's address is its machine's: a chip that copies it.

let goneWords = "Not there any more"
let shutWords = "It may not be read there"

/// What a shown file is, as its machine last said.
enum ShownState {
    case asking, there, sheet(Sheet, Bool), text(TextHead, Bool), folder(Int), gone, shut, failed(String)
}

/// One file a reply shows and its copy here, whoever draws it: a fetch goes on while its card is
/// scrolled away.
@MainActor @Observable final class FileCopy {
    let ref: PictureRef
    /// Read from its name, else once its first bytes are here.
    private(set) var kind: ShownKind?
    private(set) var state = ShownState.asking { didSet { said() } }
    private(set) var bytes = 0
    /// How many bytes are here while it comes.
    private(set) var coming: Int? { didSet { said() } }
    private(set) var url: URL?
    /// Why the copy that came cannot be shown on this phone.
    private(set) var cannot = "" { didSet { said() } }
    @ObservationIgnored private var there = FileThere.gone
    @ObservationIgnored private var work: Task<Void, Error>?

    private static var held = Recent<FileCopy>(most: 64)
    static func of(_ r: PictureRef) -> FileCopy {
        if let f = held.get(r.id) { return f }
        let f = FileCopy(r)
        held.put(r.id, f)
        return f
    }

    init(_ r: PictureRef) { ref = r; kind = kindByExt(r.path) }

    /// Asks its machine what it is, with a table's or a text's head.
    func look() async {
        guard let m = ref.machine else { state = .gone; return }
        do {
            let reads = kind.map { readInline($0) || $0 == .web } ?? true
            var d = Data()
            if reads { (there, d) = try await m.head(ref.path, showHead) } else { there = try await m.look(ref.path) }
            switch there {
            case .gone: state = .gone
            case .shut: state = .shut
            case let .folder(n): kind = .folder; state = .folder(n)
            case let .file(n, stamp):
                bytes = n
                if kind == nil { kind = kindByHead([UInt8](d.prefix(512))) ?? (isText(d) ? .text : .other) }
                let u = Copies.url(ref, n, stamp)
                if Copies.has(u) { await came(u) }
                state = read(d, part: d.count < n)
            }
        } catch {
            if let u = Copies.last(ref) {
                bytes = (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                await came(u)
                state = .there
            } else { state = .failed(Copies.why(error, m)) }
        }
    }

    private func read(_ d: Data, part: Bool) -> ShownState {
        switch kind {
        case .table:
            let s = readSheet(d, tab: tabSeparated(ref.path, d), most: tableRowsMost, head: part)
            return s.cols == 0 ? .there : .sheet(s, part)
        case .text, .web:
            let h = textHead(d, most: showTextLines, head: part)
            return h.lines.isEmpty ? .there : .text(h, part)
        default: return .there
        }
    }

    /// Brings it whole, going on from what a fetch cut off left; false when it did not come.
    func fetch() async -> Bool {
        if url != nil { return true }
        if case .failed = state { await look() }
        guard coming == nil, url == nil, let m = ref.machine, case let .file(n, stamp) = there else { return url != nil }
        if case .failed = state { return false }
        let u = Copies.url(ref, n, stamp)
        // Half a gigabyte is left to the phone.
        let room = (try? Kept.copies.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage).flatMap { $0 } ?? .max
        if Int64(n) > room - 500_000_000 { state = .failed("This iPhone has no room for its \(sizeWords(n)).") ; return false }
        coming = 0
        let there = there, path = ref.path
        let heard: @Sendable (Int) -> Void = { [weak self] have in Task { @MainActor in self?.heard(have) } }
        let w = Task { try await m.copy(path, there, to: u, heard: heard) }
        work = w
        do {
            try await w.value
            Copies.prune(u)
            await came(u)
        } catch is CancellationError {} catch { state = .failed(Copies.why(error, m)) }
        work = nil
        coming = nil
        return url != nil
    }

    /// How far it is, told on no more often than it reads.
    private func heard(_ have: Int) {
        if let c = coming, have > c, have == bytes || have - c > bytes / 200 { coming = have }
    }

    func cancel() { work?.cancel() }

    private func came(_ u: URL) async {
        Copies.touch(u)
        if bytes == 0 { cannot = "It is empty" }
        else if kind == .video || kind == .audio {
            if !((try? await AVURLAsset(url: u).load(.isPlayable)) ?? false), !WebVideo.plays(u) { cannot = "This iPhone cannot play it" }
        } else if kind == .pdf, PDFDocument(url: u) == nil { cannot = "It is not a PDF this iPhone can show" }
        url = u
    }

    /// Its card's second line.
    var detail: String {
        let k = kindWords(kind ?? .other), far = ref.machine.map { " on \($0.name)" } ?? "", what = shownDetail(kind ?? .other, bytes: bytes) + far
        if let c = coming { return "\(c < 1024 * 1024 ? sizeWords(c) : String(format: "%.1f MB", Double(c) / 1_048_576)) of \(sizeWords(bytes))" }
        switch state {
        case .asking: return k + far
        case .there where bytes == 0: return "\(k)\(far) · Empty"
        case .text where kind == .web: return what
        case .there, .text: return what + (!cannot.isEmpty ? " · " + cannot : url != nil ? "" : willPlay ? " · Tap to load" : " · This iPhone cannot play it")
        case .sheet: return what
        case let .folder(n): return shownDetail(.folder, bytes: 0, items: n) + far
        case .gone: return goneWords
        case .shut: return shutWords
        case let .failed(w): return w + (w.hasSuffix(".") ? "" : ".") + " Tap to try again"
        }
    }

    /// Whether what its name says is one this phone may play: said before it is fetched.
    var willPlay: Bool {
        guard kind == .video || kind == .audio, let t = UTType(filenameExtension: (ref.path as NSString).pathExtension) else { return true }
        return WebVideo.plays(URL(fileURLWithPath: ref.path)) || AVURLAsset.audiovisualTypes().contains { UTType($0.rawValue) == t }
    }

    private func said() {
        #if DEBUG
        Debug.shown(ref.path, detail)
        #endif
    }
}

/// A shown file's SF Symbol.
func shownGlyph(_ k: ShownKind) -> String {
    switch k {
    case .image: "photo"
    case .pdf: "doc.richtext"
    case .video: "film"
    case .audio: "waveform"
    case .web: "globe"
    case .table: "tablecells"
    case .text: "doc.text"
    case .model: "cube"
    case .doc: "doc"
    case .folder: "folder"
    case .other: "shippingbox"
    }
}

/// One shown file of a reply, by its kind; `now`: the person asked for it by its path, so it is fetched
/// and opened with no other tap.
struct ShownFile: View {
    let ref: PictureRef
    var now = false
    @State private var open = false
    @State private var look: URL?
    @State private var ways = false

    private var copy: FileCopy { FileCopy.of(ref) }
    private var kind: ShownKind { copy.kind ?? .other }
    private var name: String { ref.alt.isEmpty ? (ref.path as NSString).lastPathComponent : ref.alt }
    private var far: String { ref.machine.map { " on \($0.name)" } ?? "" }

    var body: some View {
        if copy.kind == .image { Picture(ref: ref).frame(maxWidth: .infinity, maxHeight: 400, alignment: .leading).clipShape(Notched()) } else { card }
    }

    private var card: some View {
        Group {
            switch copy.state {
            case let .sheet(s, part): table(s, part)
            case let .text(h, part): text(h, part)
            default: chip
            }
        }
        .task(id: ref.id) {
            if case .asking = copy.state { await copy.look() }
            if now, case .there = copy.state { tap() }
        }
        .fullScreenCover(isPresented: $open) {
            if case let .sheet(s, _) = copy.state { ShownViewer(url: copy.url, kind: .table, title: name, sheet: s) }
            else if let url = copy.url { ShownViewer(url: url, kind: kind, title: name, sheet: nil) }
        }
        .quickLookPreview($look)
        .ways($ways, ref, why: kind == .web ? "A page runs on the Mac, never here" : copy.detail, url: copy.url)
        #if DEBUG
        .onChange(of: Debug.Inject.shared.count) {
            // `openshown <name>`: as a tap on the shown file of that name (its alt text, else its
            // file's); `cancelshown <name>`: its Cancel.
            let l = Debug.Inject.shared.line
            if l == "openshown " + name { tap() }
            if l == "cancelshown " + name { copy.cancel() }
        }
        #endif
    }

    /// A tap: fetches what has not come, then opens it: full screen in a view of its own, else Quick
    /// Look; what cannot be shown offers what can still be done with it.
    private func tap() {
        if copy.coming != nil { return }
        if case .sheet = copy.state { open = true; return said(true) }
        // Its file can still go to a browser of the phone's.
        if case .text = copy.state, kind == .web { Task { _ = await copy.fetch(); offer() }; return }
        switch copy.state {
        case .asking: break
        case .there where copy.bytes == 0: offer()
        case .there, .text, .failed:
            Task {
                guard await copy.fetch(), let u = copy.url else { return }
                if !copy.cannot.isEmpty { return offer() }
                if kind == .pdf || kind == .video || kind == .audio { open = true } else { look = u }
                said(true)
            }
        default: offer()
        }
    }

    private func offer() { ways = true; said(false) }
    private func said(_ shown: Bool) { Usage.shared.fileOpen(kind, shown: shown) }

    private var chip: some View {
        Button { tap() } label: {
            Card {
                HStack(spacing: 12) {
                    Image(systemName: shownGlyph(kind)).font(.system(size: 18)).foregroundStyle(Ink.muted).frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(Face.line).foregroundStyle(Ink.fg).lineLimit(1).truncationMode(.middle)
                        Text(copy.detail).font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.muted).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    if let c = copy.coming {
                        ProgressView(value: Double(c), total: Double(max(copy.bytes, 1))).progressViewStyle(.circular).accessibilityHidden(true)
                        Color.clear.frame(width: 28, height: 28)
                    } else if case .asking = copy.state { ProgressView() }
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityValue(copy.detail)
        .overlay(alignment: .trailing) {
            if copy.coming != nil {
                Button { copy.cancel() } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.muted).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("Cancel")
            }
        }
    }

    private func table(_ s: Sheet, _ part: Bool) -> some View {
        let cols = min(s.cols, showTableCols)
        let rows = s.rows.prefix(showTableRows).map { Array($0.prefix(cols)) }
        let align: [Align] = (0..<cols).map { numericCol(rows, $0) ? .trailing : .leading }
        let more = tableMore(s, rows: showTableRows, cols: showTableCols)
        return VStack(alignment: .leading, spacing: 6) {
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    TableBlock(header: Array(s.head.prefix(cols)), align: align, rows: rows)
                    if !more.isEmpty { Text(more).font(Face.secondary).foregroundStyle(Ink.muted).padding(.horizontal, 10).padding(.vertical, 8) }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { tap() }
            Text("\(name) · \(shownDetail(kind, bytes: copy.bytes))\(far)\(part ? ", its start shown" : "")").font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1)
        }
        .accessibilityHint("Opens it full screen")
    }

    private func text(_ h: TextHead, _ part: Bool) -> some View {
        let more = textMore(h)
        return Card {
            VStack(alignment: .leading, spacing: 6) {
                Text(ref.said).font(Face.micro).foregroundStyle(Ink.muted).lineLimit(1).truncationMode(.middle)
                ScrollView(.horizontal, showsIndicators: false) {
                    // A line of any length: past the screen's few widths it is the whole file's to show.
                    Text(h.lines.map { $0.prefix(400) }.joined(separator: "\n")).font(Face.code).foregroundStyle(Ink.fg).fixedSize()
                }
                if kind == .web { Text("A page runs on the Mac, never here").font(Face.secondary).foregroundStyle(Ink.muted) }
                if copy.coming != nil || !copy.cannot.isEmpty { Text(copy.detail).font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.muted) }
                else if !more.isEmpty { Text(more).font(Face.secondary).foregroundStyle(Ink.muted) }
            }
            .padding(12)
        }
        .contentShape(Rectangle())
        .onTapGesture { tap() }
        .accessibilityLabel(name)
        .accessibilityValue(copy.detail)
        .accessibilityAddTraits(.isButton)
    }
}

/// A local server's address a reply shows: its machine's, so the phone only copies it.
struct LocalChip: View {
    let address: LocalAddress
    var body: some View {
        Card {
            HStack(spacing: 12) {
                Image(systemName: "network").font(.system(size: 18)).foregroundStyle(Ink.muted).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(address.name).font(Face.line).foregroundStyle(Ink.fg).lineLimit(1)
                    Text("Local server on its machine").font(Face.secondary).foregroundStyle(Ink.muted)
                }
                Spacer(minLength: 0)
                CopyButton(text: address.url, label: "Copy Address")
            }
            .padding(.leading, 12).padding(.trailing, 4).padding(.vertical, 10)
        }
    }
}

/// Hands `url` to the system's share sheet, from whatever is on top: Save to Files, Save Video, another app.
@MainActor func share(_ url: URL) {
    var top = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
    while let t = top?.presentedViewController, !t.isBeingDismissed { top = t }
    top?.present(UIActivityViewController(activityItems: [url], applicationActivities: nil), animated: true)
}

/// A viewer's Share, on glass as its Close.
struct ShareCopy: View {
    let url: () async -> URL?
    var body: some View {
        Button { Task { if let u = await url() { share(u) } } } label: {
            Image(systemName: "square.and.arrow.up").font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.fg).frame(width: 44, height: 44)
        }
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel("Share")
    }
}

extension View {
    /// What can still be done with a file that cannot be shown: try again, share what came, copy its path.
    func ways(_ on: Binding<Bool>, _ ref: PictureRef, why: String, url: URL?, again: (() -> Void)? = nil) -> some View {
        confirmationDialog((ref.path as NSString).lastPathComponent, isPresented: on, titleVisibility: .visible) {
            if let again { Button("Try Again", action: again) }
            if let url { Button("Share…") { share(url) } }
            Button("Copy Path") { UIPasteboard.general.string = ref.said }
        } message: { Text(why) }
        #if DEBUG
        .onChange(of: on.wrappedValue) { if on.wrappedValue { Debug.shown(ref.path, "ways: \(why)\(again != nil ? " | Try Again" : "")\(url != nil ? " | Share" : "") | Copy Path") } }
        #endif
    }
}

/// A shown file full screen: a PDF in PDFKit, a video or a sound in AVKit's player, paused until
/// the person presses play and stopped as it closes, or a table, sorted by a tap on a column's head.
struct ShownViewer: View {
    let url: URL?
    let kind: ShownKind
    let title: String
    let sheet: Sheet?
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?

    private var plays: Bool { kind == .video || kind == .audio }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Ink.body.ignoresSafeArea()
            Group {
                if let sheet { SheetPage(sheet: sheet) }
                else if let url, kind == .pdf { PDFPages(url: url) }
                else if let url, WebVideo.plays(url) { WebVideo(url: url) }
                else if plays { VideoPlayer(player: player) }
            }
            .padding(.top, 56)
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.fg).frame(width: 44, height: 44)
                }
                .glassEffect(.regular.interactive(), in: Circle())
                .accessibilityLabel("Close")
                Text(title).font(Face.line).foregroundStyle(Ink.fg).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 8)
                if let url { ShareCopy { url } }
            }
            .padding(.horizontal, 16).padding(.top, 8)
        }
        .onAppear {
            guard let url, plays else { return }
            // Heard with the ringer off, as a video is anywhere; other sound goes on until play is pressed.
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            if !WebVideo.plays(url) { player = AVPlayer(url: url) }
        }
        .onDisappear {
            guard plays else { return }
            player?.pause()
            player = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            try? AVAudioSession.sharedInstance().setCategory(.soloAmbient)
        }
        .accessibilityAction(.escape) { dismiss() }
        #if DEBUG
        .onChange(of: Debug.Inject.shared.count) {
            // `playshown`: its player's play; `closeshown`: Close; `shareshown`: Share.
            let l = Debug.Inject.shared.line
            if l == "playshown" { player?.play() }
            if l == "closeshown" { dismiss() }
            if l == "shareshown", let url { share(url) }
        }
        .task {
            while !Task.isCancelled, let url, plays {
                try? await Task.sleep(for: .seconds(1))
                guard let p = player, let i = p.currentItem else { continue }
                let sound = ((try? await i.asset.loadTracks(withMediaType: .audio)) ?? []).count
                Debug.shown(url.path, "player ready=\(i.status == .readyToPlay) at=\(String(format: "%.1f", p.currentTime().seconds)) of=\(String(format: "%.1f", i.duration.seconds)) sound=\(sound) size=\(Int(i.presentationSize.width))x\(Int(i.presentationSize.height)) session=\(AVAudioSession.sharedInstance().category.rawValue)")
            }
        }
        #endif
    }
}

/// A WebM in WebKit's own player, which plays what AVFoundation does not; nothing plays before a press.
struct WebVideo: UIViewRepresentable {
    let url: URL
    static func plays(_ u: URL) -> Bool { u.pathExtension.lowercased() == "webm" }
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()
        c.defaultWebpagePreferences.allowsContentJavaScript = false
        c.allowsInlineMediaPlayback = true
        // In the viewer, under its Close and Share, not over them.
        c.userContentController.addUserScript(WKUserScript(source: "document.querySelector('video')?.setAttribute('playsinline', '')", injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        c.mediaTypesRequiringUserActionForPlayback = .all
        let v = WKWebView(frame: .zero, configuration: c)
        v.isOpaque = false
        v.backgroundColor = .black
        v.loadFileURL(url, allowingReadAccessTo: url)
        #if DEBUG
        Task { @MainActor [weak v] in
            while let v {
                try? await Task.sleep(for: .seconds(1))
                if Debug.Inject.shared.line == "playshown" { _ = try? await v.evaluateJavaScript("document.querySelector('video').play(); 0") }
                let s = try? await v.evaluateJavaScript("(v => v ? `web ready=${v.readyState} at=${v.currentTime} of=${v.duration} size=${v.videoWidth}x${v.videoHeight} paused=${v.paused} error=${v.error && v.error.message}` : 'no video')(document.querySelector('video'))")
                Debug.shown(url.path, "\(s ?? "nothing")")
            }
        }
        #endif
        return v
    }
    func updateUIView(_ v: WKWebView, context: Context) {}
}

/// PDFKit's view of a PDF, a page under another; its links open nothing.
private struct PDFPages: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.document = PDFDocument(url: url)
        v.delegate = context.coordinator
        return v
    }
    func updateUIView(_ v: PDFView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator() }
    @MainActor final class Coordinator: NSObject, @preconcurrency PDFViewDelegate {
        // A link in it opens nothing, as on the Mac.
        func pdfViewWillClick(onLink sender: PDFView, with url: URL) {}
    }
}

/// A table whole: its head kept over its rows, a tap on a column's head sorting by it, up, then
/// down, then as it was (sortedRows, as the Mac's).
private struct SheetPage: View {
    let sheet: Sheet
    @State private var sort: (col: Int, down: Bool)?

    var body: some View {
        // With room for the sorted column's mark.
        let widths = sheetWidths(sheet.head.map { $0 + "  " }, sheet.rows, cols: sheet.cols).map { CGFloat($0) }
        let right = (0..<sheet.cols).map { numericCol(Array(sheet.rows.prefix(200)), $0) }
        let order = sort.map { sortedRows(sheet.rows, $0.col, down: $0.down) } ?? Array(sheet.rows.indices)
        ScrollView([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    ForEach(order, id: \.self) { i in
                        row(sheet.rows[i], widths, right, head: false)
                        Rectangle().fill(Ink.hairline).frame(height: CELL)
                    }
                } header: {
                    HStack(spacing: 0) {
                        ForEach(0..<sheet.cols, id: \.self) { k in
                            Button { tap(k) } label: {
                                HStack(spacing: 4) {
                                    Text(sheet.head[k]).font(Face.sans(15, .medium)).foregroundStyle(Ink.muted).lineLimit(1)
                                    if let s = sort, s.col == k { Image(systemName: s.down ? "chevron.down" : "chevron.up").font(.system(size: 10, weight: .semibold)).foregroundStyle(Ink.muted) }
                                }
                                .frame(width: widths[k], alignment: right[k] ? .trailing : .leading)
                                .padding(.horizontal, 10).frame(height: 36)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .background(Ink.body)
                }
            }
            .padding(.horizontal, 6)
        }
    }

    private func tap(_ k: Int) {
        if let s = sort, s.col == k { sort = s.down ? nil : (k, true) } else { sort = (k, false) }
    }

    private func row(_ cells: [String], _ widths: [CGFloat], _ right: [Bool], head: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<min(cells.count, widths.count), id: \.self) { k in
                Text(cells[k]).font(Face.sans(15)).foregroundStyle(Ink.fg).lineLimit(1).truncationMode(.tail)
                    .frame(width: widths[k], alignment: right[k] ? .trailing : .leading)
                    .padding(.horizontal, 10).frame(height: 32)
            }
        }
    }
}
