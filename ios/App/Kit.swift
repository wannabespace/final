import SwiftUI

// Final's component kit (kit/) on the pixel primitives: each component's surface is written
// once here, so a view composes components and never assembles a control's style inline.

/// What of a control answers a finger: `Space.row` each way at least, however small it is drawn.
struct Finger: Shape {
    func path(in r: CGRect) -> Path { Path(r.insetBy(dx: min(0, (r.width - Space.row) / 2), dy: min(0, (r.height - Space.row) / 2))) }
}

/// What floats over the transcript on glass and holds controls: the composer and the lists over it. Its
/// corner is the send button's own, drawn `Space.inset` further out, so the two curves run side by side.
let floating = RoundedRectangle(cornerRadius: Tall.small / 2 + Space.inset, style: .continuous)

enum ButtonKind { case primary, outline, ghost, destructive }

/// Every button. Pressed, its label drops one point into the shadow (the pixel press: no scale),
/// and the fill answers at once; disabled is half there.
struct FinalButtonStyle: ButtonStyle {
    var kind: ButtonKind = .outline
    var small = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.dynamicTypeSize) private var size

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .font(small ? Face.secondary.weight(.medium) : Face.line.weight(.medium))
            .foregroundStyle(kind == .primary ? Ink.buttonFg : kind == .destructive ? Ink.destructive : Ink.fg)
            // The largest sizes leave a line no room for whose account it is.
            .lineLimit(size.isAccessibilitySize ? 3 : 1).multilineTextAlignment(.leading)
            .offset(y: pressed ? 1 : 0)
            .padding(.horizontal, small ? 10 : 14)
            .frame(minHeight: small ? Tall.small : Tall.control)
            .background {
                switch kind {
                case .primary: Notched().fill(pressed ? Ink.buttonPress : Ink.button)
                case .ghost: Rectangle().fill(pressed ? Ink.pressed : Color.clear)
                case .outline, .destructive:
                    Rectangle().fill(pressed ? Ink.pressed : Color.clear)
                        .overlay(Rectangle().strokeBorder(kind == .destructive ? Ink.destructive : Ink.hairlineHover, lineWidth: CELL))
                }
            }
            .contentShape(Finger())
            .opacity(enabled ? 1 : 0.5)
            .animation(nil, value: pressed)
    }
}

extension ButtonStyle where Self == FinalButtonStyle {
    static func final(_ kind: ButtonKind = .outline, small: Bool = false) -> FinalButtonStyle { FinalButtonStyle(kind: kind, small: small) }
}

/// A square icon button with Final's bitmap mark; it tells a screen reader its name.
struct IconButton: View {
    var symbol: String
    var label: String
    var action: () -> Void
    var body: some View {
        Button(action: action) { Mark(symbol: symbol, side: 20) }
            .buttonStyle(.final(.ghost, small: true))
            .accessibilityLabel(label)
    }
}

/// A row's words with its buttons beside them, or on a line of their own under them where the person's
/// text size leaves the words no room (`Beside` in Android's Kit).
struct Beside<Words: View, Acts: View>: View {
    @ViewBuilder var words: Words
    @ViewBuilder var acts: Acts
    /// The least the words are given beside the buttons, growing with the text.
    @ScaledMetric(relativeTo: .footnote) private var least: CGFloat = 140
    var body: some View {
        let said = HStack(spacing: 8) { words }.frame(idealWidth: least, maxWidth: .infinity, alignment: .leading)
        let row = HStack(spacing: 8) { acts }.fixedSize()
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) { said; row }
            VStack(alignment: .leading, spacing: 4) { said; row }.padding(.vertical, 4)
        }
    }
}

/// Buttons in lines, one that does not fit starting the next (Compose's FlowRow).
struct Wrap: Layout {
    private let gap: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let all = placed(subviews, proposal.width ?? .infinity)
        return CGSize(width: all.map(\.maxX).max() ?? 0, height: all.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, r) in zip(subviews, placed(subviews, b.width)) { v.place(at: CGPoint(x: b.minX + r.minX, y: b.minY + r.minY), proposal: ProposedViewSize(r.size)) }
    }

    /// Where each goes in `width`, a line's all on its centre.
    private func placed(_ views: Subviews, _ width: CGFloat) -> [CGRect] {
        var out: [CGRect] = [], first = 0, x: CGFloat = 0, y: CGFloat = 0
        func end() {
            let tall = out[first...].map(\.height).max() ?? 0
            for i in first..<out.count { out[i].origin.y = y + (tall - out[i].height) / 2 }
            (first, x, y) = (out.count, 0, y + tall + gap)
        }
        for v in views {
            var s = v.sizeThatFits(.unspecified)
            if s.width > width { s = v.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0, x + s.width > width { end() }
            out.append(CGRect(origin: CGPoint(x: x, y: y), size: s))
            x += s.width + gap
        }
        end()
        return out
    }
}

