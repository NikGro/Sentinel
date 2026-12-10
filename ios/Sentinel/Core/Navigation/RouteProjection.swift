import CoreLocation
import MapKit

/// Wo man sich auf der Route befindet.
enum RouteProjection {
    /// Lot des eigenen Orts auf die Route, gesucht ab `from` und höchstens 250 m entlang der Route voraus. Teilstücke
    /// gegen die eigene Fahrtrichtung zählen 40 m schlechter: Bei „in 100 m wenden“ läuft der Rückweg dicht neben dem
    /// Hinweg, die Linie soll trotzdem erst nach vorn zur Wendestelle führen statt direkt nach hinten.
    static func project(_ coordinates: [CLLocationCoordinate2D], from: Int, point p: MKMapPoint, course: CLLocationDirection?) -> (index: Int, point: MKMapPoint, d: Double)? {
        guard coordinates.count > 1, from < coordinates.count - 1 else { return nil }
        var best: (index: Int, point: MKMapPoint, d: Double)?
        var bestScore = Double.greatestFiniteMagnitude
        var along = 0.0
        for i in from..<(coordinates.count - 1) {
            let a = MKMapPoint(coordinates[i]), b = MKMapPoint(coordinates[i + 1])
            let dx = b.x - a.x, dy = b.y - a.y
            let l2 = dx * dx + dy * dy
            let t = l2 > 0 ? min(max(((p.x - a.x) * dx + (p.y - a.y) * dy) / l2, 0), 1) : 0
            let q = MKMapPoint(x: a.x + dx * t, y: a.y + dy * t)
            let d = q.distance(to: p)
            var score = d
            if let course, course >= 0, l2 > 0 {
                let bearing = GeoMath.bearing(coordinates[i], coordinates[i + 1])
                var off = abs(bearing - course).truncatingRemainder(dividingBy: 360)
                if off > 180 { off = 360 - off }
                if off > 100 { score += 40 }
            }
            if score < bestScore {
                bestScore = score
                best = (i, q, d)
            }
            along += a.distance(to: b)
            if along > 250, i > from + 1 { break }
        }
        return best
    }

    /// Rest der Route ab dem eigenen Ort für die Routenlinie: Lot auf die Route (nahe am bisherigen Fortschritt
    /// `progressIndex`), dann `lead` Meter in Fahrtrichtung weiter, damit die Linie unter der Pfeilspitze beginnt statt
    /// unter seiner Mitte. Bewusster Umweg (`docs/ARCHITEKTUR.md`): Der Fortschritt des Navigationskerns springt
    /// zwischen den Stützpunkten, die Linie soll aber ruhig am Pfeil hängen. `nil`, wenn nichts mehr übrig ist.
    static func remaining(_ coordinates: [CLLocationCoordinate2D], progressIndex: Int, here: CLLocationCoordinate2D,
                          course: CLLocationDirection?, lead: CLLocationDistance) -> [CLLocationCoordinate2D]? {
        guard coordinates.count > 1 else { return nil }
        let from = max(0, min(progressIndex, coordinates.count - 2) - 3)
        guard let best = project(coordinates, from: from, point: MKMapPoint(here), course: course) else { return nil }
        var start = best.point
        var index = best.index
        var left = lead
        while left > 0, index + 1 < coordinates.count {
            let next = MKMapPoint(coordinates[index + 1])
            let d = start.distance(to: next)
            if d > left {
                let f = left / d
                start = MKMapPoint(x: start.x + (next.x - start.x) * f, y: start.y + (next.y - start.y) * f)
                break
            }
            left -= d
            start = next
            index += 1
        }
        guard index + 1 < coordinates.count else { return nil }
        return [start.coordinate] + coordinates[(index + 1)...]
    }
}
