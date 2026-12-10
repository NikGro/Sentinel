import MapKit
import QuartzCore
import UIKit

/// Gesten der eigenen Kartensteuerung: Verschieben, Zwei-Finger-Geste (Zoomen, Drehen, Kippen), Schnellzoom und
/// Zwei-Finger-Tipp. Die Erkenner selbst hängen in `MapEngineHelper` an der MapKit-Karte; hier wird nur ausgewertet
/// und über `apply`/`shift` die Kamera gesetzt.
extension MapEngine {
    func gestureState(_ recognizer: UIGestureRecognizer) {
        let key = ObjectIdentifier(recognizer)
        switch recognizer.state {
        case .began:
            let wasIdle = active.isEmpty
            active.insert(key)
            if wasIdle {
                flight = nil
                momentum = .zero
                panReleased = false
                sessionMulti = false
                emit(.began)
            }
        case .ended, .cancelled, .failed:
            guard active.remove(key) != nil else { return }
            if active.isEmpty {
                // Letzte, noch nicht ausgewertete Bewegung der Geste übernehmen.
                if let (pinch, rotation, twoPan) = multiPending {
                    multiPending = nil
                    processMulti(pinch: pinch, rotation: rotation, twoPan: twoPan)
                }
                multi = nil
                emit(.allEnded)
            }
        default:
            break
        }
        lastEvent = "\(type(of: recognizer)) \(recognizer.state.rawValue)"
    }

    /// Finger aufgelegt: Ausrollen und Kamerafahrten sofort anhalten, wie in Apple Karten und Google Maps.
    func touchDown() {
        momentum = .zero
        flight = nil
    }

    func pan(_ recognizer: UIPanGestureRecognizer) {
        guard let map else { return }
        gestureState(recognizer)
        let location = recognizer.location(in: map)
        if (helper?.maxTouches ?? 1) >= 2 { sessionMulti = true }
        if quickZoom != nil || multi != nil || sessionMulti {
            panLast = nil
            return
        }
        switch recognizer.state {
        case .began:
            panLast = location
        case .changed:
            let total = recognizer.translation(in: map)
            let length = hypot(total.x, total.y)
            emit(.panned(distance: length))
            if pin != nil {
                // Angeheftet bleibt die Karte am Standort, bis die Schwelle überschritten ist; dann frei und ab
                // hier verschieben (kein Sprung).
                guard length > 30 else {
                    panLast = location
                    return
                }
                unpin()
                panReleased = true
                emit(.released("verschoben"))
            }
            if let last = panLast { shift(from: last, to: location) }
            panLast = location
        case .ended:
            panLast = nil
            // Sehr schneller Wisch: Er kann enden, ohne dass zwischendurch eine Bewegung gemeldet wurde (Kamera-Test).
            // Auch dann löst er, und die Karte rollt mit seinem Schwung aus.
            if pin != nil, !panReleased {
                let total = recognizer.translation(in: map)
                if hypot(total.x, total.y) > 30 {
                    unpin()
                    panReleased = true
                    emit(.released("verschoben"))
                }
            }
            if pin == nil {
                let v = recognizer.velocity(in: map)
                momentum = hypot(v.x, v.y) > 60 ? v : .zero
                if momentum != .zero { startTicking() }
            }
        default:
            panLast = nil
        }
    }

    /// Zwei Finger: Zoomen, Drehen, Verschieben und (beide senkrecht in dieselbe Richtung) Kippen, gemeinsam
    /// ausgewertet. Frei bleibt der Punkt zwischen den Fingern unter den Fingern; angeheftet bleibt der Standort in
    /// der Mitte.
    func multiTouch(_ recognizer: UIGestureRecognizer, pinch: UIPinchGestureRecognizer, rotation: UIRotationGestureRecognizer, twoPan: UIPanGestureRecognizer) {
        guard let map else { return }
        gestureState(recognizer)
        guard recognizer.state == .began || recognizer.state == .changed, recognizer.numberOfTouches >= 2 else { return }
        sessionMulti = true
        lastMultiTouchAt = CACurrentMediaTime()
        let centroid = recognizer.location(in: map)
        if multi == nil {
            guard let start = current else { return }
            let anchor = map.convert(centroid, toCoordinateFrom: map)
            multi = MultiTouch(start: start, anchor: CLLocationCoordinate2DIsValid(anchor) ? anchor : nil,
                               scaleBase: pinch.state == .began || pinch.state == .changed ? pinch.scale : 1,
                               rotationBase: rotation.state == .began || rotation.state == .changed ? rotation.rotation : 0,
                               panBase: twoPan.translation(in: map),
                               startDistance: pin != nil ? (smooth?.distance ?? start.distance) : start.distance,
                               startPitch: pin != nil ? (smooth?.pitch ?? start.pitch) : start.pitch)
        }
        guard var m = multi else { return }
        // Erkenner, die mitten in der Geste (neu) beginnen, setzen ihren Wert zurück (Drehung 0, Zoom 1). Damit die
        // Karte nicht springt, setzt ihr Beginn den Bezug so, dass der bisherige Wert bleibt; ein beendeter Erkenner
        // behält seinen letzten Wert.
        if recognizer === rotation, rotation.state == .began { m.rotationBase = rotation.rotation - m.lastRotation }
        if recognizer === pinch, pinch.state == .began { m.scaleBase = pinch.scale / max(m.lastScale, 0.01) }
        // Werte hier merken, ausgewertet wird im Bildtakt (auch noch nach dem Loslassen: schnelle Gesten enden,
        // bevor das nächste Bild kommt).
        if rotation.state == .began || rotation.state == .changed { m.lastRotation = rotation.rotation - m.rotationBase }
        if pinch.state == .began || pinch.state == .changed { m.lastScale = pinch.scale / m.scaleBase }
        m.lastCentroid = centroid
        m.lastPan = twoPan.translation(in: map)
        multi = m
        // Ausgewertet wird einmal je Bild (im Bildtakt), nicht bei jeder Meldung der drei Erkenner: sonst setzt die
        // Karte je Bild mehrmals die Kamera mit teils veralteten Werten des jeweils anderen Erkenners.
        multiPending = (pinch, rotation, twoPan)
        startTicking()
    }

