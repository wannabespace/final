import SwiftUI
import AVKit
import PDFKit
import QuickLook
import CryptoKit
import FinalKit

// A reply's file that is no picture (FinalKit's Kinds and Sheets, the twins of lib/kinds.blood,
// lib/table.blood and lib/text_head.blood): a table's or a text's head drawn as the Mac draws it,
// fetched as it shows, as a picture is; anything else a card that fetches only on a tap, since the
// phone may be on cellular, and opens full screen: a PDF in PDFKit, a video or a sound in AVKit's
// player (nothing plays before the person presses play, and it stops as it closes), a table
// sortable, the rest in Quick Look. A page is never run here: its source shows as a text's does,
// and the Mac runs it. A local server's address is its machine's: a chip that copies it.

/// What a shown file is while it comes, and once here.
enum ShownState {
    case idle, loading, file(URL, Int), sheet(Sheet, Int, Bool), text(TextHead, Int, Bool), folder(Int), gone, big(Int), failed(String)
}

/// Fetches shown files with Script.picture, a table's or a text's head alone, and keeps each
/// copy in the app's temporary folder under its own extension for the views that open it.
@MainActor final class ShownFiles {
    static let shared = ShownFiles()
    private var held = Recent<ShownState>(most: 32)

    func load(_ r: PictureRef, _ kind: ShownKind) async -> ShownState {
        if let s = held.get(r.id) { return s }
        let s = await fetch(r, kind)
        switch s {
        case .failed: break
        default: held.put(r.id, s)
        }
        return s
    }