/// A level 3 box: square, a one-cell hairline (tool cards, code, alerts).
struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .background(Ink.input)
            .overlay(Rectangle().strokeBorder(Ink.hairline, lineWidth: CELL))
    }
}

enum AlertKind { case destructive, info }

/// Every failure surface (rule 11): help, not an alarm. Its mark beside the plain cause, what to
/// do in prose under it, the raw text (an error's own output, a command) in the mono face folding
/// past 8 lines, and real buttons for what may help.
struct AlertCard<Actions: View>: View {
    var kind: AlertKind = .destructive
    var title: String
    /// Prose: what it means and what to do, in the text face.
    var detail: String = ""
    /// What a program said or what to run, as it is: the only part in the mono face.
    var raw: String = ""
    @ViewBuilder var actions: Actions
    @State private var all = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if kind == .destructive { FailedMark() } else {
                        Image(systemName: "info.circle").font(.system(size: 14)).foregroundStyle(Ink.muted)
                    }
                    Text(title).font(Face.line.weight(.medium)).foregroundStyle(Ink.fg).textSelection(.enabled)
                }
                if !detail.isEmpty {
                    Text(detail).font(Face.line).foregroundStyle(Ink.muted).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !raw.isEmpty {
                    let lines = raw.components(separatedBy: "\n")
                    Text(all || lines.count <= 8 ? raw : lines.prefix(6).joined(separator: "\n"))
                        .font(Face.command).foregroundStyle(Ink.muted).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    if lines.count > 8 && !all {
                        Button("Show all \(lines.count) lines") { all = true }.buttonStyle(.final(.ghost, small: true))
                    }
                }
                if Actions.self != EmptyView.self { Wrap { actions } }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
    }
}

extension AlertCard where Actions == EmptyView {
    init(kind: AlertKind = .destructive, title: String, detail: String = "", raw: String = "") { self.init(kind: kind, title: title, detail: detail, raw: raw) { EmptyView() } }
}

/// What is on its way (the kit's suspense fallback): nothing for a moment, then the spinner and
/// words that only say something is coming; at once with `wait` false.
struct Pending: View {
    var text: String
    var wait = true
    @State private var shown = false
    var body: some View {
        HStack(spacing: 8) {
            if shown {
                Spinner()
                Text(text).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1)
            }
        }
        .task {
            if wait { try? await Task.sleep(for: .milliseconds(400)) }
            shown = true
        }
        .accessibilityElement(children: .combine)
    }
}

/// The failed mark: a shape of its own, never only a color.
struct FailedMark: View {
    var body: some View { BitmapView(bits: Glyph.failed, ink: Ink.destructive).accessibilityLabel("Failed") }
}

/// The unread dot, in `done`.
struct DoneDot: View {
    var body: some View { BitmapView(bits: Glyph.dot, ink: Ink.done, scale: 2).accessibilityLabel("Finished") }
}

/// Every list's quiet section label ("CHATS", "ARCHIVED", a list's group): uppercase muted, with
/// a dithered rule thinning out to the row's end.
struct SectionLabel: View {
    var text: String
    var symbol: String? = nil
    var rule = true
    var body: some View {
        HStack(spacing: 8) {
            if let symbol { Mark(symbol: symbol, ink: Ink.muted) }
            Text(text.uppercased()).font(Face.micro).foregroundStyle(Ink.muted).kerning(0.4).fixedSize()
            if rule { DitherRule() }
        }
        .accessibilityAddTraits(.isHeader)
        .accessibilityLabel(text)
    }
}

/// A dotted rule, with or without a leading label ("Worked for 2m 14s").
struct Separator: View {
    var label: String? = nil
    var body: some View {
        HStack(spacing: 8) {
            if let label { Text(label).font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.muted).fixedSize() }
            Canvas { ctx, size in ctx.fill(Dither.path(CGRect(x: 0, y: 0, width: size.width, height: CELL), cell: CELL) { _, _ in 0.5 }, with: .color(Ink.hairlineHover)) }
                .frame(height: CELL)
        }
    }
}