    func processMulti(pinch: UIPinchGestureRecognizer, rotation: UIRotationGestureRecognizer, twoPan: UIPanGestureRecognizer) {
        guard let map, var m = multi, let centroid = m.lastCentroid else { return }
        let scale = m.lastScale
        let rotationDegrees = Double(m.lastRotation) * 180 / .pi
        let t = m.lastPan
        let move = CGPoint(x: t.x - m.panBase.x, y: t.y - m.panBase.y)

        // Kippen erkennen: beide Finger senkrecht, kaum Zoom und Drehung.
        if m.mode == .undecided {
            if abs(move.y) > 12, abs(move.y) > 2 * abs(move.x), abs(scale - 1) < 0.08, abs(rotationDegrees) < 6 {
                m.mode = .tilt
                m.panBase = t
            } else if abs(scale - 1) > 0.05 || abs(rotationDegrees) > 6 || hypot(move.x, move.y) > 20 {
                m.mode = .transform
            }
        }
        multi = m

        switch m.mode {
        case .undecided:
            return
        case .tilt:
            let dy = t.y - m.panBase.y
            let pitch = min(max(m.startPitch - Double(dy) * 0.35, 0), 80)
            emit(.tilted)
            if pin != nil {
                followPitch = pitch
                smooth?.pitch = pitch
                if let smooth { apply(smooth) }
                emit(.target(distance: followDistance, pitch: pitch))
            } else if var camera = current {
                camera.pitch = pitch
                apply(camera)
            }
        case .transform:
            if scale != 1 { emit(.pinched) }
            // Absicht festlegen, je nachdem, was zuerst deutlich wird: Wer zoomt, dreht oft unabsichtlich ein Stück mit.
            if m.intent == .none {
                if abs(scale - 1) > 0.08 { m.intent = .zoom } else if abs(rotationDegrees) > 8 { m.intent = .rotate }
                if m.intent != .none {
                    emit(.note(String(format: "absicht %@ zoom=%.2f drehung=%.0f°", m.intent == .zoom ? "zoom" : "drehen", scale, rotationDegrees)))
                }
                multi = m
            }
            // Drehen erst ab einigen Grad (beim Zoomen deutlich mehr), damit Zoomen nicht nebenbei dreht. Je stärker
            // gezoomt wird, desto mehr Drehung braucht das Lösen.
            let zoomAmount = abs(log(Double(max(scale, 0.01))))
            // Feste Drehschwelle: Eine höhere Schwelle beim Zoomen ließ die Karte mitten in der Geste stehen, bis
            // 25° erreicht waren (Gerätedaten: hing bei 290°, „in beide Richtungen“).
            let turnThreshold = 10.0
            let releaseThreshold = max(m.intent == .zoom ? 45.0 : 20.0, 20 + 60 * zoomAmount)
            // Ab der Schwelle dreht die Karte, von dort an ohne Sprung (Versatz merken statt abziehen).
            if m.turnOffset == nil, abs(rotationDegrees) > turnThreshold {
                m.turnOffset = rotationDegrees
                multi = m
            }
            var turn = 0.0
            if let offset = m.turnOffset {
                turn = rotationDegrees - offset
                emit(.rotated(degrees: rotationDegrees))
            }
            if pin != nil, abs(rotationDegrees) > releaseThreshold {
                // Herausdrehen löst; ab hier frei weiterdrehen, vom aktuellen Stand aus.
                unpin()
                emit(.released(String(format: "gedreht %.0f° zoom=%.2f", rotationDegrees, scale)))
                if let now = current {
                    // Ab hier frei weiterdrehen und -zoomen, ohne neue Schwelle (die Geste läuft ohne Pause weiter).
                    m.start = now
                    m.startDistance = now.distance
                    m.rotationBase = rotation.rotation
                    m.lastRotation = 0
                    m.scaleBase = pinch.scale
                    m.lastScale = 1
                    m.turnOffset = 0
                    m.anchor = map.convert(centroid, toCoordinateFrom: map)
                    multi = m
                }
                return
            }
            let distance = min(max(m.startDistance / Double(max(scale, 0.01)), 40), 40_000_000)
            if pin != nil {
                followDistance = distance
                smooth?.distance = distance
                if let smooth { apply(smooth) }
                emit(.target(distance: distance, pitch: followPitch))
            } else {
                var camera = m.start
                camera.center = current?.center ?? camera.center
                camera.distance = distance
                camera.heading = m.start.heading - turn
                camera.pitch = current?.pitch ?? camera.pitch
                apply(camera)
                if let anchor = m.anchor {
                    let now = map.convert(anchor, toPointTo: map)
                    // Nahe am Horizont (stark gekippt) ist die Umrechnung unzuverlässig: dann nicht nachziehen.
                    if hypot(now.x - centroid.x, now.y - centroid.y) < 150 { shift(from: now, to: centroid) }
                }
                if let last = m.lastHeading {
                    var jump = abs(camera.heading - last).truncatingRemainder(dividingBy: 360)
                    if jump > 180 { jump = 360 - jump }
                    if jump > 12 { emit(.note(String(format: "sprung drehung %.0f° roh=%.0f° zoom=%.2f", jump, rotationDegrees, scale))) }
                }
                m.lastHeading = camera.heading
                multi = m
            }
        }
    }

