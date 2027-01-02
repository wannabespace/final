import SwiftUI
import FinalKit

/// The asking card (kit/ask.blood's `ask_card`): the question a reply ends on with the answers it
/// offers, as one block at the reply's end that is plainly a control. Its head is the question;
/// under it a row each choice, led by its number's badge, a tap on which sends its words. Several
/// questions share one card, its last row saying the composer answers them all at once, a
/// page at a time, their pages stacked so it is as tall as the tallest and nothing round it moves
/// as they slide. Kept, it is drawn as live and takes nothing; settled, it is the record: every
/// question with its pick checked and the rest dimmed, no foot.
struct AskCard: View {
    var ask: Asking
    /// A choice taken: its place, of how many, and its question's.
    var picked: (_ index: Int, _ count: Int, _ question: Int) -> Void
    /// What a pick sends: one choice's words, or the several questions' one message.
    var send: (String) -> Void
    /// The person's own words: the keyboard to the composer.
    var other: () -> Void
    /// A field for the person's own words stands under the card: one question needs no row to it.
    var fielded = false
    @State private var at = 0
    @State private var picks: [String] = []
    /// A choice's key badge, square, growing with the text.
    @ScaledMetric(relativeTo: .body) private var key: CGFloat = 24
    @Environment(\.dynamicTypeSize) private var size

    private var live: Bool { ask.state == .live }
    private var settled: Bool { ask.state == .settled }
    private var n: Int { ask.pages.count }
    /// How far a page slides as it comes or goes (`ASK_SLIDE`), and the rows' inset in the card.
    private let slide: CGFloat = 28, pad: CGFloat = 12

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                if settled {
                    ForEach(0..<n, id: \.self) { k in page(k, asked: false).padding(.top, k > 0 ? 8 : 0) }
                } else {
                    if n > 1 { steps }
                    Stepped(value: at, steps: Motion.slideSteps) { step, before in
                        ZStack(alignment: .topLeading) {
                            ForEach(0..<n, id: \.self) { k in
                                let (x, shown) = place(k, step: step, before: before)
                                page(k, asked: k == at)
                                    .offset(x: x).opacity(shown)
                                    .allowsHitTesting(k == at).accessibilityHidden(k != at)
                            }
                        }
                    }
                    .clipped()
                    if n > 1 || !fielded { foot }
                }
            }
            .padding(4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        #if DEBUG
        // `askpick <choice>`: a tap on that choice of the page asked; `askback`: a tap on Back.
        .onChange(of: Debug.Inject.shared.count) {
            let l = Debug.Inject.shared.line
            if l == "askback", live, at > 0 { at -= 1 }
            if l.hasPrefix("askpick "), live, ask.pages[at].choices.contains(String(l.dropFirst(8))) { take(String(l.dropFirst(8))) }
        }
        #endif
    }

    /// The line over several questions: which is asked of how many, a bar each (done and asked
    /// in ink), and Back from the second on.
    private var steps: some View {
        let count = HStack(spacing: 10) {
            Text("Question \(at + 1) of \(n)").font(Face.secondary.monospacedDigit()).foregroundStyle(Ink.muted)
                .accessibilityLabel("Question \(at + 1) of \(n)")
            HStack(spacing: 3) {
                ForEach(0..<n, id: \.self) { k in Rectangle().fill(k <= at ? Ink.fg : Ink.hairlineHover).frame(width: 16, height: 2) }
            }
            .accessibilityHidden(true)
        }
        let back = Button { at -= 1 } label: {
            HStack(spacing: 4) { Mark(symbol: "chevron.left", ink: Ink.fg); Text("Back") }
        }
        .buttonStyle(.final(.ghost, small: true))
        .opacity(at > 0 ? 1 : 0).disabled(at == 0 || !live).accessibilityHidden(at == 0)
        return Group {
            if size.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) { count.frame(minHeight: Space.label); back.padding(.leading, -10) }
            } else {
                HStack(spacing: 8) { count; Spacer(minLength: 8); back }.frame(minHeight: Space.row)
            }
        }
        .padding(.leading, pad)
    }

    /// Page `k`: the question, then its choices, live on the page asked.
    private func page(_ k: Int, asked: Bool) -> some View {
        let p = ask.pages[k]
        // Till it settles, the pick shown is the person's own so far (Back shows it checked).
        let picked = settled ? p.picked : k < picks.count ? p.choices.firstIndex(of: picks[k]) : nil
        return VStack(alignment: .leading, spacing: 0) {
            Text(p.question).font(Face.sans(16, .semibold)).foregroundStyle(Ink.fg)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, pad).padding(.top, n > 1 && !settled ? 2 : 10).padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(p.choices.enumerated()), id: \.offset) { c, words in
                choice(c, words, of: p.choices.count, chosen: picked == c, asked: asked)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Choice `c` of `of`: its number in a key badge (a check once it was picked), its words in
    /// ink, wrapping. Live, a row that takes a tap; settled, the pick in ink and the rest dimmed.
    @ViewBuilder private func choice(_ c: Int, _ words: String, of: Int, chosen: Bool, asked: Bool) -> some View {
        let dim = settled && !chosen
        let row = HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(c + 1)").font(Face.micro.monospacedDigit()).foregroundStyle(Ink.muted).opacity(chosen ? 0 : 1)
                .frame(width: key, height: key)
                .overlay { if chosen { Mark(symbol: "checkmark", ink: Ink.fg, scale: max(2, (key / 12).rounded(.down))) } }
                .overlay { if !settled || chosen { Notched().strokeBorder(chosen ? Ink.fg : Ink.hairlineHover, lineWidth: CELL) } }
            Text(words).font(Face.reply).foregroundStyle(dim ? Ink.muted : Ink.fg)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, pad).padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: Space.row, alignment: .leading)
        .contentShape(Rectangle())
        let said = "\(c + 1) of \(of), \(words)\(chosen ? ", chosen" : "")"
        if settled {
            row.accessibilityElement(children: .ignore).accessibilityLabel(said)
        } else {
            Button { take(words) } label: { row }
                .buttonStyle(RowStyle())
                .disabled(!live || !asked)
                .accessibilityLabel(said)
                .accessibilityHint(n == 1 || at + 1 == n ? "Sends it as your answer" : "Picks it and shows the next question")
        }
    }

    /// The last row: the person's own words, in the composer; several questions' answers them all.
    private var foot: some View {
        let label = n > 1 ? "Type one answer to all" : "Type your own answer"
        return VStack(spacing: 0) {
            Rectangle().fill(Ink.hairline).frame(height: CELL).padding(.horizontal, pad).padding(.top, 4)
            Button(action: other) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: "pencil").font(Face.line).foregroundStyle(Ink.muted).frame(width: key)
                    Text(label).font(Face.line).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, pad).padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: Space.row, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowStyle())
            .disabled(!live)
            .accessibilityLabel("\(label), in the message field")
        }
    }

    /// A pick: one question's sends its words; one of several is kept and the next slides in, and
    /// the last sends them all as one message (`answersText`).
    private func take(_ words: String) {
        let choices = ask.pages[at].choices
        picked(choices.firstIndex(of: words) ?? 0, choices.count, at)
        if n == 1 { picks = [words]; send(words); return }
        if picks.count != n { picks = Array(repeating: "", count: n) }
        picks[at] = words
        if at + 1 < n { at += 1 } else { send(answersText(ask.several, picks)) }
    }

    /// Where page `k` stands while page `at` is asked, and how much of it shows (`ask_place`):
    /// the one asked in place, the rest hidden; while the beat plays, the one asked comes in from
    /// the side it goes and the one before leaves by the other, gone by half way, eased out.
    private func place(_ k: Int, step: Int?, before: Int?) -> (CGFloat, Double) {
        guard let step, let before else { return (0, k == at ? 1 : 0) }
        let left = 1 - Double(step) / Double(Motion.slideSteps), p = 1 - left * left
        let dir: CGFloat = before < at ? 1 : -1
        if k == at { return (dir * CGFloat(1 - p) * slide, p) }
        if k == before { return (-dir * CGFloat(p) * slide, max(0, 1 - 2 * p)) }
        return (0, 0)
    }
}

