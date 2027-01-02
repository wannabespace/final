import SwiftUI
import UIKit
import ImageIO
import WebKit
import CryptoKit
import FinalKit

/// A picture to show: a file on this phone (machine nil), or one on a machine. `of` is the reply that
/// shows it: a file written again under its name is looked at again for a later one.
struct PictureRef: Hashable, Identifiable {
    var machine: Machine?
    var path: String
    var alt = ""
    var of = ""
    /// Its path as a person writes it: `~/`, which the scripts are given as `/~/`.
    var said: String { path.hasPrefix("/~/") ? String(path.dropFirst()) : path }
    var place: String { (machine?.id ?? "") + "\u{0}" + path }
    var id: String { of + "\u{0}" + place }
    static func == (a: PictureRef, b: PictureRef) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// A picture read: as large as a phone can use it, and the file it is of, which plays when it moves.
struct Pictured {
    var image: UIImage
    var url: URL
    var moves = false
}

/// What a picture is while it comes: coming, here, or why not, in the words the Mac uses.
enum PictureState {
    case loading, image(Pictured), gone, shut, big(Int), other(URL), failed(String)
    var why: String? {
        switch self {
        case .gone: goneWords
        case .shut: shutWords
        case let .big(n): "Too large to show here (\(sizeWords(n)))"
        case .other: "It is not a picture this \(thisDevice) can show."
        case let .failed(w): w
        default: nil
        }
    }
    /// What came, to share.
    var url: URL? {
        switch self {
        case let .image(p): p.url
        case let .other(u): u
        default: nil
        }
    }
}

/// The files brought from machines (FinalKit's Copies.swift): each in a folder of its own named by its
/// place, its size and when it last changed, so one written again is brought again, under its own name.
enum Copies {
    private static func key(_ r: PictureRef) -> String { copiesTag(r.machine?.id ?? "") + SHA256.hash(data: Data(r.place.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() }

    static func url(_ r: PictureRef, _ bytes: Int, _ stamp: Int) -> URL {
        Kept.copies.appendingPathComponent("\(key(r))-\(bytes)-\(stamp)", isDirectory: true).appendingPathComponent((r.path as NSString).lastPathComponent)
    }

    static func has(_ u: URL) -> Bool { FileManager.default.fileExists(atPath: u.path) }

    /// The copy brought last, for a machine that does not answer.
    static func last(_ r: PictureRef) -> URL? {
        let k = key(r), all = (try? FileManager.default.contentsOfDirectory(at: Kept.copies, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let mine = all.filter { $0.lastPathComponent.hasPrefix(k) }.map { ($0.appendingPathComponent((r.path as NSString).lastPathComponent), (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
        let u = mine.filter { has($0.0) }.max { $0.1 < $1.1 }?.0
        if let u { touch(u) }
        return u
    }

    /// Used again: it is the newest, so it goes last.
    static func touch(_ u: URL) { try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: u.deletingLastPathComponent().path) }

    static func prune(_ kept: URL) {
        let dir = Kept.copies, name = kept.deletingLastPathComponent().lastPathComponent
        Task.detached(priority: .background) { pruneCopies(dir, but: name) }
    }

    /// Why a fetch failed, in words: nothing here tries again by itself.
    @MainActor static func why(_ e: Error, _ m: Machine) -> String { (e as? CopyFailure)?.words ?? trouble(String(describing: e), m.name).replacingOccurrences(of: "; trying again", with: "") }
}

/// The side of the largest picture held: a phone shows no more of it, and a whole one of 12000 a side
/// is 400 MB.
private let pictureSide = 4096

/// Reads a picture off the main thread as every kind the phone knows, turned as its camera says.
private func readPicture(_ url: URL) async -> Pictured? {
    await Task.detached(priority: .userInitiated) { () -> Pictured? in
        guard let s = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any]
        let side = max(p?[kCGImagePropertyPixelWidth] as? Int ?? 0, p?[kCGImagePropertyPixelHeight] as? Int ?? 0)
        let how: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: min(side > 0 ? side : pictureSide, pictureSide)]
        guard let i = CGImageSourceCreateThumbnailAtIndex(s, 0, how as CFDictionary) else { return nil }
        return Pictured(image: UIImage(cgImage: i), url: url, moves: CGImageSourceGetCount(s) > 1 && !["public.tiff", "public.heic"].contains(CGImageSourceGetType(s) as String? ?? ""))
    }.value
}

/// An SVG drawn as an image of a page of its own, where none of its scripts run and nothing it names loads.
@MainActor private func drawSVG(_ url: URL) async -> Pictured? {
    guard let d = try? Data(contentsOf: url), String(decoding: d.prefix(4096), as: UTF8.self).contains("<svg") else { return nil }
    let c = WKWebViewConfiguration()
    c.websiteDataStore = .nonPersistent()
    c.defaultWebpagePreferences.allowsContentJavaScript = false
    let v = WKWebView(frame: CGRect(x: 0, y: 0, width: 1024, height: 1024), configuration: c)
    v.isOpaque = false
    v.backgroundColor = .clear
    v.loadHTMLString("<!doctype html><meta name='viewport' content='width=device-width'><body style='margin:0;background:transparent'><img style='display:block;width:100%' src='data:image/svg+xml;base64,\(d.base64EncodedString())'>", baseURL: nil)
    for _ in 0..<50 {
        try? await Task.sleep(for: .milliseconds(100))
        let i = "document.images[0]"
        guard let h = try? await v.evaluateJavaScript("\(i) && \(i).complete ? (\(i).naturalWidth ? \(i).getBoundingClientRect().height : -1) : 0") as? Double, h != 0 else { continue }
        guard h > 0 else { return nil }
        let all = WKSnapshotConfiguration()
        all.rect = CGRect(x: 0, y: 0, width: 1024, height: min(h, 4096))
        v.frame.size.height = all.rect.height
        guard let shot = try? await v.takeSnapshot(configuration: all), let cg = shot.cgImage else { return nil }
        return Pictured(image: UIImage(cgImage: cg), url: url)
    }
    return nil
}

/// Fetches pictures once and keeps them: in memory while the app runs (the 48 used last), on
/// disk across launches (`Copies`).
@MainActor final class Pictures {
    static let shared = Pictures()
    private var held = Recent<Pictured>(most: 48)

    func load(_ r: PictureRef) async -> PictureState {
        if let i = held.get(r.id) { return .image(i) }
        let s = await fetch(r)
        if case let .image(p) = s { held.put(r.id, p) }
        return s
    }

    private func fetch(_ r: PictureRef) async -> PictureState {
        guard let m = r.machine, !r.path.hasPrefix(Kept.images.path) else {
            let u = URL(fileURLWithPath: Kept.image(r.path))
            return Copies.has(u) ? await read(u) : .gone
        }
        do {
            let there = try await m.look(r.path)
            switch there {
            case .gone: return .gone
            case .shut: return .shut
            case let .folder(n): return .failed(shownDetail(.folder, bytes: 0, items: n))
            case let .file(n, stamp):
                if n > pictureMost { return .big(n) }
                let u = Copies.url(r, n, stamp)
                if Copies.has(u) { Copies.touch(u) } else { try await m.copy(r.path, there, to: u); Copies.prune(u) }
                return await read(u)
            }
        } catch {
            if let u = Copies.last(r) { return await read(u) }
            return .failed(Copies.why(error, m))
        }
    }

    private func read(_ u: URL) async -> PictureState {
        if let p = await readPicture(u) { return .image(p) }
        if let p = await drawSVG(u) { return .image(p) }
        return .other(u)
    }
}

extension EnvironmentValues {
    /// The reply's pictures, so the viewer swipes between them, for its Markdown's image blocks.
    @Entry var pictures: [PictureRef] = []
    /// The machine and folder a reply's picture paths are read from, and the reply.
    @Entry var pictureBase: (machine: Machine?, cwd: String, of: String)? = nil
}

extension View {
    /// A thumbnail's number over its foot, the one its tag in the message has; what it is called says it aloud.
    func numbered(_ n: Int) -> some View {
        overlay(alignment: .bottomLeading) {
            Text("\(n)").font(Face.micro.monospacedDigit()).foregroundStyle(Ink.fg).padding(.horizontal, 5).background(Ink.input).clipShape(Notched()).padding(4)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// One picture, wherever it is: drawn as it fits (fill for a thumbnail), a dither while it comes,
/// why not when it cannot be; a tap opens the viewer on it among its message's pictures, or offers
/// what can still be done with it.
struct Picture: View {
    let ref: PictureRef
    var all: [PictureRef] = []
    var fill = false
    @State private var state = PictureState.loading
    @State private var open = false
    @State private var ways = false

    var body: some View {
        ZStack {
            switch state {
            case let .image(p):
                Image(uiImage: p.image).resizable().aspectRatio(contentMode: fill ? .fill : .fit)
                    .overlay(alignment: .bottomTrailing) {
                        // It plays once opened, as on the Mac.
                        if p.moves { Image(systemName: "play.fill").font(.system(size: 11)).foregroundStyle(Ink.fg).frame(width: Tall.mini, height: Tall.mini).background(Circle().fill(Ink.input)).padding(8) }
                    }
            case .loading:
                DitherBox(level: 0.25, ink: Ink.grain)
            default:
                ZStack {
                    DitherBox(level: 0.12, ink: Ink.grain)
                    VStack(spacing: 4) {
                        Image(systemName: "photo").font(.system(size: 14)).foregroundStyle(Ink.muted)
                        if !fill { Text(state.why ?? "").font(Face.micro).foregroundStyle(Ink.muted).multilineTextAlignment(.center) }
                    }
                    .padding(6)
                }
            }
        }
        .clipped()
        .contentShape(Rectangle())
        .onTapGesture {
            if case .image = state { open = true } else if state.why != nil { ways = true } else { return }
            Usage.shared.fileOpen(.image, shown: open)
        }
        .task(id: ref.id) { await load() }
        .ways($ways, ref, why: state.why ?? "", url: state.url, again: { if case .failed = state { { Task { state = .loading; await load() } } } else { nil } }())
        #if DEBUG
        .onChange(of: Debug.Inject.shared.count) {
            // `openpicture <alt>`: as a tap on the picture of that alt text.
            if Debug.Inject.shared.line == "openpicture " + ref.alt { if case .image = state { open = true } else { ways = true } }
        }
        #endif
        .fullScreenCover(isPresented: $open) {
            let list = all.contains(ref) ? all : [ref]
            PictureViewer(refs: list, page: list.firstIndex(of: ref) ?? 0)
        }
        .accessibilityElement()
        .accessibilityLabel(ref.alt.isEmpty ? "Picture" : ref.alt)
        .accessibilityHint(state.why ?? "Opens it full screen")
        .accessibilityAddTraits(.isImage)
    }

    private func load() async {
        state = await Pictures.shared.load(ref)
        #if DEBUG
        if case let .image(p) = state { Debug.shown(ref.path, "picture \(Int(p.image.size.width))x\(Int(p.image.size.height))\(p.moves ? " moves" : "")") } else { Debug.shown(ref.path, state.why ?? "loading") }
        #endif
    }
}

/// A reply's image block: one picture as wide as fits up to PICTURE_H tall, several side by side
/// PICTURES_H tall, as files/reply_files.blood draws them; a picture that names no file reads as its link.
struct PictureBlock: View {
    var pics: [Pic]
    @Environment(\.pictures) private var set
    @Environment(\.pictureBase) private var base

    var body: some View {
        let named = pics.compactMap { p -> PictureRef? in
            let at = pictureAt(p.dest, cwd: base?.cwd ?? "")
            return at.isEmpty ? nil : PictureRef(machine: base?.machine, path: at, alt: p.alt, of: base?.of ?? "")
        }
        // A picture as itself; any other file by its kind (Shown.swift), one whose name says none by
        // its first bytes.
        let refs = named.filter { kindByExt($0.path) == .image }
        let files = named.filter { kindByExt($0.path) != .image }
        let all = set.filter { kindByExt($0.path) == .image }
        if refs.count == 1 {
            Picture(ref: refs[0], all: all).frame(maxWidth: .infinity, maxHeight: 400, alignment: .leading).clipShape(Notched())
        } else if !refs.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(refs) { r in Picture(ref: r, all: all).frame(height: 200).frame(minWidth: 120, maxWidth: 320).clipShape(Notched()) }
                }
            }
        }
        ForEach(files) { ShownFile(ref: $0) }
        ForEach(pics.filter { pictureAt($0.dest, cwd: base?.cwd ?? "").isEmpty }, id: \.self) { p in
            if let l = localAddress(p.dest) { LocalChip(address: l) } else { Text(inline("[\(p.alt.isEmpty ? "image" : p.alt)](\(p.dest))")) }
        }
    }
}

/// The file of a path the person asked to open: a picture, else its card, fetched and opened at once.
struct PathFile: View {
    let ref: PictureRef
    var body: some View {
        if kindByExt(ref.path) == .image { Picture(ref: ref).frame(maxWidth: .infinity).clipShape(Notched()) } else { ShownFile(ref: ref, now: true) }
    }
}

/// Every picture of the phone opens here, full screen: pinch and double tap zoom, a drag pans
/// a zoomed one, a swipe goes to its message's next, a swipe down closes.
struct PictureViewer: View {
    let refs: [PictureRef]
    @State var page: Int
    @Environment(\.dismiss) private var dismiss
    @State private var zoomed = false
    @State private var drop: CGFloat = 0
    /// How far the finger had gone as the picture was taken hold of: it moves from there, not at once by that much.
    @State private var took: CGFloat?

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(1 - min(abs(drop) / 500, 0.7)).ignoresSafeArea()
            TabView(selection: $page) {
                ForEach(Array(refs.enumerated()), id: \.offset) { i, r in
                    ZoomedPicture(ref: r, zoomed: $zoomed).tag(i).ignoresSafeArea()
                }
            }
            .tabViewStyle(.page(indexDisplayMode: refs.count > 1 ? .always : .never))
            .ignoresSafeArea()
            .offset(y: drop)
            .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { v in
                if zoomed { return }
                if took == nil, abs(v.translation.height) > abs(v.translation.width) { took = v.translation.height }
                if let took { drop = v.translation.height - took }
            }.onEnded { v in
                // Where the throw would carry it, so a flick closes it and one back keeps it.
                let end = drop + v.predictedEndTranslation.height - v.translation.height
                if took != nil, abs(end) > 200, end * drop > 0 { dismiss() } else { moving { drop = 0 } }
                took = nil
            })
            GlassButton(symbol: "xmark", label: "Close") { dismiss() }
                .padding(.leading, 16).padding(.top, 8)
                .opacity(drop == 0 ? 1 : 0)
            ShareCopy { await Pictures.shared.load(refs[page]).url }
                .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 16).padding(.top, 8)
                .opacity(drop == 0 ? 1 : 0)
            if refs.count > 1 {
                Text("\(page + 1) of \(refs.count)").font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.fg)
                    .padding(.horizontal, 12).frame(minHeight: Tall.control)
                    .glassEffect(.regular, in: Capsule())
                    .frame(maxWidth: .infinity).padding(.top, 8).allowsHitTesting(false)
            }
        }
        .statusBarHidden()
        .accessibilityAction(.escape) { dismiss() }
    }
}

