import SwiftUI

// The motion system: two springs without bounce, one for what opens and one for all that makes room, so that what
// moves together moves in step, and stepped beats for frequent acts (kit/motion.blood), struck only for what the person sees.

enum Motion {
    /// What the person opened fades in where it opens.
    static let fade = Animation.spring(duration: 0.2, bounce: 0)
    /// What makes room, what the room moves and the scroll that follows it. Longer than the Mac's `ROOM`: a
    /// finger's rows are taller, so there is further to go.
    static let room = Animation.spring(duration: 0.3, bounce: 0)
    /// One step of a beat (the step counts are generated in Tokens.swift from kit/motion.blood).
    static let step: Duration = .milliseconds(stepMs)
}

/// A beat: when `value` changes, `content` is drawn at steps 0..<`steps` (a step every `stepMs`) with
/// what was there before, then settles (`nil`). Striking it again starts over. Reduce Motion shows
/// the end at once.
struct Stepped<Value: Equatable, Content: View>: View {
    var value: Value
    var steps: Int
    @ViewBuilder var content: (_ step: Int?, _ before: Value?) -> Content
    @State private var step: Int?
    @State private var before: Value?
    @State private var strikes = 0
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        content(step, before)
            .onChange(of: value) { old, _ in
                guard !still else { return }
                before = old
                strikes += 1
            }
            .task(id: strikes) {
                guard strikes > 0 else { return }
                for k in 0..<steps {
                    step = k
                    try? await Task.sleep(for: Motion.step)
                    if Task.isCancelled { return }
                }
                step = nil
                before = nil
            }
    }
}

/// `act`, its changes moving unless Reduce Motion is on: SwiftUI holds `withAnimation` back for nobody.
@MainActor func moving(_ a: Animation = Motion.room, _ act: () -> Void) { withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : a, act) }

/// How far a morph is at step `k`: a quarter, a half, three quarters.
func morphAt(_ k: Int) -> Double { Double(k + 1) / Double(Motion.morphSteps + 1) }

/// Numbers that are new rise into place through a clip, 9 points to 0 in three steps.
struct Roll<Value: Equatable, Content: View>: View {
    var value: Value
    @ViewBuilder var content: Content
    var body: some View {
        Stepped(value: value, steps: Motion.rollSteps) { step, _ in
            content.offset(y: step.map { CGFloat(9 - 3 * ($0 + 1)) } ?? 0).clipped()
        }
    }
}

struct FadeIn: ViewModifier {
    let on: Bool
    @State private var shown = false
    func body(content: Content) -> some View {
        content.opacity(!on || shown ? 1 : 0).onAppear { if on { withAnimation(Motion.fade) { shown = true } } }
    }
}

/// All over the foot of a view, whose height moves while it opens and closes.
private struct Cut: Shape {
    func path(in r: CGRect) -> Path { Path(CGRect(x: r.minX - 1000, y: r.minY - 1000, width: r.width + 2000, height: r.height + 1000)) }
}

extension EnvironmentValues {
    /// Said before something of a transcript opens under a tap: its line stays where the finger is, so the
    /// transcript stops following its end.
    @Entry var stay: @MainActor () -> Void = {}
}

extension View {
    /// What the person opened fades in where it opens; what goes, goes at once.
    func appear() -> some View { transition(.asymmetric(insertion: .opacity.animation(Motion.fade), removal: .identity)) }
    /// A block of a reply that came just now (`on`) fades in by itself, whatever its parent does, so a
    /// reply's blocks come a step apart and one inside another fades once.
    func appear(_ on: Bool) -> some View { modifier(FadeIn(on: on)) }
    /// A message that lands rises 12 points into its place.
    @MainActor func land() -> some View { transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: UIAccessibility.isReduceMotionEnabled ? 0 : 12)).animation(Motion.room), removal: .identity)) }
    /// Around a line and what it opens (`.transition(.opacity)` on that): cut at its foot on the way there and
    /// back, so the rows under it are never written over.
    func opens() -> some View { clipShape(Cut()) }
}

/// The first launch's set piece, once per install: the screen prints top to bottom through a
/// dithered curtain, the sun rises and the title sets in. A tap ends it; nothing waits for it.
struct Hello: View {
    var done: () -> Void
    @State private var k = 0
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let p = Double(k) / Double(Motion.helloSteps)
        ZStack {
            Curtain(front: p, ink: Ink.surface).ignoresSafeArea()
            VStack(spacing: 14) {
                Sunrise(rise: min(1, max(0, (p - 0.3) / 0.5))).frame(width: 240, height: 84)
                Text("Final").font(Face.pixelTitle).foregroundStyle(Ink.fg)
                    .mask(alignment: .leading) { GeometryReader { g in Rectangle().frame(width: g.size.width * min(1, max(0, (p - 0.55) / 0.35))) } }
            }
            .opacity(p < 0.95 ? 1 : 0)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: finish)
        .accessibilityHidden(true)
        .task {
            if still { finish(); return }
            for i in 1...Motion.helloSteps {
                try? await Task.sleep(for: Motion.step)
                k = i
            }
            finish()
        }
    }

    private func finish() {
        UserDefaults.standard.set(true, forKey: "seen.hello")
        done()
    }
}
