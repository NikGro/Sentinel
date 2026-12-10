import MapKit
import Observation
import QuartzCore
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Was die Kartensteuerung meldet (für Messfühler und Bildschirm).
enum MapEngineEvent {
    /// Eine Geste hat begonnen; vorher lag keine.
    case began
    /// Verschieben mit einem Finger, Strecke in Bildpunkten seit Beginn.
    case panned(distance: CGFloat)
    case pinched
    case rotated(degrees: Double)
    case tilted
    case zoomTapped
    /// Alle Gesten sind vorbei.
    case allEnded
    /// Die Kopplung an den eigenen Standort wurde durch eine Geste gelöst (Grund: verschoben bzw. gedreht).
    case released(String)
    /// Hinweis für das Messprotokoll.
    case note(String)
    /// Angeheftet: Zoom oder Neigung des Nutzers ist der neue Sollwert.
    case target(distance: CLLocationDistance, pitch: Double)
}

/// Eigene Kartensteuerung nach dem Prinzip von Google Maps: Eine einzige Stelle bewegt die Kamera. MapKits eigene
/// Gesten sind abgeschaltet (`interactionModes: []`); Verschieben, Zoomen, Drehen und Kippen erkennt die Steuerung
/// selbst und setzt die Kamera der MapKit-Karte direkt, Bild für Bild. Angeheftet folgt sie dem eigenen Standort bei
/// jedem Bild ein Stück (keine langen Kamerafahrten, die hinterherlaufen oder Gesten schlucken); Zoomen und Kippen
/// ändern dann nur Sollabstand und Sollwinkel. Seitliches Verschieben oder Herausdrehen löst die Kopplung.
///
/// Warum: Mit SwiftUIs Kameraposition oder Apples Verfolgung steuerten immer zwei Stellen dieselbe Kamera
/// (siehe `docs/Fehlerprotokoll.md`). Apples Verfolgung setzt zudem beim Einschalten ihren eigenen Abstand (~4,9 km).
@MainActor
@Observable
final class MapEngine {
    /// Angeheftet am eigenen Standort; `nil` = frei.
    private(set) var pin: CameraPin?
    /// Angeheftet und angekommen: Stelle des eigenen Standorts auf dem Bildschirm (Fensterkoordinaten). Dort zeichnet
    /// die App den eigenen Punkt selbst, ruhig und genau in der Mitte; sonst `nil` (MapKits Standortanzeige).
    private(set) var centerPoint: CGPoint?

    @ObservationIgnored weak var anchor: UIView?
    @ObservationIgnored private(set) weak var map: MKMapView?
    @ObservationIgnored var helper: MapEngineHelper?
    /// Ereignisse für Messfühler und Bildschirm.
    @ObservationIgnored var onEvent: ((MapEngineEvent) -> Void)?
    /// Eigener Standort (für das Anheften).
    @ObservationIgnored var locationProvider: (() -> CLLocation?)?
    /// Fahrt- bzw. Blickrichtung für die Kompass-Ausrichtung.
    @ObservationIgnored var courseProvider: (() -> CLLocationDirection?)?
    /// Sollabstand und Sollwinkel beim Anheften (ändern sich durch Zoomen und Kippen des Nutzers).
    @ObservationIgnored var followDistance: CLLocationDistance = 550
    @ObservationIgnored var followPitch: Double = 40
    /// Kamera, die gesetzt wird, sobald die Karte gefunden ist.
    @ObservationIgnored private var pendingCamera: EngineCamera?
    /// Angeheftet: eigener Punkt so viele Punkte über der Kameramitte (Navigation: Platz für Straßenschild über
    /// Tempo und Leiste). Weich angefahren (siehe `PuckLift`).
    var puckLift: CGFloat {
        get { lift.target }
        set { lift.target = newValue }
    }
    @ObservationIgnored private var lift = PuckLift()
    /// Herkunft der Mitte beim Anheften (zur Fehlersuche): Standortsymbol der Karte oder eigene Glättung.
    @ObservationIgnored private(set) var followSource = "–"

    // Geglätteter Stand beim Anheften.
    @ObservationIgnored var smooth: EngineCamera?
    @ObservationIgnored var flight: Flight?
    @ObservationIgnored var momentum: CGPoint = .zero
    @ObservationIgnored private var lastTick: CFTimeInterval = 0

