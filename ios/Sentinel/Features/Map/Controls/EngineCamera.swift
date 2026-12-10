import MapKit
import QuartzCore
import SwiftUI

/// Reine Kamera-Rechnung der Kartensteuerung (ohne Karte, getestet in `CameraMathTests`).
enum CameraMath {
    /// Weiche Kurve für Kamerafahrten (langsam an, langsam aus).
    static func ease(_ t: Double) -> Double {
        t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }

    /// Winkel `from` um den Anteil `a` auf `to` zu bewegen, auf dem kürzeren Weg; Ergebnis in 0..<360.
    static func approachAngle(_ from: Double, _ to: Double, a: Double) -> Double {
        var delta = (to - from).truncatingRemainder(dividingBy: 360)
        if delta > 180 { delta -= 360 }
        if delta < -180 { delta += 360 }
        var result = (from + delta * a).truncatingRemainder(dividingBy: 360)
        if result < 0 { result += 360 }
        return result
    }

    /// Punkt `meters` Meter in Richtung `bearing` (Grad, Norden 0) weiter.
    static func offset(_ coordinate: CLLocationCoordinate2D, meters: Double, bearing: Double) -> CLLocationCoordinate2D {
        let r = bearing * .pi / 180
        let dLat = meters * cos(r) / 111_320
        let dLon = meters * sin(r) / (111_320 * max(cos(coordinate.latitude * .pi / 180), 0.01))
        return CLLocationCoordinate2D(latitude: coordinate.latitude + dLat, longitude: coordinate.longitude + dLon)
    }

    static func mapRect(_ region: MKCoordinateRegion) -> MKMapRect {
        let a = MKMapPoint(CLLocationCoordinate2D(latitude: region.center.latitude + region.span.latitudeDelta / 2,
                                                  longitude: region.center.longitude - region.span.longitudeDelta / 2))
        let b = MKMapPoint(CLLocationCoordinate2D(latitude: region.center.latitude - region.span.latitudeDelta / 2,
                                                  longitude: region.center.longitude + region.span.longitudeDelta / 2))
        return MKMapRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }
}

/// Kamerawerte der Steuerung.
struct EngineCamera {
    var center: CLLocationCoordinate2D
    var distance: CLLocationDistance
    var heading: CLLocationDirection
    var pitch: Double

    init(center: CLLocationCoordinate2D, distance: CLLocationDistance, heading: CLLocationDirection, pitch: Double) {
        self.center = center
        self.distance = distance
        self.heading = heading
        self.pitch = pitch
    }

    init(_ camera: MKMapCamera) {
        self.init(center: camera.centerCoordinate, distance: camera.centerCoordinateDistance, heading: camera.heading, pitch: camera.pitch)
    }

    init(_ camera: MapCamera) {
        self.init(center: camera.centerCoordinate, distance: camera.distance, heading: camera.heading, pitch: camera.pitch)
    }

    func interpolated(to other: EngineCamera, t: Double) -> EngineCamera {
        let a = MKMapPoint(center), b = MKMapPoint(other.center)
        return EngineCamera(
            center: MKMapPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t).coordinate,
            distance: exp(log(distance) + (log(other.distance) - log(distance)) * t),
            heading: CameraMath.approachAngle(heading, other.heading, a: t),
            pitch: pitch + (other.pitch - pitch) * t
        )
    }
}

/// Laufende Kamerafahrt.
struct Flight {
    let from: EngineCamera
    let to: EngineCamera
    let start: CFTimeInterval
    let duration: Double
}

/// Stand einer Zwei-Finger-Geste.
struct MultiTouch {
    enum Mode { case undecided, tilt, transform }
    enum Intent { case none, zoom, rotate }
    var start: EngineCamera
    var anchor: CLLocationCoordinate2D?
    var scaleBase: CGFloat
    var rotationBase: CGFloat
    var panBase: CGPoint
    var startDistance: CLLocationDistance
    var startPitch: Double
    var mode: Mode = .undecided
    var intent: Intent = .none
    /// Bisherige Drehung (Bogenmaß) und Zoom der Geste, auch über Neubeginn eines Erkenners hinweg.
    var lastRotation: CGFloat = 0
    var lastScale: CGFloat = 1
    /// Drehung beim Überschreiten der Schwelle; ab da dreht die Karte.
    var turnOffset: Double?
    /// Zuletzt gesetzte Richtung (Messfühler: Sprünge erkennen).
    var lastHeading: Double?
    /// Letzte gemeldete Fingermitte und Verschiebung mit zwei Fingern.
    var lastCentroid: CGPoint?
    var lastPan: CGPoint = .zero
}

/// Pfeil-Versatz beim Anheften: Der eigene Punkt soll `target` Punkte über der Bildmitte stehen (Navigation: Platz für
/// das Straßenschild unter dem Pfeil). MapKit kennt keinen Versatz der Kameramitte. Deshalb wird die Kameramitte auf der
/// Karte verschoben; wie weit, hängt von Richtung, Neigung und Abstand ab und wird nach jedem Bild aus der Karte
/// nachgemessen. Bewusster Umweg (`docs/ARCHITEKTUR.md`, „Bewusste Umwege“).
struct PuckLift {
    /// Sollversatz in Punkten (0 = Punkt genau in der Mitte).
    var target: CGFloat = 0
    /// Aktueller, weich nachgeführter Versatz.
    private(set) var current: CGFloat = 0
    /// Verschiebung der Kameramitte gegenüber dem eigenen Punkt, in Kartenpunkten (`MKMapPoint`).
    private(set) var shift = CGPoint.zero

    var isActive: Bool { abs(current) >= 0.5 }

    /// Einen Bildschritt weich zum Sollversatz.
    mutating func advance(dt: Double) {
        current += (target - current) * CGFloat(1 - exp(-dt / 0.3))
        if !isActive { shift = .zero }
    }

    /// Kameramitte für den eigenen Punkt `own`.
    func cameraCenter(for own: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        // Ohne Verschiebung genau der eigene Punkt (die Umrechnung über MKMapPoint ist nicht verlustfrei).
        guard shift != .zero else { return own }
        let p = MKMapPoint(own)
        return MKMapPoint(x: p.x + shift.x, y: p.y + shift.y).coordinate
    }

    /// Nach dem Setzen der Kamera nachmessen: Welcher Kartenpunkt liegt `current` Punkte über der Mitte?
    @MainActor
    mutating func remeasure(on map: MKMapView, cameraCenter: CLLocationCoordinate2D) {
        guard isActive else { return }
        let mid = map.convert(cameraCenter, toPointTo: map)
        let above = MKMapPoint(map.convert(CGPoint(x: mid.x, y: mid.y - current), toCoordinateFrom: map))
        let centre = MKMapPoint(cameraCenter)
        shift = CGPoint(x: centre.x - above.x, y: centre.y - above.y)
    }
}