/// A list's row (a list in a sheet, the machine list): an optional muted glyph, the name, a muted
/// detail where it says something the name does not, and at its end a value, a chevron or the
/// check of what is chosen. Picked rows lie on the grain checkerboard.
struct Row<Trailing: View>: View {
    var symbol: String? = nil
    var title: String
    var detail: String = ""
    var picked = false
    /// The detail is a warning (a machine nearly full): it reads in the destructive ink.
    var warn = false
    /// The detail is too long to stand beside the name: it goes under it.
    var under = false
    @ViewBuilder var trailing: Trailing
    @Environment(\.isEnabled) private var enabled
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let under = !detail.isEmpty && (under || size.isAccessibilitySize)
        HStack(spacing: 10) {
            if let symbol { Mark(symbol: symbol, ink: Ink.muted, side: 20) }
            let name = Text(title).font(Face.row).foregroundStyle(enabled ? Ink.fg : Ink.muted).lineLimit(size.isAccessibilitySize ? 2 : 1)
            let more = Text(detail).font(Face.secondary).foregroundStyle(warn ? Ink.destructive : Ink.muted)
            if under { VStack(alignment: .leading, spacing: 2) { name; more.lineLimit(size.isAccessibilitySize ? 3 : 2) } } else {
                name.layoutPriority(1)
                if !detail.isEmpty { more.lineLimit(1).truncationMode(.middle) }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 12).padding(.vertical, under ? 6 : 0)
        .frame(minHeight: Space.row)
        .background { if picked { Picked() } }
        .contentShape(Rectangle())
    }
}

extension Row where Trailing == EmptyView {
    init(symbol: String? = nil, title: String, detail: String = "") {
        self.init(symbol: symbol, title: title, detail: detail) { EmptyView() }
    }
}

extension View {
    /// A sheet's page: on paper in a navigation stack of its own, its title inline, Done to
    /// close it.
    func sheetPage(_ title: String, detents: Set<PresentationDetent> = [.medium, .large], done: @escaping () -> Void) -> some View {
        NavigationStack {
            background(Ink.body)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: done) } }
        }
        .presentationDetents(detents)
    }
}

/// A word that is also a control and reads as text at rest: the meter, the place.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 4).frame(minHeight: Tall.small)
            .background(configuration.isPressed ? Ink.pressed : Color.clear)
            .contentShape(Finger())
    }
}

/// A toolbar chip over the composer: a mark, a word, the pop-up chevron; notched.
struct Chip: View {
    var symbol: String
    var label: String
    var body: some View {
        HStack(spacing: 6) {
            Mark(symbol: symbol, ink: Ink.muted, side: 14)
            Text(label).font(Face.secondary.weight(.medium)).foregroundStyle(Ink.muted).lineLimit(1)
            Mark(symbol: "chevron.up.chevron.down", ink: Ink.muted)
        }
        .padding(.horizontal, 8)
        .frame(minHeight: Tall.small)
    }
}

struct ChipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed ? 1 : 0)
            .background(Notched().fill(configuration.isPressed ? Ink.pressed : Color.clear))
            .contentShape(Finger())
    }
}

/// A round button on glass over what is shown full screen: Close, Share.
struct GlassButton: View {
    var symbol: String
    var label: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.fg).frame(width: Tall.control, height: Tall.control)
        }
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel(label)
    }
}

/// A pressed row fills with `selected` at once; rows are notched into the paper under them.
struct RowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Notched().fill(configuration.isPressed ? Ink.pressed : Color.clear))
            .contentShape(Rectangle())
    }
}

struct PressDown: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.offset(y: configuration.isPressed ? 1 : 0) }
}

/// A copy button that answers with a check where the tap was, held for a moment.
struct CopyButton: View {
    var text: String
    var label = "Copy"
    @State private var copied = false
    var body: some View {
        Button {
            UIPasteboard.general.string = text
            copied = true
            Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
        } label: {
            Group {
                if copied { Mark(symbol: "checkmark", ink: Ink.fg) } else { Image(systemName: "doc.on.doc").font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.muted) }
            }
            .frame(width: Tall.small, height: Tall.small)
        }
        .buttonStyle(ChipStyle())
        .accessibilityLabel(copied ? "Copied" : label)
        .sensoryFeedback(.success, trigger: copied) { _, now in now }
    }
}
