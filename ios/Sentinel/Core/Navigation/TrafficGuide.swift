import CoreLocation
import Foundation
import MapKit

/// Apples Route mit Verkehrslage als Vorgabe für den eigenen Server (bewusster Umweg, `docs/ARCHITEKTUR.md`):
/// Valhalla kennt keine Staus, Apple schon. Apples Weg wird als Folge von Durchfahrtspunkten mitgeschickt; der Server
/// rechnet genau diesen Weg und liefert die Abbiegehinweise. Ob das Ergebnis gilt, entscheidet `accepts`.
///
/// Drei Teile, alle ohne Netz testbar außer `make`:
/// - `make`: Apples Route holen (höchstens vier Sekunden),
/// - `vias`: Durchfahrtspunkte daraus,
/// - `accepts`: Prüfregel für die gelenkte Route.
struct TrafficGuide {
    /// Apples Weg.
    var path: [CLLocationCoordinate2D]
    var distance: CLLocationDistance
    var travelTime: TimeInterval

    /// Abstand der Durchfahrtspunkte; genug, um Apples Weg festzulegen, ohne den Server mit Punkten zu fluten.
    static let spacing: CLLocationDistance = 1200

    static func make(from start: [String: Any], to end: [String: Any]) async -> TrafficGuide? {
        guard let a = coordinate(start), let b = coordinate(end) else { return nil }
        let request = MKDirections.Request()
        request.source = MKMapItem(location: CLLocation(latitude: a.latitude, longitude: a.longitude), address: nil)
        request.destination = MKMapItem(location: CLLocation(latitude: b.latitude, longitude: b.longitude), address: nil)
        request.transportType = .automobile
        request.departureDate = .now
        // Höchstens vier Sekunden warten; sonst ohne Vorgabe weiter.
        let route = await withTaskGroup(of: MKRoute?.self) { group in
            group.addTask { try? await MKDirections(request: request).calculate().routes.first }
            group.addTask {
                try? await Task.sleep(for: .seconds(4))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        guard let route else { return nil }
        return TrafficGuide(path: coordinates(of: route.polyline), distance: route.distance, travelTime: route.expectedTravelTime)
    }

    private static func coordinate(_ location: [String: Any]) -> CLLocationCoordinate2D? {
        guard let lat = location["lat"] as? Double, let lon = location["lon"] as? Double else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    func vias(avoiding direct: [CLLocationCoordinate2D]) -> [[String: Any]] {
        Self.vias(along: path, avoiding: direct)
    }

    static func coordinates(of polyline: MKPolyline) -> [CLLocationCoordinate2D] {
        let points = polyline.points()
        return (0..<polyline.pointCount).map { points[$0].coordinate }
    }

    static func vias(along polyline: MKPolyline) -> [[String: Any]] {
        vias(along: coordinates(of: polyline), avoiding: [])
    }

    /// Punkte in gleichmäßigem Abstand, jeweils mit Fahrtrichtung, damit der Server die richtige Richtungsfahrbahn wählt.
    /// Weicht Apples Weg von der direkten Route ab (mehr als 60 m entfernt), kommt in jede Abweichung ein eigener Punkt:
    /// So folgt die Route auch kurzen Umleitungen um Baustellen und Sperrungen.
    static func vias(along coordinates: [CLLocationCoordinate2D], avoiding direct: [CLLocationCoordinate2D]) -> [[String: Any]] {
        let count = coordinates.count
        guard count > 2 else { return [] }

        var along: [CLLocationDistance] = [0]
        for i in 1..<count { along.append(along[i - 1] + GeoMath.distance(coordinates[i - 1], coordinates[i])) }
        let total = along[count - 1]

        func via(_ i: Int) -> (at: CLLocationDistance, location: [String: Any]) {
            let from = coordinates[max(i - 1, 0)], to = coordinates[i == 0 ? 1 : i]
            return (along[i], [
                "lat": coordinates[i].latitude,
                "lon": coordinates[i].longitude,
                "type": "through",
                "heading": Int(GeoMath.bearing(from, to).rounded()) % 360,
                "heading_tolerance": 45,
                // Nur Straßen direkt am Punkt: sonst rastet er auf einer parallelen Neben- oder Sackgasse ein.
                "radius": 20,
            ])
        }

        // Abweichungen: zusammenhängende Abschnitte weit weg von der direkten Route, je ein Punkt in der Mitte.
        var detours: [(at: CLLocationDistance, location: [String: Any])] = []
        if direct.count > 1 {
            let directPoints = direct.map(MKMapPoint.init)
            var runStart: Int?
            for i in 0..<count {
                let off = GeoMath.distance(from: MKMapPoint(coordinates[i]), to: directPoints) > 60
                if off, runStart == nil { runStart = i }
                if (!off || i == count - 1), let start = runStart {
                    let end = off ? i : i - 1
                    let middle = (start + end) / 2
                    if along[middle] > 30, total - along[middle] > 30 { detours.append(via(middle)) }
                    runStart = nil
                }
            }
        }

        // Gleichmäßige Punkte, nicht zu nah an Start, Ziel und den Abweichungspunkten.
        var regular: [(at: CLLocationDistance, location: [String: Any])] = []
        if total > spacing * 1.5 {
            var nextMark = spacing
            for i in 1..<count where along[i] >= nextMark && total - along[i] > 400 {
                nextMark = along[i] + spacing
                if detours.contains(where: { abs($0.at - along[i]) < 300 }) { continue }
                regular.append(via(i))
            }
        }
        // Höchstens 20 (der Server nimmt 25 Orte); Abweichungen gehen vor.
        let chosen = Array(detours.prefix(20)) + Array(regular.prefix(max(0, 20 - detours.count)))
        return chosen.sorted { $0.at < $1.at }.map(\.location)
    }

    /// Gilt die Route mit Apples Vorgabe?
    /// - Sie muss Apples eigenem Weg entsprechen (nicht spürbar länger), sonst ist ein Durchfahrtspunkt auf der falschen
    ///   Fahrbahn gelandet (Schleifen), und darf nicht öfter wenden als die direkte Route.
    /// - Ohne Sonderrechte: Ist sie länger als die direkte Route, gilt sie trotzdem, wenn Apple selbst einen Umweg
    ///   fährt: Dann umfährt Apple eine Sperrung, Baustelle oder einen Stau (vorher wurde genau das verworfen).
    /// - Mit Sonderrechten folgt die Route Apple nur bei deutlichem Umweg (dann ist vorn etwas gesperrt); sonst bleibt
    ///   die schnellere Route mit Sonderrechten.
    func accepts(_ guided: OSRMRoute, comparedTo direct: OSRMRoute, specialRights: Bool = false) -> Bool {
        if guided.uTurns > direct.uTurns { return false }
        guard guided.distance <= distance * 1.10 + 120 else { return false }
        if specialRights { return distance > direct.distance * 1.35 + 300 }
        return guided.distance <= direct.distance * 1.10 + 120 || distance >= direct.distance * 1.05
    }
}
