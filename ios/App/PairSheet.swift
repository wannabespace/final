import SwiftUI
import FinalKit

/// A Mac's pairing code, scanned with the Camera: the six digits the Mac will show and Pair, which
/// knocks on the machine the code names (trusting only its key) and keeps what the Mac gave. Done
/// opens the machine added.
struct PairSheet: View {
    let link: PairLink
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var step: Step = .ask
    /// The machines kept before the knock, so Done knows which it added.
    @State private var before: [String] = []

    enum Step: Equatable { case ask, knocking, done(PairOutcome) }

    /// The six digits, of this phone's own key: the Mac shows the same for the knock it sees.
    private var digits: String {
        let parts = KeyStore.publicLine().split(separator: " ")
        return parts.count > 1 ? pairDigits(blob: String(parts[1]), id: link.id) : ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.item) {
            if case let .done(out) = step {
                Text(out.words).font(Face.row).foregroundStyle(Ink.fg)
            } else {
                Text("Pair with \(link.mac.isEmpty ? "your Mac" : link.mac) through \(link.host)? It adds the machines that Mac picks and trusts their keys.").font(Face.secondary).foregroundStyle(Ink.muted)
                Text(digits).font(Face.pixelTitle).foregroundStyle(Ink.fg)
                if step == .ask {
                    Button("Pair") { knock() }.buttonStyle(.final(.primary))
                } else {
                    Text("Check these digits on the Mac: it adds this \(thisDevice) once you see the same there.").font(Face.secondary).foregroundStyle(Ink.muted)
                }
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Space.item)
        .sheetPage("Pair", detents: [.medium], done: done)
        #if DEBUG
        // `pair` and `pairdone`: a tap on Pair, and on Done.
        .onChange(of: Debug.Inject.shared.count) {
            let l = Debug.Inject.shared.line
            if l == "pair", step == .ask { knock() }
            if l == "pairdone", case .done = step { done() }
        }
        #endif
    }

    private func knock() {
        step = .knocking
        before = Kept.machines.map(\.address)
        let link = link
        Task {
            let out = await pair(link: link, name: UIDevice.current.name, publicLine: KeyStore.publicLine(), door: SSHDoor(link: link), store: DeviceStore())
            model.kept = Kept.machines
            for m in model.kept where !before.contains(m.address) { Usage.shared.machineAdd(m.provider) }
            model.linkEverywhere()
            step = .done(out)
        }
    }

    /// Done: once paired, the one machine added opens; several, the list that has them.
    private func done() {
        if case .done = step {
            let added = model.kept.map(\.address).filter { !before.contains($0) }
            if added.count == 1 { model.visit(added[0]) } else if !added.isEmpty { model.path = model.wide ? model.chats : [] }
        }
        dismiss()
    }
}
