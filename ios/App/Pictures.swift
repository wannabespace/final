import SwiftUI
import UIKit
import CryptoKit
import FinalKit

/// A picture to show: a file on this phone (machine nil), or one on a machine, read over its
/// connection's second channel with Script.picture.
struct PictureRef: Hashable, Identifiable {
    var machine: Machine?
    var path: String
    var alt = ""
    var id: String { (machine?.id ?? "") + "\u{0}" + path }
    static func == (a: PictureRef, b: PictureRef) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// What a picture is while it comes: coming, here, or why not, in the words the Mac uses.
enum PictureState {
    case loading, image(UIImage), gone, big(Int), failed(String)
    var why: String? {
        switch self {
        case .gone: "Not there any more"
        case let .big(n): "Too large to show here (\(sizeWords(n)))"
        case let .failed(w): w
        default: nil
        }
    }
}

/// Fetches pictures once and keeps them: in memory while the app runs (the 48 used last), on
/// disk across launches (under `picturesKept` together, the oldest going, as the Mac keeps its
/// copies).
@MainActor final class Pictures {
    static let shared = Pictures()
    private var held = Recent<UIImage>(most: 48)

    func load(_ r: PictureRef) async -> PictureState {
        if let i = held.get(r.id) { return .image(i) }
        if r.machine == nil || FileManager.default.fileExists(atPath: r.path) {
            guard let i = UIImage(contentsOfFile: r.path) else { return .gone }
            held.put(r.id, i)
            return .image(i)
        }
        let cache = Kept.images.appendingPathComponent(SHA256.hash(data: Data(r.id.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() + ".img")
        if let i = UIImage(contentsOfFile: cache.path) {
            // Used again: it is the newest, so it goes last.
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: cache.path)
            held.put(r.id, i)
            return .image(i)
        }
        guard let m = r.machine else { return .gone }
        let out: String
        do { out = try await m.run(Script.picture, [r.path, "\(pictureMost)"]) } catch { return .failed(trouble(String(describing: error), m.name)) }
        switch readFetch(out) {
        case .gone: return .gone
        case let .dir(n): return .failed(shownDetail(.folder, bytes: 0, items: n))
        case .head: return .failed("It is not a picture this iPhone can show.")
        case let .big(n): return .big(n)
        case let .failed(w): return .failed(w)
        case let .bytes(d):
            guard let i = UIImage(data: d) else { return .failed("It is not a picture this iPhone can show.") }
            try? d.write(to: cache)
            let dir = Kept.images
            Task.detached(priority: .background) { prunePictures(dir) }
            held.put(r.id, i)
            return .image(i)
        }
    }
}

extension EnvironmentValues {
    /// The reply's pictures, so the viewer swipes between them, for its Markdown's image blocks.
    @Entry var pictures: [PictureRef] = []
    /// The machine and folder a reply's picture paths are read from.
    @Entry var pictureBase: (machine: Machine?, cwd: String)? = nil
}

/// One picture, wherever it is: drawn as it fits (fill for a thumbnail), a dither while it comes,
/// why not when it cannot be; a tap opens the viewer on it among its message's pictures.
struct Picture: View {
    let ref: PictureRef
    var all: [PictureRef] = []
    var fill = false
    @State private var state = PictureState.loading
    @State private var open = false

    var body: some View {
        ZStack {
            switch state {
            case let .image(i):
                Image(uiImage: i).resizable().aspectRatio(contentMode: fill ? .fill : .fit)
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
        .onTapGesture { if case .image = state { open = true } }
        .task(id: ref.id) { state = await Pictures.shared.load(ref) }
        #if DEBUG
        .onChange(of: Debug.Inject.shared.count) {
            // `openpicture <alt>`: as a tap on the picture of that alt text.
            if Debug.Inject.shared.line == "openpicture " + ref.alt, case .image = state { open = true }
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
}

/// A reply's image block: one picture as wide as fits up to PICTURE_H tall, several side by side
/// PICTURES_H tall, as shown.blood draws them; a picture that names no file reads as its link.
struct PictureBlock: View {
    var pics: [Pic]
    @Environment(\.pictures) private var set
    @Environment(\.pictureBase) private var base

    var body: some View {
        let named = pics.compactMap { p -> PictureRef? in
            let at = pictureAt(p.dest, cwd: base?.cwd ?? "")
            return at.isEmpty ? nil : PictureRef(machine: base?.machine, path: at, alt: p.alt)
        }
        // A picture as itself (or one whose name says nothing, read as one as before); any other
        // file by its kind (Shown.swift).
        let refs = named.filter { kindByExt($0.path).map { $0 == .image } ?? true }
        let files = named.filter { !(kindByExt($0.path).map { $0 == .image } ?? true) }
        let all = set.isEmpty ? refs : set.filter { kindByExt($0.path).map { $0 == .image } ?? true }
        if refs.count == 1 {
            Picture(ref: refs[0], all: all).frame(maxWidth: .infinity, maxHeight: 400, alignment: .leading).clipShape(Notched())
        } else if !refs.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(refs) { r in Picture(ref: r, all: all).frame(height: 200).frame(minWidth: 120, maxWidth: 320).clipShape(Notched()) }
                }
            }
        }
        ForEach(files) { r in ShownFile(ref: r, kind: kindByExt(r.path) ?? .other) }
        ForEach(pics.filter { pictureAt($0.dest, cwd: base?.cwd ?? "").isEmpty }, id: \.self) { p in
            if let l = localAddress(p.dest) { LocalChip(address: l) } else { Text(inline("[\(p.alt.isEmpty ? "image" : p.alt)](\(p.dest))")) }
        }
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
                if !zoomed && abs(v.translation.height) > abs(v.translation.width) { drop = v.translation.height }
            }.onEnded { _ in
                if abs(drop) > 120 { dismiss() } else { withAnimation(Motion.room) { drop = 0 } }
            })
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.fg).frame(width: 44, height: 44)
            }
            .glassEffect(.regular.interactive(), in: Circle())
            .padding(.leading, 16).padding(.top, 8)
            .opacity(drop == 0 ? 1 : 0)
            .accessibilityLabel("Close")
            if refs.count > 1 {
                Text("\(page + 1) of \(refs.count)").font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.fg)
                    .padding(.horizontal, 12).frame(height: 32)
                    .glassEffect(.regular, in: Capsule())
                    .frame(maxWidth: .infinity).padding(.top, 14).allowsHitTesting(false)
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
            case let .image(i): Zoom(image: i, zoomed: $zoomed)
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
    let image: UIImage
    @Binding var zoomed: Bool

    func makeCoordinator() -> Coordinator { Coordinator(zoomed: $zoomed) }

    func makeUIView(context: Context) -> UIScrollView {
        let s = UIScrollView()
        s.delegate = context.coordinator
        s.minimumZoomScale = 1
        s.maximumZoomScale = max(8, max(image.size.width, image.size.height) / 200)
        s.showsVerticalScrollIndicator = false
        s.showsHorizontalScrollIndicator = false
        s.contentInsetAdjustmentBehavior = .never
        s.backgroundColor = .clear
        let v = UIImageView(image: image)
        v.contentMode = .scaleAspectFit
        v.isUserInteractionEnabled = true
        s.addSubview(v)
        context.coordinator.view = v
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