    // Gesten (ausgewertet in MapEngine+Gestures.swift; nur dort schreiben).
    @ObservationIgnored var active = Set<ObjectIdentifier>()
    @ObservationIgnored var multi: MultiTouch?
    @ObservationIgnored var panLast: CGPoint?
    @ObservationIgnored var panReleased = false
    /// In dieser Geste lagen schon zwei Finger: Verschieben mit einem Finger löst dann nicht (Zoomen, Kippen).
    @ObservationIgnored var sessionMulti = false
    /// Letzte Bewegung mit zwei Fingern: Das Abheben am Ende eines Zoomens zählt nicht als Tippen mit zwei Fingern.
    @ObservationIgnored var lastMultiTouchAt: CFTimeInterval = 0
    @ObservationIgnored var lastTarget: (distance: CLLocationDistance, pitch: Double) = (0, 0)
    @ObservationIgnored var multiPending: (UIPinchGestureRecognizer, UIRotationGestureRecognizer, UIPanGestureRecognizer)?
    @ObservationIgnored var quickZoom: (start: CGPoint, distance: CLLocationDistance, moved: Bool)?

    /// Hängt die Steuerung an einer Karte?
    var isAttached: Bool { map != nil }
    /// Angeheftet: die Stelle, der die Kamera gerade folgt (geglättet, vorausberechnet), z. B. für den Beginn der
    /// Routenlinie genau unter dem eigenen Punkt.
    var followedCoordinate: CLLocationCoordinate2D? { pin != nil ? smooth?.center : nil }
    /// Höhe des Fensters der Karte (für Fenster, die von unten kommen).
    var windowHeight: CGFloat? { map?.window?.bounds.height }
    /// Läuft gerade eine Geste?
    var isGestureActive: Bool { !active.isEmpty }
    /// Letztes Ereignis, für das Kamerawerte-Overlay.
    @ObservationIgnored var lastEvent = "–"

    // MARK: Befehle

    /// Anheften am eigenen Standort mit Abstand und Winkel. Die Kamera gleitet von der aktuellen Ansicht dorthin und
    /// folgt dann bei jedem Bild.
    func pinTo(_ mode: CameraPin, distance: CLLocationDistance, pitch: Double) {
        flight = nil
        momentum = .zero
        followDistance = distance
        followPitch = pitch
        if pin == nil || smooth == nil { smooth = current }
        pin = mode
        startTicking()
    }

    /// Angeheftet nur den Winkel ändern (2D/3D-Knopf).
    func setFollowPitch(_ pitch: Double) {
        followPitch = pitch
    }

    func unpin() {
        guard pin != nil else { return }
        pin = nil
        smooth = nil
        centerPoint = nil
    }

    /// Kamerafahrt (löst die Kopplung). Eine Geste bricht sie sofort ab.
    func fly(to camera: MapCamera, duration: Double = 0.6) {
        fly(to: EngineCamera(camera), duration: duration)
    }

    /// Kamerafahrt, nach der der Mittelpunkt von `camera` waagerecht mittig und senkrecht mittig zwischen `topY` und
    /// `bottomY` (Fensterkoordinaten) liegt statt in der Bildmitte, z. B. zwischen Suchleiste und einem Fenster unten.
    func fly(to camera: MapCamera, betweenTop topY: CGFloat, bottom bottomY: CGFloat, duration: Double = 0.6) {
        guard let map else {
            fly(to: camera, duration: duration)
            return
        }
        var target = EngineCamera(camera)
        let coordinate = camera.centerCoordinate
        // Kurz unsichtbar auf das Ziel setzen (gleicher Durchlauf, nichts wird gezeichnet) und ausmessen, wo die
        // Koordinate läge; zweimal nachbessern (bei Neigung ist der Maßstab nicht überall gleich).
        let saved = map.camera.copy() as! MKMapCamera
        let windowHeight = map.window?.bounds.height ?? map.bounds.height
        let middleY = (max(topY, 0) + min(bottomY, windowHeight)) / 2
        let wanted = CGPoint(x: map.bounds.midX, y: map.convert(CGPoint(x: 0, y: middleY), from: nil).y)
        for _ in 0..<2 {
            map.camera = MKMapCamera(lookingAtCenter: target.center, fromDistance: target.distance, pitch: target.pitch, heading: target.heading)
            let atWanted = map.convert(wanted, toCoordinateFrom: map)
            guard CLLocationCoordinate2DIsValid(atWanted) else { break }
            let c = MKMapPoint(target.center), a = MKMapPoint(atWanted), k = MKMapPoint(coordinate)
            target.center = MKMapPoint(x: c.x + k.x - a.x, y: c.y + k.y - a.y).coordinate
        }
        map.camera = saved
        fly(to: target, duration: duration)
    }

