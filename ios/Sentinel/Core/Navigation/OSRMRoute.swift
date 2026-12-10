import CoreLocation
import Foundation

/// Erste Route einer Antwort im OSRM-Format (so liefert der eigene Server Valhallas Routen an den Navigationskern).
/// Reine Auswertung ohne Netz, getestet in `OSRMRouteTests`.
struct OSRMRoute {
    var distance: CLLocationDistance
    var duration: TimeInterval
    /// Linienzug der Route.
    var coordinates: [CLLocationCoordinate2D]
    /// Anzahl der Wendemanöver (Richtung „uturn“).
    var uTurns: Int

    init(distance: CLLocationDistance, duration: TimeInterval, coordinates: [CLLocationCoordinate2D] = [], uTurns: Int = 0) {
        self.distance = distance
        self.duration = duration
        self.coordinates = coordinates
        self.uTurns = uTurns
    }

    /// `nil`, wenn die Antwort keine Route mit Länge enthält.
    init?(_ data: Data) {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let route = (json["routes"] as? [[String: Any]])?.first,
              let distance = route["distance"] as? Double else { return nil }
        self.distance = distance
        duration = route["duration"] as? Double ?? 0
        coordinates = Self.coordinates(route["geometry"])
        let legs = route["legs"] as? [[String: Any]] ?? []
        uTurns = legs.reduce(0) { count, leg in
            let steps = leg["steps"] as? [[String: Any]] ?? []
            return count + steps.filter { step in
                let maneuver = step["maneuver"] as? [String: Any]
                return (maneuver?["modifier"] as? String) == "uturn" || ((maneuver?["type"] as? String)?.contains("uturn") ?? false)
            }.count
        }
    }

    /// Polyline mit sechs Nachkommastellen oder GeoJSON.
    private static func coordinates(_ geometry: Any?) -> [CLLocationCoordinate2D] {
        if let encoded = geometry as? String { return decodePolyline6(encoded) }
        if let json = geometry as? [String: Any], let points = json["coordinates"] as? [[Double]] {
            return points.compactMap { $0.count >= 2 ? CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) : nil }
        }
        return []
    }

    static func decodePolyline6(_ encoded: String) -> [CLLocationCoordinate2D] {
        let bytes = Array(encoded.utf8)
        var index = 0, lat = 0, lon = 0
        var result: [CLLocationCoordinate2D] = []
        func next() -> Int? {
            var value = 0, shift = 0
            while index < bytes.count {
                let byte = Int(bytes[index]) - 63
                index += 1
                value |= (byte & 0x1f) << shift
                shift += 5
                if byte < 0x20 { return (value & 1) != 0 ? ~(value >> 1) : value >> 1 }
            }
            return nil
        }
        while index < bytes.count {
            guard let dLat = next(), let dLon = next() else { break }
            lat += dLat
            lon += dLon
            result.append(CLLocationCoordinate2D(latitude: Double(lat) / 1e6, longitude: Double(lon) / 1e6))
        }
        return result
    }
}