/// One picture in the viewer, in a scroll view that zooms up to its pixels at 8 to a point.
struct ZoomedPicture: View {
    let ref: PictureRef
    @Binding var zoomed: Bool
    @State private var state = PictureState.loading

    var body: some View {
        Group {
            switch state {
            case let .image(p): Zoom(picture: p, zoomed: $zoomed)
            case .loading: ProgressView().tint(.white)
            default: Text(state.why ?? "").font(Face.line).foregroundStyle(.white.opacity(0.8)).padding()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: ref.id) { state = await Pictures.shared.load(ref) }
        .accessibilityLabel(ref.alt.isEmpty ? "Picture" : ref.alt)
    }
}

private struct Zoom: UIViewRepresentable {
    let picture: Pictured
    @Binding var zoomed: Bool

    func makeCoordinator() -> Coordinator { Coordinator(zoomed: $zoomed) }

    func makeUIView(context: Context) -> UIScrollView {
        let s = UIScrollView()
        s.delegate = context.coordinator
        s.minimumZoomScale = 1
        s.maximumZoomScale = max(8, max(picture.image.size.width, picture.image.size.height) / 200)
        s.showsVerticalScrollIndicator = false
        s.showsHorizontalScrollIndicator = false
        s.contentInsetAdjustmentBehavior = .never
        s.backgroundColor = .clear
        let v = UIImageView(image: picture.image)
        v.contentMode = .scaleAspectFit
        v.isUserInteractionEnabled = true
        s.addSubview(v)
        context.coordinator.view = v
        // What is clear shows the app's paper, as on the Mac: black ink on the viewer's black is nothing.
        if ![.none, .noneSkipLast, .noneSkipFirst].contains(picture.image.cgImage?.alphaInfo ?? .none) { v.backgroundColor = UIColor(Ink.body) }
        if picture.moves {
            CGAnimateImageAtURLWithBlock(picture.url as CFURL, nil) { [weak v] _, frame, stop in
                MainActor.assumeIsolated { if let v { v.image = UIImage(cgImage: frame) } else { stop.pointee = true } }
            }
        }
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.twice(_:)))
        tap.numberOfTapsRequired = 2
        s.addGestureRecognizer(tap)
        return s
    }

    func updateUIView(_ s: UIScrollView, context: Context) {
        DispatchQueue.main.async { if s.zoomScale == 1 { context.coordinator.view?.frame = s.bounds } }
    }

    @MainActor final class Coordinator: NSObject, UIScrollViewDelegate {
        var zoomed: Binding<Bool>
        weak var view: UIImageView?
        init(zoomed: Binding<Bool>) { self.zoomed = zoomed }
        func viewForZooming(in s: UIScrollView) -> UIView? { view }
        func scrollViewDidZoom(_ s: UIScrollView) {
            let z = s.zoomScale > 1.01
            if zoomed.wrappedValue != z { zoomed.wrappedValue = z }
        }
        @objc func twice(_ g: UITapGestureRecognizer) {
            guard let s = g.view as? UIScrollView else { return }
            if s.zoomScale > 1.01 { s.setZoomScale(1, animated: true); return }
            let p = g.location(in: view)
            let w = s.bounds.width / 3, h = s.bounds.height / 3
            s.zoom(to: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h), animated: true)
        }
    }
}
