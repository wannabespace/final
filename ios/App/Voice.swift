import SwiftUI
@preconcurrency import AVFoundation
@preconcurrency import Speech

/// The composer's microphone: Apple's recognizer on this iPhone (on-device where the language
/// allows), the words landing in the draft as they are said, and the input's level for the waveform.
@MainActor @Observable
final class Listener {
    enum State: Equatable { case idle, asking, listening, denied(String), failed(String) }
    var state = State.idle
    /// The words heard so far, and whether they are final.
    var words = ""
    /// The input's level at each look (0...1), newest last.
    var bars: [Double] = Array(repeating: 0, count: 20)

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    var live: Bool { state == .asking || state == .listening }

    func start() async {
        state = .asking
        words = ""
        let speech = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
        guard speech == .authorized else { state = .denied("Speech recognition is off for Final: turn it on in Settings, Privacy, Speech Recognition."); return }
        guard await AVAudioApplication.requestRecordPermission() else { state = .denied("The microphone is off for Final: turn it on in Settings, Privacy, Microphone."); return }
        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else { state = .failed("Speech recognition is not available for this language right now."); return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
            req.addsPunctuation = true
            request = req
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                req.append(buffer)
                let level = Listener.level(buffer)
                Task { @MainActor in self?.push(level) }
            }
            engine.prepare()
            try engine.start()
            state = .listening
            task = recognizer.recognitionTask(with: req) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let final = result?.isFinal ?? false
                let failed = error != nil && text == nil
                Task { @MainActor in
                    guard let self else { return }
                    if let text { self.words = text }
                    if final || failed { self.finish() }
                }
            }
        } catch {
            state = .failed("The microphone could not start: \(error.localizedDescription)")
            finish()
        }
    }

    /// Stops listening; the last words still come.
    func stop() {
        request?.endAudio()
        finish()
    }

    private func finish() {
        if engine.isRunning { engine.stop(); engine.inputNode.removeTap(onBus: 0) }
        request = nil
        task = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        if live { state = .idle }
        bars = Array(repeating: 0, count: bars.count)
    }

    private func push(_ level: Double) {
        bars.removeFirst()
        bars.append(level)
    }

    nonisolated static func level(_ buffer: AVAudioPCMBuffer) -> Double {
        guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(buffer.frameLength) { sum += data[i] * data[i] }
        let rms = (sum / Float(buffer.frameLength)).squareRoot()
        // voice.blood's `loudness`: -55 to -10 dBFS onto 0...1.
        guard rms > 0 else { return 0 }
        return Double(max(0, min(1, (20 * log10(rms) + 55) / 45)))
    }
}

/// The waveform (pixel.blood's `wave`): a bar a field cell wide for each level, a cell apart,
/// newest on the right, an odd number of cells tall about the middle row (`barCells`), so silence
/// is a dotted line; the oldest quarter dithers away. Reduce Motion: a gauge of the level now.
struct Waveform: View {
    var bars: [Double]
    var rows = 11
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let n = bars.count
        let w = CGFloat(n * 2 - 1) * FIELD, h = CGFloat(rows) * FIELD
        if still {
            Gauge(share: bars.last ?? 0, width: w, height: FIELD * 3).frame(width: w, height: h)
        } else {
            Canvas { ctx, _ in
                for (i, level) in bars.enumerated() {
                    let cells = Waveform.barCells(level, rows)
                    let age = Double(i) / Double(max(1, n - 1))
                    let r = CGRect(x: CGFloat(i * 2) * FIELD, y: CGFloat((rows - cells) / 2) * FIELD, width: FIELD, height: CGFloat(cells) * FIELD)
                    ctx.fill(Dither.path(r, cell: FIELD) { _, _ in min(1, 0.25 + age * 3) }, with: .color(Ink.fg))
                }
            }
            .frame(width: w, height: h)
            .accessibilityHidden(true)
        }
    }

    /// voice.blood's `bar_cells`: one cell at silence, all of them at the loudest, always odd.
    static func barCells(_ level: Double, _ rows: Int) -> Int { 1 + 2 * Int((min(max(level, 0), 1) * Double(rows / 2) + 0.5).rounded(.down)) }
}