    /// Doppeltippen (hineinzoomen) bzw. Doppeltippen und Ziehen (mit einem Finger zoomen, nach unten hinein).
    func handleQuickZoom(_ recognizer: UILongPressGestureRecognizer) {
        guard let map else { return }
        gestureState(recognizer)
        let location = recognizer.location(in: map)
        switch recognizer.state {
        case .began:
            quickZoom = (location, pin != nil ? followDistance : (current?.distance ?? 1000), false)
        case .changed:
            guard var zoom = quickZoom else { return }
            let dy = location.y - zoom.start.y
            if abs(dy) > 8 { zoom.moved = true }
            quickZoom = zoom
            guard zoom.moved else { return }
            let distance = min(max(zoom.distance * exp(-Double(dy) * 0.01), 40), 40_000_000)
            setDistance(distance, keeping: zoom.start)
        case .ended:
            if let zoom = quickZoom, !zoom.moved {
                emit(.zoomTapped)
                zoomStep(factor: 0.5, at: zoom.start)
            }
            quickZoom = nil
        default:
            quickZoom = nil
        }
    }

    /// Mit zwei Fingern tippen: herauszoomen.
    func twoFingerTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended, let map, CACurrentMediaTime() - lastMultiTouchAt > 0.4, multi == nil else { return }
        emit(.zoomTapped)
        zoomStep(factor: 2, at: recognizer.location(in: map))
    }

    private func zoomStep(factor: Double, at point: CGPoint) {
        if pin != nil {
            followDistance = min(max(followDistance * factor, 40), 40_000_000)
            emit(.target(distance: followDistance, pitch: followPitch))
            return
        }
        guard let map, let start = current else { return }
        var target = start
        target.distance = min(max(start.distance * factor, 40), 40_000_000)
        // Der angetippte Punkt bleibt stehen.
        let tapped = map.convert(point, toCoordinateFrom: map)
        if CLLocationCoordinate2DIsValid(tapped) {
            let c = MKMapPoint(start.center), p = MKMapPoint(tapped)
            target.center = MKMapPoint(x: p.x + (c.x - p.x) * factor, y: p.y + (c.y - p.y) * factor).coordinate
        }
        flight = Flight(from: start, to: target, start: CACurrentMediaTime(), duration: 0.3)
        startTicking()
    }

    private func setDistance(_ distance: CLLocationDistance, keeping point: CGPoint) {
        if pin != nil {
            followDistance = distance
            smooth?.distance = distance
            if let smooth { apply(smooth) }
            emit(.target(distance: distance, pitch: followPitch))
            return
        }
        guard let map, var camera = current else { return }
        let anchor = map.convert(point, toCoordinateFrom: map)
        camera.distance = distance
        apply(camera)
        if CLLocationCoordinate2DIsValid(anchor) {
            shift(from: map.convert(anchor, toPointTo: map), to: point)
        }
    }

    func emit(_ event: MapEngineEvent) {
        if case .target(let distance, let pitch) = event {
            // Zwei Erkenner melden je Bild; nur merkliche Änderungen weitergeben.
            guard abs(distance - lastTarget.distance) > 1 || abs(pitch - lastTarget.pitch) > 0.5 else { return }
            lastTarget = (distance, pitch)
        }
        onEvent?(event)
    }
}
