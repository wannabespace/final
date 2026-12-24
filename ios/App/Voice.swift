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
        // About -50 dB to 0 dB onto 0...1.
        return Double(max(0, min(1, (20 * log10(max(rms, 1e-6)) + 50) / 50)))
    }
}

/// The waveform: a column of field cells a level, solid up to it and dithered over its head,
/// newest at the right, standing on its middle.
struct Waveform: View {
    var bars: [Double]
    var rows = 11
    var body: some View {
        Canvas { ctx, size in
            let n = bars.count
            let w = (size.width / CGFloat(n) / FIELD).rounded(.down) * FIELD
            let mid = (CGFloat(rows) / 2).rounded(.down)
            var p = Path()
            for (i, b) in bars.enumerated() {
                let lit = max(1, Int((b * Double(rows) + 0.5).rounded(.down)))
                let half = CGFloat(lit) / 2
                let x = CGFloat(i) * w
                for r in 0..<rows {
                    let d = abs(CGFloat(r) - mid)
                    guard d <= half else { continue }
                    let rect = CGRect(x: x, y: CGFloat(r) * FIELD, width: max(FIELD, w - FIELD), height: FIELD)
                    p.addPath(Dither.path(rect, cell: FIELD) { _, _ in d > half - 1 ? 0.5 : 1 })
                }
            }
            ctx.fill(p, with: .color(Ink.fg))
        }
        .frame(height: CGFloat(rows) * FIELD)
        .accessibilityHidden(true)
    }
}