    /// Ausschnitt zeigen, z. B. Spuren, Cluster oder eine Linie. Ohne Drehung und Neigung, wie bisher bei Regionen.
    func show(_ region: MKCoordinateRegion, padding: UIEdgeInsets = .zero, duration: Double = 0.6) {
        show(CameraMath.mapRect(region), padding: padding, duration: duration)
    }

    func show(_ rect: MKMapRect, padding: UIEdgeInsets = .zero, duration: Double = 0.6) {
        guard let map else {
            let region = MKCoordinateRegion(rect)
            pendingCamera = EngineCamera(center: region.center, distance: max(region.span.latitudeDelta * 111_000 * 1.6, 300), heading: 0, pitch: 0)
            return
        }
        // MapKit rechnet den Abstand aus: kurz unsichtbar setzen (gleicher Durchlauf, nichts wird gezeichnet), lesen,
        // zurücksetzen, dann selbst hinfahren.
        let saved = map.camera.copy() as! MKMapCamera
        map.setVisibleMapRect(rect, edgePadding: padding, animated: false)
        var target = EngineCamera(map.camera)
        map.camera = saved
        target.heading = 0
        target.pitch = 0
        fly(to: target, duration: duration)
    }

    /// Ohne Fahrt setzen.
    func jump(to camera: MapCamera) {
        unpin()
        flight = nil
        momentum = .zero
        apply(EngineCamera(camera))
    }

    private func fly(to target: EngineCamera, duration: Double) {
        unpin()
        momentum = .zero
        guard let start = current else {
            pendingCamera = target
            return
        }
        flight = Flight(from: start, to: target, start: CACurrentMediaTime(), duration: max(duration, 0.05))
        startTicking()
    }

    // MARK: Karte finden

    func attachIfNeeded() {
        if map?.window == nil, map != nil { map = nil }
        guard map == nil, let anchor else { return }
        var ancestor = anchor.superview
        var found: MKMapView?
        for _ in 0..<8 {
            guard let candidate = ancestor else { break }
            if let hit = MapEngineHelper.firstMap(in: candidate) {
                found = hit
                break
            }
            ancestor = candidate.superview
        }
        guard let found else { return }
        map = found
        let helper = self.helper ?? MapEngineHelper(engine: self)
        self.helper = helper
        helper.install(on: found)
        if let pendingCamera {
            self.pendingCamera = nil
            apply(pendingCamera)
        }
        if pin != nil || flight != nil { startTicking() }
    }

    // MARK: Bild für Bild

    func startTicking() {
        helper?.startDisplayLink()
    }

    func tick(_ time: CFTimeInterval) {
        let dt = lastTick == 0 ? 1.0 / 60 : min(max(time - lastTick, 0.001), 0.1)
        lastTick = time
        if let (pinch, rotation, twoPan) = multiPending {
            multiPending = nil
            processMulti(pinch: pinch, rotation: rotation, twoPan: twoPan)
        }
        if momentum != .zero, let map {
            let center = CGPoint(x: map.bounds.midX, y: map.bounds.midY)
            shift(from: center, to: CGPoint(x: center.x + momentum.x * dt, y: center.y + momentum.y * dt))
            let decay = pow(0.135, dt)
            momentum = CGPoint(x: momentum.x * decay, y: momentum.y * decay)
            if hypot(momentum.x, momentum.y) < 15 { momentum = .zero }
        }
        if let flight {
            let t = min((time - flight.start) / flight.duration, 1)
            apply(flight.from.interpolated(to: flight.to, t: CameraMath.ease(t)))
            if t >= 1 { self.flight = nil }
        } else if pin != nil {
            follow(dt: dt)
        }
        if flight == nil, pin == nil, momentum == .zero, multi == nil {
            lastTick = 0
            helper?.stopDisplayLink()
        }
    }

