import MapKit
import QuartzCore
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// UIKit-Seite: Gestenerkenner an der MapKit-Karte und Bildtakt. Eigenes Objekt, weil UIKit Ziele als `NSObject`
/// erwartet.
@MainActor
final class MapEngineHelper: NSObject, UIGestureRecognizerDelegate {
    weak var engine: MapEngine?
    private weak var installedOn: MKMapView?
    private var link: CADisplayLink?
    private let pan = UIPanGestureRecognizer()
    private let twoPan = UIPanGestureRecognizer()
    private let pinch = UIPinchGestureRecognizer()
    private let rotation = UIRotationGestureRecognizer()
    private let quickZoom = UILongPressGestureRecognizer()
    private let twoTap = UITapGestureRecognizer()
    private let counter = TouchCounter()
    /// Höchste Fingerzahl seit dem ersten Aufsetzen (bis alle Finger weg sind).
    var maxTouches: Int { counter.maxTouches }

    init(engine: MapEngine) {
        self.engine = engine
        super.init()
        pan.maximumNumberOfTouches = 1
        pan.addTarget(self, action: #selector(onPan(_:)))
        twoPan.minimumNumberOfTouches = 2
        twoPan.maximumNumberOfTouches = 2
        twoPan.addTarget(self, action: #selector(onMulti(_:)))
        pinch.addTarget(self, action: #selector(onMulti(_:)))
        rotation.addTarget(self, action: #selector(onMulti(_:)))
        quickZoom.numberOfTapsRequired = 1
        quickZoom.minimumPressDuration = 0
        quickZoom.allowableMovement = .greatestFiniteMagnitude
        quickZoom.addTarget(self, action: #selector(onQuickZoom(_:)))
        twoTap.numberOfTouchesRequired = 2
        twoTap.addTarget(self, action: #selector(onTwoTap(_:)))
        for recognizer in [pan, twoPan, pinch, rotation, quickZoom, twoTap, counter] as [UIGestureRecognizer] {
            recognizer.delegate = self
            // Antippen von Symbolen und SwiftUIs eigene Gesten bleiben unberührt.
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesBegan = false
            recognizer.delaysTouchesEnded = false
        }
    }

    func install(on map: MKMapView) {
        guard installedOn !== map else { return }
        counter.onTouchDown = { [weak self] in self?.engine?.touchDown() }
        installedOn = map
        // MapKits eigene Gesten aus (SwiftUI setzt das mit `interactionModes: []` ebenfalls).
        map.isScrollEnabled = false
        map.isZoomEnabled = false
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        for recognizer in [pan, twoPan, pinch, rotation, quickZoom, twoTap, counter] as [UIGestureRecognizer] {
            recognizer.view?.removeGestureRecognizer(recognizer)
            map.addGestureRecognizer(recognizer)
        }
    }

    func startDisplayLink() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(onFrame(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stopDisplayLink() {
        link?.invalidate()
        link = nil
    }

    @objc private func onFrame(_ link: CADisplayLink) {
        guard let engine else {
            stopDisplayLink()
            return
        }
        engine.tick(link.targetTimestamp)
    }

    @objc private func onPan(_ recognizer: UIPanGestureRecognizer) {
        engine?.pan(recognizer)
    }

    @objc private func onMulti(_ recognizer: UIGestureRecognizer) {
        engine?.multiTouch(recognizer, pinch: pinch, rotation: rotation, twoPan: twoPan)
    }

    @objc private func onQuickZoom(_ recognizer: UILongPressGestureRecognizer) {
        engine?.handleQuickZoom(recognizer)
    }

    @objc private func onTwoTap(_ recognizer: UITapGestureRecognizer) {
        engine?.twoFingerTap(recognizer)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }

    /// Die MapKit-Karte in einer Ansicht (SwiftUIs `Map` legt sie einige Ebenen tief ab).
    static func firstMap(in view: UIView) -> MKMapView? {
        if let map = view as? MKMapView { return map }
        for sub in view.subviews {
            if let map = firstMap(in: sub) { return map }
        }
        return nil
    }
}

/// Zählt nur die Finger auf der Karte, erkennt selbst nie etwas. So weiß die Steuerung, ob in einer Geste schon zwei
/// Finger lagen (dann löst Verschieben nicht, auch wenn der erste Finger beim Zoomen weit wandert).
private final class TouchCounter: UIGestureRecognizer {
    private(set) var maxTouches = 0

    /// Erster Finger auf der Karte (z. B. um eine ausrollende Karte anzuhalten).
    var onTouchDown: (() -> Void)?

    /// Finger, die gerade auf dem Bildschirm liegen, laut Ereignis (ein eigener Zähler lief auseinander, wenn ein
    /// Ende nicht ankam, und hielt dann jedes Wischen für eine Zwei-Finger-Geste).
    private func down(_ event: UIEvent) -> Int {
        event.allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled }.count ?? 0
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        let now = down(event)
        // Alle liegenden Finger sind neu: eine neue Geste beginnt.
        if now <= touches.count {
            maxTouches = 0
            onTouchDown?()
        }
        maxTouches = max(maxTouches, now)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if down(event) == 0 { state = .failed }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        if down(event) == 0 { state = .failed }
    }
}

/// Unsichtbare Fläche hinter der Karte, über die `MapEngine` die MapKit-Karte findet.
struct MapEngineAnchor: UIViewRepresentable {
    let engine: MapEngine

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        engine.anchor = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        engine.anchor = view
        Task { @MainActor in engine.attachIfNeeded() }
    }
}

extension View {
    /// Hängt die eigene Kartensteuerung an die Karte. Die Karte muss mit `interactionModes: []` erzeugt sein.
    func mapEngine(_ engine: MapEngine) -> some View {
        background { MapEngineAnchor(engine: engine) }
            .onMapCameraChange(frequency: .continuous) { _ in
                if !engine.isAttached { engine.attachIfNeeded() }
            }
    }
}
