import AVFoundation
import Observation
import Speech

/// Ditado feito no próprio Mac. O áudio não sai do computador e nada é inserido sem a pessoa confirmar.
@MainActor @Observable
final class Dictation {
    private(set) var text = ""
    private(set) var levels = [Float](repeating: 0, count: 28)
    private(set) var error: String?
    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var isStopped = false

    func start() async {
        guard await Self.authorize(), await AVCaptureDevice.requestAccess(for: .audio) else {
            error = "Permita Microfone e Reconhecimento de Fala em Ajustes do Sistema, Privacidade e Segurança."
            return
        }
        guard !isStopped else { return }
        guard let recognizer = SFSpeechRecognizer(locale: .current) ?? SFSpeechRecognizer(locale: Locale(identifier: "pt-BR")), recognizer.supportsOnDeviceRecognition else {
            error = "O ditado neste Mac ainda não foi baixado. Ative-o em Ajustes do Sistema, Teclado, Ditado."
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        self.request = request
        task = Self.recognize(recognizer, request) { [weak self] text, failure in
            guard let self, !self.isStopped else { return }
            if let text { self.text = text } else if let failure, self.text.isEmpty { self.error = failure }
        }
        Self.tap(engine.inputNode, request) { [weak self] level in
            guard let self else { return }
            self.levels = self.levels.dropFirst() + [level]
        }
        do { try engine.start() } catch { self.error = error.localizedDescription; stop() }
    }

    func stop() {
        isStopped = true
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
    }

    // Os retornos destas APIs chegam em outras threads, por isso ficam fora do ator principal.
    nonisolated private static func authorize() async -> Bool {
        await withCheckedContinuation { done in SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) } }
    }

    nonisolated private static func recognize(_ recognizer: SFSpeechRecognizer, _ request: SFSpeechRecognitionRequest, onResult: @escaping @MainActor (String?, String?) -> Void) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            let (text, failure) = (result?.bestTranscription.formattedString, error?.localizedDescription)
            Task { @MainActor in onResult(text, failure) }
        }
    }

    nonisolated private static func tap(_ node: AVAudioInputNode, _ request: SFSpeechAudioBufferRecognitionRequest, onLevel: @escaping @MainActor (Float) -> Void) {
        node.installTap(onBus: 0, bufferSize: 2048, format: node.outputFormat(forBus: 0)) { buffer, _ in
            request.append(buffer)
            guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            let sum = (0..<Int(buffer.frameLength)).reduce(Float(0)) { $0 + samples[$1] * samples[$1] }
            let level = min(1, (sum / Float(buffer.frameLength)).squareRoot() * 8)
            Task { @MainActor in onLevel(level) }
        }
    }
}
