import SwiftUI

// Final's component kit (kit.blood) on the pixel primitives: each component's surface is written
// once here, so a view composes components and never assembles a control's style inline.

enum ButtonKind { case primary, outline, ghost, destructive }

/// Every button. Pressed, its label drops one point into the shadow (the pixel press: no scale),
/// and the fill answers at once; disabled is half there.
struct FinalButtonStyle: ButtonStyle {
    var kind: ButtonKind = .outline
    var small = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .font(small ? Face.secondary.weight(.medium) : Face.line.weight(.medium))
            .foregroundStyle(kind == .primary ? Ink.buttonFg : kind == .destructive ? Ink.destructive : Ink.fg)
            .lineLimit(1)
            .offset(y: pressed ? 1 : 0)
            .padding(.horizontal, small ? 10 : 14)
            .frame(minHeight: small ? 32 : 40)
            .background {
                switch kind {
                case .primary: Notched().fill(pressed ? Ink.buttonPress : Ink.button)
                case .ghost: Rectangle().fill(pressed ? Ink.pressed : Color.clear)
                case .outline, .destructive:
                    Rectangle().fill(pressed ? Ink.pressed : Color.clear)
                        .overlay(Rectangle().strokeBorder(kind == .destructive ? Ink.destructive : Ink.hairlineHover, lineWidth: CELL))
                }
            }
            .contentShape(Rectangle())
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
    var ink: Color = Ink.muted
    var action: () -> Void
    var body: some View {
        Button(action: action) { Mark(symbol: symbol, ink: ink, side: 20) }
            .buttonStyle(.final(.ghost, small: true))
            .accessibilityLabel(label)
    }
}

/// A level 3 box: square, a one-cell hairline (tool cards, code, alerts).
struct Card<Content: View>: View {
    var fill: Color = Ink.input
    @ViewBuilder var content: Content
    var body: some View {
        content
            .background(fill)
            .overlay(Rectangle().strokeBorder(Ink.hairline, lineWidth: CELL))
    }
}

/// A box of chrome that stays put: notched, a one-cell hairline, the dithered shadow under it.
struct Chrome<Content: View>: View {
    var fill: Color = Ink.input
    var shadow = true
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) {
            content
                .background(Notched().fill(fill))
                .overlay(Notched().strokeBorder(Ink.hairline, lineWidth: CELL))
            if shadow { DitherShadow() }
        }
    }
}

enum AlertKind { case destructive, info }

/// Every failure surface (rule 11): help, not an alarm. Its mark beside the plain cause, the raw
/// text under it folding past 8 lines, and real buttons for what may help.
struct AlertCard<Actions: View>: View {
    var kind: AlertKind = .destructive
    var title: String
    var detail: String = ""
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
                    let lines = detail.components(separatedBy: "\n")
                    Text(all || lines.count <= 8 ? detail : lines.prefix(6).joined(separator: "\n"))
                        .font(Face.command).foregroundStyle(Ink.muted).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    if lines.count > 8 && !all {
                        Button("Show all \(lines.count) lines") { all = true }.buttonStyle(.final(.ghost, small: true))
                    }
                }
                HStack(spacing: 8) { actions }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
    }
}

extension AlertCard where Actions == EmptyView {
    init(kind: AlertKind = .destructive, title: String, detail: String = "") { self.init(kind: kind, title: title, detail: detail) { EmptyView() } }
}

/// The failed mark: a shape of its own, never only a color.
struct FailedMark: View {
    var scale: CGFloat = 1
    var body: some View { BitmapView(bits: Glyph.failed, ink: Ink.destructive, scale: scale).accessibilityLabel("Failed") }
}

/// The unread dot, in `done`.
struct DoneDot: View {
    var body: some View { BitmapView(bits: Glyph.dot, ink: Ink.done, scale: 2).accessibilityLabel("Finished") }
}

/// A raw bitmap at `scale` points a cell.
struct BitmapView: View {
    var bits: String
    var ink: Color
    var scale: CGFloat = 1
    var level: Double = 1
    var body: some View {
        let (c, r) = Glyph.size(bits)
        Canvas { ctx, _ in
            var p = Path()
            for y in 0..<r { for x in 0..<c where Glyph.lit(bits, x, y) && Dither.on(level, x, y) { p.addRect(CGRect(x: CGFloat(x) * scale, y: CGFloat(y) * scale, width: scale, height: scale)) } }
            ctx.fill(p, with: .color(ink))
        }
        .frame(width: CGFloat(c) * scale, height: CGFloat(r) * scale)
    }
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

/// A square field that narrows a list.
struct SearchField: View {
    var placeholder: String
    @Binding var text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .medium)).foregroundStyle(Ink.muted).accessibilityHidden(true)
            TextField(placeholder, text: $text, prompt: Text(placeholder).foregroundStyle(Ink.muted))
                .font(Face.row).foregroundStyle(Ink.fg)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(.search)
            if !text.isEmpty {
                Button { text = "" } label: { Mark(symbol: "xmark", ink: Ink.muted, side: 24) }
                    .buttonStyle(.plain).accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(Ink.input)
        .overlay(Rectangle().strokeBorder(Ink.hairline, lineWidth: CELL))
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
    var dim = false
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 10) {
            if let symbol { Mark(symbol: symbol, ink: Ink.muted, side: 20) }
            Text(title).font(Face.row).foregroundStyle(Ink.fg).lineLimit(1).layoutPriority(1)
            if !detail.isEmpty { Text(detail).font(Face.secondary).foregroundStyle(Ink.muted).lineLimit(1).truncationMode(.middle) }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 12)
        .frame(minHeight: Space.row)
        .background { if picked { Picked() } }
        .opacity(dim ? 0.5 : 1)
        .contentShape(Rectangle())
    }
}

extension Row where Trailing == EmptyView {
    init(symbol: String? = nil, title: String, detail: String = "", picked: Bool = false, dim: Bool = false) {
        self.init(symbol: symbol, title: title, detail: detail, picked: picked, dim: dim) { EmptyView() }
    }
}

/// A word that is also a control and reads as text at rest: the meter, the place.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 4).padding(.vertical, 2)
            .background(configuration.isPressed ? Ink.pressed : Color.clear)
            .contentShape(Rectangle())
    }
}

/// A toolbar chip over the composer: a mark, a word, the pop-up chevron; notched.
struct Chip: View {
    var symbol: String
    var label: String
    var chevron = true
    var body: some View {
        HStack(spacing: 6) {
            Mark(symbol: symbol, ink: Ink.muted, side: 14)
            Text(label).font(Face.secondary.weight(.medium)).foregroundStyle(Ink.muted).lineLimit(1)
            if chevron { Mark(symbol: "chevron.up.chevron.down", ink: Ink.muted) }
        }
        .padding(.horizontal, 8)
        .frame(height: 32)
        .contentShape(Rectangle())
    }
}

struct ChipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed ? 1 : 0)
            .background(Notched().fill(configuration.isPressed ? Ink.pressed : Color.clear))
    }
}
