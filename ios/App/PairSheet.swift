import SwiftUI
import FinalKit

/// A Mac's pairing code, scanned with the Camera: asks first, then knocks on the machine the code
/// names (trusting only its key), shows the six digits the Mac shows, and keeps what the Mac gave.
struct PairSheet: View {
    let link: PairLink
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var step: Step = .ask

    enum Step: Equatable { case ask, knocking, done(PairOutcome) }

    /// The six digits, of this phone's own key: the Mac shows the same for the knock it sees.
    private var digits: String {
        let parts = KeyStore.publicLine().split(separator: " ")
        return parts.count > 1 ? pairDigits(blob: String(parts[1]), id: link.id) : ""
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Space.item) {
                switch step {
                case .ask:
                    Text("Pair with \(link.mac.isEmpty ? "your Mac" : link.mac)?").font(Face.row).foregroundStyle(Ink.fg)
                    Text("It will add the machines that Mac picks, and trust their keys. Through: \(link.host)").font(Face.secondary).foregroundStyle(Ink.muted)
                    HStack {
                        Button("Cancel") { dismiss() }.buttonStyle(.final(.ghost))
                        Button("Pair") { knock() }.buttonStyle(.final(.primary))
                    }
                case .knocking:
                    Text("Check this code on the Mac").font(Face.secondary).foregroundStyle(Ink.muted)
                    Text(digits).font(Face.pixelTitle).foregroundStyle(Ink.fg)
                    Text("Reaching \(link.host)… The Mac adds this iPhone once you see the same digits there.").font(Face.secondary).foregroundStyle(Ink.muted)
                case let .done(out):
                    Text(out.words).font(Face.row).foregroundStyle(Ink.fg)
                    Button("Done") { dismiss() }.buttonStyle(.final())
                }
                Spacer()
            }
            .padding(Space.item)
            .sheetPage("Pair") { dismiss() }
        }
        .presentationDetents([.medium])
    }

    private func knock() {
        step = .knocking
        let link = link
        Task {
            let out = await pair(link: link, name: UIDevice.current.name, publicLine: KeyStore.publicLine(), door: SSHDoor(link: link), store: DeviceStore())
            model.kept = Kept.machines
            model.linkEverywhere()
            step = .done(out)
        }
    }
}