    private func fetch(_ r: PictureRef, _ kind: ShownKind) async -> ShownState {
        let ext = (r.path as NSString).pathExtension
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("shown", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let copy = dir.appendingPathComponent(SHA256.hash(data: Data(r.id.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() + (ext.isEmpty ? "" : "." + ext))
        if r.machine == nil {
            var dirFlag: ObjCBool = false
            guard FileManager.default.fileExists(atPath: r.path, isDirectory: &dirFlag) else { return .gone }
            if dirFlag.boolValue { return .folder(((try? FileManager.default.contentsOfDirectory(atPath: r.path)) ?? []).filter { !$0.hasPrefix(".") }.count) }
            guard let d = FileManager.default.contents(atPath: r.path) else { return .gone }
            return read(kind, URL(fileURLWithPath: r.path), d, d.count, part: false)
        }
        guard let m = r.machine else { return .gone }
        let out: String
        do { out = try await m.run(Script.picture, pictureArgs(r.path, kind)) } catch { return .failed(trouble(String(describing: error), m.name)) }
        switch readFetch(out) {
        case .gone: return .gone
        case let .dir(n): return .folder(n)
        case let .big(n): return .big(n)
        case let .failed(w): return .failed(w)
        case let .bytes(d):
            try? d.write(to: copy)
            return read(kind, copy, d, d.count, part: false)
        case let .head(n, d):
            try? d.write(to: copy)
            return read(kind, copy, d, n, part: true)
        }
    }

    private func read(_ kind: ShownKind, _ url: URL, _ d: Data, _ bytes: Int, part: Bool) -> ShownState {
        switch kind {
        case .table:
            let s = readSheet(d, tab: tabSeparated(url.lastPathComponent, d), most: tableRowsMost, head: part)
            return s.cols == 0 ? .file(url, bytes) : .sheet(s, bytes, part)
        case .text, .web:
            let h = textHead(d, most: showTextLines, head: part)
            return h.lines.isEmpty ? .file(url, bytes) : .text(h, bytes, part)
        default: return .file(url, bytes)
        }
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

/// One shown file of a reply, by its kind.
struct ShownFile: View {
    let ref: PictureRef
    let kind: ShownKind
    @State private var state = ShownState.idle
    @State private var open = false
    @State private var look: URL?

    private var name: String { ref.alt.isEmpty ? (ref.path as NSString).lastPathComponent : ref.alt }
    private var far: String { ref.machine.map { " on \($0.name)" } ?? "" }

    var body: some View {
        Group {
            switch state {
            case let .sheet(s, n, part): table(s, n, part)
            case let .text(h, n, part): text(h, n, part)
            default: chip
            }
        }
        .task(id: ref.id) {
            // A table's or a text's head comes as a picture does; the rest waits for a tap.
            if readInline(kind) || kind == .web || ref.machine == nil { await fetch() }
        }
        .fullScreenCover(isPresented: $open) {
            if case let .file(url, _) = state { ShownViewer(url: url, kind: kind, title: name, sheet: nil) }
            else if case let .sheet(s, _, _) = state { ShownViewer(url: nil, kind: .table, title: name, sheet: s) }
        }
        .quickLookPreview($look)
        #if DEBUG
        .onChange(of: Debug.Inject.shared.count) {
            // `openshown <name>`: as a tap on the shown file of that name (its alt text, else its file's).
            if Debug.Inject.shared.line == "openshown " + name { tap() }
        }
        #endif
    }

    private func fetch() async {
        if case .loading = state { return }
        state = .loading
        state = await ShownFiles.shared.load(ref, kind)
    }

    /// Opens what came: full screen in a view of its own, else Quick Look.
    private func show() {
        guard case let .file(url, _) = state else { return }
        if kind == .pdf || kind == .video || kind == .audio { open = true } else { look = url }
    }

    private var detail: String {
        switch state {
        case .idle: return "\(kindWords(kind))\(far) · Tap to load"
        case .loading: return "\(kindWords(kind))\(far) · Loading…"
        case let .file(_, n): return shownDetail(kind, bytes: n) + far
        case let .folder(n): return shownDetail(.folder, bytes: 0, items: n) + far
        case .gone: return "Not there any more"
        case let .big(n): return "\(kindWords(kind)) · \(sizeWords(n))\(far), too large to copy here"
        case let .failed(w): return w
        case let .sheet(_, n, _), let .text(_, n, _): return shownDetail(kind, bytes: n) + far
        }
    }

    /// A tap: fetches what has not come, then opens it.
    private func tap() {
        switch state {
        case .idle, .failed: Task { await fetch(); show() }
        case .file: show()
        case .sheet: open = true
        default: break
        }
    }

    private var chip: some View {
        Button { tap() } label: {
            Card {
                HStack(spacing: 12) {
                    Image(systemName: shownGlyph(kind)).font(.system(size: 18)).foregroundStyle(Ink.muted).frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(Face.line).foregroundStyle(Ink.fg).lineLimit(1).truncationMode(.middle)
                        Text(detail).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    if case .loading = state { ProgressView() }
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityValue(detail)
    }

    private func table(_ s: Sheet, _ n: Int, _ part: Bool) -> some View {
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
            Text("\(name) · \(shownDetail(kind, bytes: n))\(far)\(part ? ", its start shown" : "")").font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1)
        }
        .accessibilityHint("Opens it full screen")
    }

    private func text(_ h: TextHead, _ n: Int, _ part: Bool) -> some View {
        let more = textMore(h)
        return Card {
            VStack(alignment: .leading, spacing: 6) {
                Text(ref.path).font(Face.micro).foregroundStyle(Ink.muted).lineLimit(1).truncationMode(.middle)
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(h.lines.joined(separator: "\n")).font(Face.code).foregroundStyle(Ink.fg).fixedSize()
                }
                if kind == .web { Text("A page runs on the Mac, never here").font(Face.secondary).foregroundStyle(Ink.muted) }
                if !more.isEmpty { Text(more).font(Face.secondary).foregroundStyle(Ink.muted) }
            }
            .padding(12)
        }
        .accessibilityLabel(name)
        .accessibilityValue(shownDetail(kind, bytes: n))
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

/// A shown file full screen: a PDF in PDFKit, a video or a sound in AVKit's player, paused until
/// the person presses play and stopped as it closes, or a table, sorted by a tap on a column's head.
struct ShownViewer: View {
    let url: URL?
    let kind: ShownKind
    let title: String
    let sheet: Sheet?
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?

    var body: some View {
        ZStack(alignment: .topLeading) {
            Ink.body.ignoresSafeArea()
            Group {
                if kind == .pdf, let url { PDFPages(url: url) }
                else if kind == .video || kind == .audio { VideoPlayer(player: player) }
                else if let sheet { SheetPage(sheet: sheet) }
            }
            .padding(.top, 56)
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.fg).frame(width: 44, height: 44)
                }
                .glassEffect(.regular.interactive(), in: Circle())
                .accessibilityLabel("Close")
                Text(title).font(Face.line).foregroundStyle(Ink.fg).lineLimit(1).truncationMode(.middle)
            }
            .padding(.leading, 16).padding(.top, 8)
        }
        .onAppear { if let url, kind == .video || kind == .audio { player = AVPlayer(url: url) } }
        .onDisappear { player?.pause(); player = nil }
        .accessibilityAction(.escape) { dismiss() }
    }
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
        let widths = sheetWidths(sheet.head, Array(sheet.rows.prefix(200)), cols: sheet.cols).map { CGFloat($0) }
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