/// A subagent's question in the chat of the agent that started it (chat/subagent_questions.blood's
/// `kid_cards`): the same card, whose answer goes to the subagent, a field for the person's own words,
/// and once it settles who answered.
struct KidAskView: View {
    var ask: KidAsk
    var chat: Chat
    var project: Project
    /// Whether it says which subagent asks: several do.
    var named: Bool
    @State private var typed = ""
    @FocusState private var typing: Bool

    var body: some View {
        let live = project.takes(ask), title = project.chat(ask.kid)?.title ?? "", said = ask.answered(by: chat.bot)
        let words = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 8) {
            if named { Text(title).font(Face.secondary).foregroundStyle(Ink.muted) }
            AskCard(ask: ask.card(live: live), picked: project.answered, send: { project.send(ask.kid, text: $0) }, other: { typing = true }, fielded: true)
            if !said.isEmpty { Text(said).font(Face.secondary).foregroundStyle(Ink.muted) }
            // Words being written as the agent answered are kept, and go as an ordinary message.
            if live || !typed.isEmpty {
                HStack(spacing: 8) {
                    TextField("Or in your own words", text: $typed, axis: .vertical)
                        .font(Face.reply).focused($typing).padding(.horizontal, 12).padding(.vertical, 8).frame(minHeight: Tall.control)
                        .overlay { Notched().strokeBorder(Ink.hairlineHover, lineWidth: CELL) }
                        .accessibilityLabel("Answer \(title) in your own words")
                    if !words.isEmpty {
                        Button { project.send(ask.kid, text: words); typed = "" } label: {
                            // As tall as a line of the field, whose text is the larger.
                            ZStack { Text("M").font(Face.reply).padding(.vertical, 8).hidden(); Text("Send") }
                        }
                        .buttonStyle(.final(.outline)).fixedSize()
                    }
                }
            }
        }
    }
}
