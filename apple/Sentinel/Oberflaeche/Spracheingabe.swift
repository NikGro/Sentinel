import AVFoundation
import Speech
import SwiftUI

/// Spracheingabe für die Suche: spricht man ein Ziel, erscheint der erkannte Text laufend im Suchfeld (auf dem Gerät,
/// Deutsch). Hört nach kurzer Stille oder beim zweiten Antippen auf.
@MainActor @Observable
final class Spracheingabe {
    private(set) var hoert = false
    private(set) var fehler: String?
    private let erkenner = SFSpeechRecognizer(locale: Locale(identifier: "de-DE"))
    private let audio = AVAudioEngine()
    private var anfrage: SFSpeechAudioBufferRecognitionRequest?
    private var aufgabe: SFSpeechRecognitionTask?
    private var stille: Task<Void, Never>?

    var verfuegbar: Bool { erkenner?.isAvailable ?? false }

    func umschalten(_ text: @escaping (String) -> Void) {
        if hoert { stoppen() } else { Task { await starten(text) } }
    }

    private func starten(_ text: @escaping (String) -> Void) async {
        fehler = nil
        let erlaubt = await withCheckedContinuation { f in SFSpeechRecognizer.requestAuthorization { f.resume(returning: $0 == .authorized) } }
        let mikrofon = await AVAudioApplication.requestRecordPermission()
        guard erlaubt, mikrofon, let erkenner, erkenner.isAvailable else {
            fehler = "Spracheingabe nicht erlaubt oder nicht verfügbar."
            return
        }
        do {
            let sitzung = AVAudioSession.sharedInstance()
            try sitzung.setCategory(.record, mode: .measurement, options: .duckOthers)
            try sitzung.setActive(true, options: .notifyOthersOnDeactivation)
            let anfrage = SFSpeechAudioBufferRecognitionRequest()
            anfrage.shouldReportPartialResults = true
            anfrage.requiresOnDeviceRecognition = erkenner.supportsOnDeviceRecognition
            self.anfrage = anfrage
            let eingang = audio.inputNode
            eingang.installTap(onBus: 0, bufferSize: 1024, format: eingang.outputFormat(forBus: 0), block: Self.abgriff(anfrage))
            audio.prepare()
            try audio.start()
            hoert = true
            aufgabe = erkenner.recognitionTask(with: anfrage) { [weak self] ergebnis, fehler in
                Task { @MainActor in
                    guard let self else { return }
                    if let ergebnis {
                        text(ergebnis.bestTranscription.formattedString)
                        self.stilleNeu()
                        if ergebnis.isFinal { self.stoppen() }
                    }
                    if fehler != nil { self.stoppen() }
                }
            }
            stilleNeu()
        } catch {
            fehler = "Spracheingabe konnte nicht starten."
            stoppen()
        }
    }

    /// Läuft auf dem Audio-Thread, daher außerhalb des Main Actors gebaut.
    nonisolated private static func abgriff(_ anfrage: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock {
        { puffer, _ in anfrage.append(puffer) }
    }

    private func stilleNeu() {
        stille?.cancel()
        stille = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.stoppen()
        }
    }

    func stoppen() {
        stille?.cancel()
        if audio.isRunning {
            audio.stop()
            audio.inputNode.removeTap(onBus: 0)
        }
        anfrage?.endAudio()
        aufgabe?.cancel()
        anfrage = nil
        aufgabe = nil
        hoert = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// Kennzeichen „live“ für bewegte Treffer (Position wird laufend nachgeführt).
struct LiveKennzeichen: View {
    var body: some View {
        // Wie bisher: grüner Punkt mit „live“ auf zartem grünem Grund.
        HStack(spacing: 3) {
            Circle().fill(.green).frame(width: 5, height: 5)
            Text("live")
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.green)
        .padding(.horizontal, 5)
        .padding(.vertical, 1)
        .background(Color.green.opacity(0.12), in: .capsule)
    }
}
