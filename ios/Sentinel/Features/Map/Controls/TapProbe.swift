import QuartzCore
import SwiftUI
import UIKit

/// Fehlersuche „Bedienelemente reagieren erst beim zweiten Antippen“ (`TODO.md`): Bei eingeschalteten Messdaten
/// (Entwickler-Schalter „Kamera-Messdaten senden“) schreibt die App jedes Antippen ins Messprotokoll, mit
/// - Ort und getroffenem Element (welche Ansicht nahm den Tipp an?),
/// - Verzug zwischen Berührung und Ankunft in der App (ausgelastete Hauptschleife?),
/// - abgebrochenen Berührungen (hat eine Geste den Tipp geschluckt?),
/// dazu jedes Hängen der Hauptschleife über 150 ms. Ausgeschaltet kostet sie nichts (der Erkenner gibt sofort auf).
@MainActor
enum TapProbe {
    private static var recognizer: TapProbeRecognizer?
    private static var watchdog: Task<Void, Never>?

    /// Einmal beim Start: Erkenner ans Fenster, Wächter für die Hauptschleife.
    static func install() {
        if recognizer == nil,
           let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first {
            let probe = TapProbeRecognizer()
            window.addGestureRecognizer(probe)
            recognizer = probe
        }
        guard watchdog == nil else { return }
        watchdog = Task { @MainActor in
            while !Task.isCancelled {
                let before = CACurrentMediaTime()
                try? await Task.sleep(for: .milliseconds(100))
                let late = (CACurrentMediaTime() - before - 0.1) * 1000
                if late > 150, CameraProbe.isEnabled {
                    CameraProbe.shared.event(String(format: "hauptschleife hing %.0fms", late))
                }
            }
        }
    }
}

/// Beobachtet Berührungen im ganzen Fenster, erkennt selbst nie etwas und hält nichts auf.
private final class TapProbeRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private var began: [ObjectIdentifier: (time: TimeInterval, point: CGPoint)] = [:]

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard CameraProbe.isEnabled, let view else {
            state = .failed
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        for touch in touches {
            let point = touch.location(in: view)
            began[ObjectIdentifier(touch)] = (touch.timestamp, point)
            CameraProbe.shared.event(String(format: "tipp ab x=%.0f y=%.0f verzug=%.0fms ziel=%@",
                                            point.x, point.y, (now - touch.timestamp) * 1000, Self.describe(view.hitTest(point, with: event))))
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        finish(touches, event: event, word: "ende")
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        // Abgebrochen: Eine Geste (Karte, Liste, Fenster) hat die Berührung übernommen, der Knopf bekam sie nicht.
        finish(touches, event: event, word: "abgebrochen")
    }

    private func finish(_ touches: Set<UITouch>, event: UIEvent, word: String) {
        let now = ProcessInfo.processInfo.systemUptime
        for touch in touches {
            guard let start = began.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
            let point = touch.location(in: view)
            CameraProbe.shared.event(String(format: "tipp %@ dauer=%.0fms weg=%.0fpt verzug=%.0fms", word,
                                            (touch.timestamp - start.time) * 1000, hypot(point.x - start.point.x, point.y - start.point.y),
                                            (now - touch.timestamp) * 1000))
        }
        let down = event.allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled }.count ?? 0
        if down == 0 {
            began.removeAll()
            state = .failed
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }

    /// Getroffene Ansicht und ihre nächsten Eltern („Klasse<Klasse<…“), mit Beschriftung, falls vorhanden.
    private static func describe(_ view: UIView?) -> String {
        var names: [String] = []
        var current = view
        for _ in 0..<4 {
            guard let v = current else { break }
            var name = String(describing: type(of: v))
            if name.count > 40 { name = String(name.prefix(40)) }
            if let label = v.accessibilityLabel, !label.isEmpty { name += "[\(label.prefix(30))]" }
            names.append(name)
            current = v.superview
        }
        return names.joined(separator: "<").replacingOccurrences(of: "\"", with: "'")
    }
}
