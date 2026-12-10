import CoreLocation
import MapKit

/// Gemeinsame Geometrie für Routen (Abstände, Richtungen).
enum GeoMath {
    /// Kürzester Abstand eines Punkts zu einem Linienzug in Metern.
    static func distance(from p: MKMapPoint, to line: [MKMapPoint]) -> CLLocationDistance {
        var best = CLLocationDistance.greatestFiniteMagnitude
        guard line.count > 1 else { return line.first.map { p.distance(to: $0) } ?? best }
        for i in 1..<line.count {
            let a = line[i - 1], b = line[i]
            let dx = b.x - a.x, dy = b.y - a.y
            let l2 = dx * dx + dy * dy
            let t = l2 > 0 ? min(max(((p.x - a.x) * dx + (p.y - a.y) * dy) / l2, 0), 1) : 0
            best = min(best, p.distance(to: MKMapPoint(x: a.x + dx * t, y: a.y + dy * t)))
        }
        return best
    }

    static func distance(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> CLLocationDistance {
        CLLocation(latitude: a.latitude, longitude: a.longitude).distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    static func bearing(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        return (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }
}