    private func follow(dt: Double) {
        guard let pin, var smooth = smooth ?? current else { return }
        // Ziel der Mitte: der letzte Standort, vorausgerechnet mit Geschwindigkeit und Richtung. Nicht MapKits
        // gezeichnetes Standortsymbol: Dessen Lage hängt selbst von der Kamera ab, das Folgen schaukelte sich auf
        // (Punkt zitterte angeheftet). Angeheftet zeichnet die App den eigenen Punkt selbst fest in der Mitte.
        var target: CLLocationCoordinate2D?
        let tau = 0.25
        if let fix = locationProvider?() {
            var point = fix.coordinate
            if fix.speed > 0.5, fix.course >= 0 {
                let age = min(max(Date.now.timeIntervalSince(fix.timestamp), 0), 1.5)
                point = CameraMath.offset(point, meters: fix.speed * age, bearing: fix.course)
            }
            target = point
            followSource = "eigen"
        }
        if let target {
            let from = MKMapPoint(smooth.center), to = MKMapPoint(target)
            // Weit weg (Anheften aus der Ferne): schneller hin, sonst dauert es lange.
            let far = from.distance(to: to) > 2000
            let a = 1 - exp(-dt / (far ? 0.18 : tau))
            smooth.center = MKMapPoint(x: from.x + (to.x - from.x) * a, y: from.y + (to.y - from.y) * a).coordinate
        }
        let headingTarget = pin == .heading ? (courseProvider?() ?? smooth.heading) : 0
        smooth.heading = CameraMath.approachAngle(smooth.heading, headingTarget, a: 1 - exp(-dt / 0.35))
        smooth.distance = exp(log(smooth.distance) + (log(followDistance) - log(smooth.distance)) * (1 - exp(-dt / 0.2)))
        smooth.pitch += (followPitch - smooth.pitch) * (1 - exp(-dt / 0.2))
        self.smooth = smooth
        // Kameramitte so versetzen, dass der eigene Punkt um den Pfeil-Versatz über der Mitte liegt.
        lift.advance(dt: dt)
        var camera = smooth
        camera.center = lift.cameraCenter(for: smooth.center)
        apply(camera)
        if let map { lift.remeasure(on: map, cameraCenter: camera.center) }
        // Angekommen (Mitte nahe am Standort): Ab hier steht der eigene Punkt fest in der Bildmitte.
        if let target, let map {
            // Erst wenn die Mitte auf dem Bildschirm (fast) genau auf dem Standort liegt, sonst sähe man den Punkt
            // während der Anfahrt zweimal (mitfliegend und am echten Ort). Einmal eingerastet, mit etwas Spielraum.
            let point = map.convert(smooth.center, toPointTo: nil)
            let real = map.convert(target, toPointTo: nil)
            let gap = hypot(point.x - real.x, point.y - real.y)
            let near = gap < (centerPoint == nil ? 4 : 30)
            let locked: CGPoint? = near ? point : nil
            if locked == nil && centerPoint != nil {
                centerPoint = nil
            } else if let locked, centerPoint.map({ hypot($0.x - locked.x, $0.y - locked.y) > 0.5 }) ?? true {
                centerPoint = locked
            }
        }
    }

    /// Bodenabstand in Metern zwischen einer Bildschirmstelle (Fensterkoordinaten) und der Stelle `up` Punkte darüber,
    /// bei der aktuellen Kamera samt Neigung.
    func groundDistance(from point: CGPoint, up: CGFloat) -> CLLocationDistance? {
        guard let map else { return nil }
        let a = map.convert(point, toCoordinateFrom: nil)
        let b = map.convert(CGPoint(x: point.x, y: point.y - up), toCoordinateFrom: nil)
        return MKMapPoint(a).distance(to: MKMapPoint(b))
    }

    /// Abstand des Standortsymbols vom Kameramittelpunkt auf dem Bildschirm in Punkten (Messfühler: sitzt es
    /// angeheftet genau dort, wohin die Kamera schaut? MapKit legt die Mitte wegen der Leisten etwas tiefer).
    var puckOffset: CGPoint? {
        guard let map, let view = map.view(for: map.userLocation), let superlayer = view.layer.superlayer else { return nil }
        let layer = view.layer.presentation() ?? view.layer
        let point = map.layer.convert(layer.position, from: superlayer)
        let center = map.convert(map.camera.centerCoordinate, toPointTo: map)
        return CGPoint(x: point.x - center.x, y: point.y - center.y)
    }

    // MARK: Kamera lesen und setzen

    var current: EngineCamera? {
        map.map { EngineCamera($0.camera) }
    }

    func apply(_ camera: EngineCamera) {
        guard let map else {
            pendingCamera = camera
            return
        }
        map.camera = MKMapCamera(lookingAtCenter: camera.center, fromDistance: camera.distance, pitch: camera.pitch, heading: camera.heading)
    }

    /// Verschiebt die Karte so, dass der Inhalt unter `from` danach unter `to` liegt.
    func shift(from: CGPoint, to: CGPoint) {
        guard let map else { return }
        let a = map.convert(from, toCoordinateFrom: map), b = map.convert(to, toCoordinateFrom: map)
        guard CLLocationCoordinate2DIsValid(a), CLLocationCoordinate2DIsValid(b) else { return }
        let ma = MKMapPoint(a), mb = MKMapPoint(b)
        guard var camera = current else { return }
        let c = MKMapPoint(camera.center)
        camera.center = MKMapPoint(x: c.x + ma.x - mb.x, y: c.y + ma.y - mb.y).coordinate
        apply(camera)
    }

}
