import Foundation

// Abdeckung der Standortspur: welcher Bereich wie oft eingesehen wurde.
//
// Statt einer dünnen Linie zeigt die Karte den eingesehenen Bereich, 30 m breit um den gefahrenen Weg, als Fläche mit
// runden Rändern. Gezählt wird, wie oft eine Stelle berührt wurde; eine neue Durchfahrt zählt erst, wenn die Stelle
// zwischendurch mindestens 60 m Fahrstrecke lang nicht berührt wurde. Stehenbleiben, Abbiegen oder GPS-Zittern zählen
// so nicht doppelt, Wenden in der Sackgasse und eine zweite Runde schon.
//
// Form: Der Weg wird alle 2 m abgetastet; jede Stufe (1×, 2×, 3×, 4× und öfter) ist die Fläche im Abstand von 15 m um
// alle Abtastpunkte mit mindestens dieser Häufigkeit. Ihr Rand wird aus einem Abstandsfeld (Raster 2 m) als glatte
// Linie berechnet (Marching Squares), daher rund und ohne Treppen.

/// Weg und Zählung einer Person. Wächst Punkt für Punkt; frühere Teile ändern sich nur, wenn man wieder vorbeikommt.
struct CoverageTrail: Sendable {
    /// Abstand der Abtastpunkte und Rasterweite in Metern.
    static let spacing = 2.0
    /// Halbe Breite des eingesehenen Bereichs.
    static let radius = 15.0
    /// So viele Meter Fahrstrecke ohne Berührung, bis eine Stelle wieder als neue Durchfahrt zählt.
    static let newPassAfter = 60.0
    /// Rasterfelder je Kartenabschnitt (Kantenlänge, 64 × 2 m = 128 m). Neu gezeichnet wird nur, was sich geändert hat.
    static let chunk: Int32 = 64
    /// Reichweite eines Abtastpunkts beim Rechnen des Rands (etwas mehr als der Radius).
    static let reach = radius + 2 * spacing
    /// Meter je Grad (fest für Hamburg; die kleine Verzerrung spielt hier keine Rolle).
    static let metersPerLat = 110_540.0
    static let metersPerLon = 111_320.0 * cos(53.5 * Double.pi / 180)
    /// Kantenlänge der Suchfächer für Abtastpunkte.
    static let bucket = 16.0

    struct Entry: Sendable {
        var count: Int32
        /// Fahrstrecke bei der letzten Berührung.
        var last: Double
    }

    struct Sample: Sendable {
        let x: Double
        let y: Double
        /// Zählfeld, in dem der Punkt liegt.
        let cell: Int64
    }

    /// Durchfahrten je Zählfeld (2 m).
    private(set) var counts: [Int64: Entry] = [:]
    private(set) var samples: [Sample] = []
    private var buckets: [Int64: [Int32]] = [:]
    /// Abschnitte, in denen sich seit dem letzten Abholen etwas geändert hat.
    private(set) var dirty: Set<Int64> = []
    private(set) var firstDate: Date?
    private(set) var lastDate: Date?
    private var along = 0.0
    private var previous: (x: Double, y: Double, date: Date)?

    /// Zählfelder im Kreis um die Mitte (vorberechnet).
    private static let disk: [(Int32, Int32)] = {
        let r = Int32((radius / spacing).rounded(.up))
        var result: [(Int32, Int32)] = []
        for dx in -r...r {
            for dy in -r...r where (Double(dx) * spacing) * (Double(dx) * spacing) + (Double(dy) * spacing) * (Double(dy) * spacing) <= radius * radius {
                result.append((dx, dy))
            }
        }
        return result
    }()

    static func key(_ x: Int32, _ y: Int32) -> Int64 { Int64(x) << 32 | Int64(UInt32(bitPattern: y)) }
    static func unkey(_ key: Int64) -> (x: Int32, y: Int32) { (Int32(truncatingIfNeeded: key >> 32), Int32(truncatingIfNeeded: key)) }
    static func floorIndex(_ value: Double, _ step: Double) -> Int32 { Int32((value / step).rounded(.down)) }
    static func cell(_ x: Double, _ y: Double) -> Int64 { key(floorIndex(x, spacing), floorIndex(y, spacing)) }

    /// Punkt in Metern (feste Abbildung).
    static func meters(_ point: GeoPoint) -> (x: Double, y: Double) { (point.lon * metersPerLon, point.lat * metersPerLat) }
    static func geo(x: Double, y: Double) -> GeoPoint { GeoPoint(lat: y / metersPerLat, lon: x / metersPerLon) }

    /// Neue Punkte anhängen (zeitlich nach den bisherigen; ältere werden übersprungen).
    mutating func add(_ punkte: [SpurPunkt]) {
        for punkt in punkte {
            if let lastDate, punkt.date <= lastDate { continue }
            if firstDate == nil { firstDate = punkt.date }
            lastDate = punkt.date
            let p = Self.meters(punkt.point)
            guard let prev = previous else {
                previous = (p.x, p.y, punkt.date)
                sample(p.x, p.y)
                continue
            }
            let dx = p.x - prev.x, dy = p.y - prev.y
            let length = (dx * dx + dy * dy).squareRoot()
            // Lücke (lange ohne Daten und weit bewegt, wie bei der Spur): nicht dazwischen einfärben.
            let gap = punkt.date.timeIntervalSince(prev.date) > Spur.gapSeconds && length > Spur.gapMeters
            if gap || length < 0.01 {
                along += length
                sample(p.x, p.y)
            } else {
                let steps = max(1, Int((length / Self.spacing).rounded(.up)))
                for i in 1...steps {
                    let f = Double(i) / Double(steps)
                    along += length / Double(steps)
                    sample(prev.x + dx * f, prev.y + dy * f)
                }
            }
            previous = (p.x, p.y, punkt.date)
        }
    }

    /// Abtastpunkt aufnehmen und die Felder im Umkreis zählen.
    private mutating func sample(_ x: Double, _ y: Double) {
        let cx = Self.floorIndex(x, Self.spacing), cy = Self.floorIndex(y, Self.spacing)
        for (dx, dy) in Self.disk {
            let k = Self.key(cx + dx, cy + dy)
            var changed = false
            if var entry = counts[k] {
                if along - entry.last > Self.newPassAfter {
                    entry.count += 1
                    changed = true
                }
                entry.last = along
                counts[k] = entry
            } else {
                counts[k] = Entry(count: 1, last: along)
                changed = true
            }
            if changed {
                // Andere Häufigkeit ändert den Rand im Umkreis der Abtastpunkte in diesem Feld.
                markDirty((Double(cx + dx) + 0.5) * Self.spacing, (Double(cy + dy) + 0.5) * Self.spacing, margin: Self.reach + Self.spacing)
            }
        }
        let index = Int32(samples.count)
        samples.append(Sample(x: x, y: y, cell: Self.key(cx, cy)))
        buckets[Self.key(Self.floorIndex(x, Self.bucket), Self.floorIndex(y, Self.bucket)), default: []].append(index)
        markDirty(x, y, margin: Self.reach)
    }

    private mutating func markDirty(_ x: Double, _ y: Double, margin: Double) {
        let size = Double(Self.chunk) * Self.spacing
        for cx in Self.floorIndex(x - margin, size)...Self.floorIndex(x + margin, size) {
            for cy in Self.floorIndex(y - margin, size)...Self.floorIndex(y + margin, size) {
                dirty.insert(Self.key(cx, cy))
            }
        }
    }

    /// Abtastpunkte im Rechteck (Meter).
    func samples(minX: Double, maxX: Double, minY: Double, maxY: Double) -> [Sample] {
        var result: [Sample] = []
        for bx in Self.floorIndex(minX, Self.bucket)...Self.floorIndex(maxX, Self.bucket) {
            for by in Self.floorIndex(minY, Self.bucket)...Self.floorIndex(maxY, Self.bucket) {
                for index in buckets[Self.key(bx, by)] ?? [] {
                    let s = samples[Int(index)]
                    if s.x >= minX, s.x <= maxX, s.y >= minY, s.y <= maxY { result.append(s) }
                }
            }
        }
        return result
    }

    /// Alle Abschnitte, in denen etwas liegt.
    var allChunks: Set<Int64> {
        let size = Double(Self.chunk) * Self.spacing
        var result = Set<Int64>()
        for s in samples {
            for cx in Self.floorIndex(s.x - Self.reach, size)...Self.floorIndex(s.x + Self.reach, size) {
                for cy in Self.floorIndex(s.y - Self.reach, size)...Self.floorIndex(s.y + Self.reach, size) {
                    result.insert(Self.key(cx, cy))
                }
            }
        }
        return result
    }

    /// Geänderte Abschnitte abholen (danach gelten sie als gezeichnet).
    mutating func takeDirty() -> Set<Int64> {
        defer { dirty = [] }
        return dirty
    }
}

/// Eine Fläche einer Stufe: Außenrand und Löcher, in Koordinaten. Die Stufen liegen übereinander (Stufe 2 über 1 usw.).
struct CoveragePiece: Identifiable, Sendable {
    let id: String
    /// 1 bis 4 (4 = viermal und öfter).
    let level: Int
    let outer: [GeoPoint]
    let holes: [[GeoPoint]]
}

/// Glatter Rand aus einem Abstandsfeld (Marching Squares).
enum CoverageOutline {
    typealias Ring = [(x: Double, y: Double)]

    /// Ringe der Fläche, in der das Feld negativ ist. `field`: (n+1)×(n+1) Werte an den Rasterecken, Index `i * (n+1) + j`
    /// (i nach Osten, j nach Norden). Außen gegen den Uhrzeigersinn, Löcher im Uhrzeigersinn; Einheit: Rasterecken.
    static func rings(_ field: [Float], n: Int) -> [Ring] {
        let w = n + 1
        func v(_ i: Int, _ j: Int) -> Float { field[i * w + j] }
        func horizontal(_ i: Int, _ j: Int) -> Int { (i * w + j) * 2 }
        func vertical(_ i: Int, _ j: Int) -> Int { (i * w + j) * 2 + 1 }
        // Je Kante, auf der der Rand eine Zelle verlässt, die Kante, auf der er weitergeht (Fläche links).
        var next: [Int: Int] = [:]
        for i in 0..<n {
            for j in 0..<n {
                let values = [v(i, j), v(i + 1, j), v(i + 1, j + 1), v(i, j + 1)]
                let inside = values.map { $0 < 0 }
                if !inside.contains(false) || !inside.contains(true) { continue }
                // Kanten gegen den Uhrzeigersinn: unten, rechts, oben, links.
                let edges = [horizontal(i, j), vertical(i + 1, j), horizontal(i, j + 1), vertical(i, j)]
                var order: [(edge: Int, exits: Bool)] = []
                for k in 0..<4 where inside[k] != inside[(k + 1) % 4] { order.append((edges[k], inside[k])) }
                // Sattel (zwei Ecken innen, gegenüber): Die Mitte entscheidet, ob die Flächen verbunden sind.
                let center = values.reduce(0, +) < 0
                for (index, crossing) in order.enumerated() where crossing.exits {
                    let target: Int
                    if order.count == 2 {
                        target = order[(index + 1) % 2].edge
                    } else {
                        target = order[(index + (center ? 1 : order.count - 1)) % order.count].edge
                    }
                    next[crossing.edge] = target
                }
            }
        }
        func point(_ edge: Int) -> (x: Double, y: Double) {
            let base = edge / 2, i = base / w, j = base % w
            if edge % 2 == 0 {
                let a = v(i, j), b = v(i + 1, j)
                return (Double(i) + Double(a / (a - b)), Double(j))
            }
            let a = v(i, j), b = v(i, j + 1)
            return (Double(i), Double(j) + Double(a / (a - b)))
        }
        var seen = Set<Int>()
        var result: [Ring] = []
        for start in next.keys where !seen.contains(start) {
            var ring: Ring = []
            var edge = start
            while !seen.contains(edge) {
                seen.insert(edge)
                let p = point(edge)
                if ring.last.map({ abs($0.x - p.x) > 1e-6 || abs($0.y - p.y) > 1e-6 }) ?? true { ring.append(p) }
                guard let following = next[edge] else { break }
                edge = following
            }
            if let first = ring.first, let last = ring.last, ring.count > 1, abs(first.x - last.x) < 1e-6, abs(first.y - last.y) < 1e-6 {
                ring.removeLast()
            }
            if ring.count >= 3 { result.append(ring) }
        }
        return result
    }

    /// Doppelte Fläche (positiv = gegen den Uhrzeigersinn).
    static func area2(_ ring: Ring) -> Double {
        var sum = 0.0
        for i in ring.indices {
            let a = ring[i], b = ring[(i + 1) % ring.count]
            sum += a.x * b.y - b.x * a.y
        }
        return sum
    }

    static func contains(_ ring: Ring, _ px: Double, _ py: Double) -> Bool {
        var inside = false
        var j = ring.count - 1
        for i in ring.indices {
            let a = ring[i], b = ring[j]
            if (a.y > py) != (b.y > py), px < (b.x - a.x) * (py - a.y) / (b.y - a.y) + a.x { inside.toggle() }
            j = i
        }
        return inside
    }

    /// Flächen mit ihren Löchern.
    static func polygons(_ rings: [Ring]) -> [(outer: Ring, holes: [Ring])] {
        var outers = rings.filter { area2($0) > 0 }.map { (outer: $0, holes: [Ring](), area: area2($0)) }
        for hole in rings where area2(hole) < 0 {
            // Prüfpunkt knapp neben der ersten Kante, auf der Seite der Fläche (links der Kante).
            let a = hole[0], b = hole[1]
            let dx = b.x - a.x, dy = b.y - a.y
            let length = max((dx * dx + dy * dy).squareRoot(), 1e-9)
            let px = (a.x + b.x) / 2 - dy / length * 0.01, py = (a.y + b.y) / 2 + dx / length * 0.01
            if let index = outers.indices.filter({ Self.contains(outers[$0].outer, px, py) }).min(by: { outers[$0].area < outers[$1].area }) {
                outers[index].holes.append(hole)
            }
        }
        return outers.map { (outer: $0.outer, holes: $0.holes) }
    }
}

/// Rechnet die Abdeckung im Hintergrund und merkt sich die Flächen je Abschnitt: Neu gerechnet wird nur, was sich
/// geändert hat; unveränderte Flächen behalten ihre Kennung (die Karte zeichnet sie dann nicht neu).
actor CoverageEngine {
    private var tracks: [String: CoverageTrail] = [:]
    /// Flächen je Gruppe (eine Person oder das ganze Team) und Abschnitt.
    private var pieces: [String: [Int64: [CoveragePiece]]] = [:]
    private var team = false
    private var version = 0

    /// Spuren je Person (Schlüssel) mit allen Punkten; `team`: alle zusammenzählen statt je Person.
    func update(_ input: [(key: String, punkte: [SpurPunkt])], team: Bool) -> [CoveragePiece] {
        let keys = Set(input.map(\.key))
        var changed: [String: Set<Int64>] = [:]
        var rebuild = team != self.team || Set(tracks.keys) != keys
        self.team = team
        for key in tracks.keys where !keys.contains(key) { tracks[key] = nil }
        for entry in input {
            var track = tracks[entry.key] ?? CoverageTrail()
            // Anderer Anfang (Zeitraum geändert, Spur neu): von vorn rechnen.
            if let first = track.firstDate, entry.punkte.first.map({ $0.date != first }) ?? true {
                track = CoverageTrail()
                rebuild = true
            }
            track.add(entry.punkte)
            changed[entry.key] = track.takeDirty()
            tracks[entry.key] = track
        }
        if rebuild { pieces = [:] }
        let groups: [(name: String, members: [String])] = team ? [("team", keys.sorted())] : keys.sorted().map { ($0, [$0]) }
        for group in groups {
            var cache = pieces[group.name] ?? [:]
            let members = group.members.compactMap { tracks[$0] }
            let dirty: Set<Int64> = rebuild || cache.isEmpty
                ? members.reduce(into: Set<Int64>()) { $0.formUnion($1.allChunks) }
                : group.members.reduce(into: Set<Int64>()) { $0.formUnion(changed[$1] ?? []) }
            for chunk in dirty {
                cache[chunk] = build(chunk: chunk, members: members, group: group.name)
            }
            pieces[group.name] = cache
        }
        return pieces.values.flatMap { $0.values.flatMap { $0 } }.sorted { $0.level < $1.level }
    }

    private func build(chunk: Int64, members: [CoverageTrail], group: String) -> [CoveragePiece] {
        let (cx, cy) = CoverageTrail.unkey(chunk)
        let n = Int(CoverageTrail.chunk)
        let w = n + 1
        let step = CoverageTrail.spacing
        let x0 = Double(cx) * Double(n) * step, y0 = Double(cy) * Double(n) * step
        let size = Double(n) * step
        let reach = CoverageTrail.reach
        // Kürzester Abstand je Stufe zu einem Abtastpunkt mit mindestens dieser Häufigkeit (begrenzt, damit keine
        // unendlichen Werte in die Randberechnung gehen).
        var distance = [[Float]](repeating: [Float](repeating: 1000, count: w * w), count: 4)
        for member in members {
            for s in member.samples(minX: x0 - reach, maxX: x0 + size + reach, minY: y0 - reach, maxY: y0 + size + reach) {
                let count = members.reduce(0) { $0 + Int($1.counts[s.cell]?.count ?? 0) }
                let level = min(max(count, 1), 4)
                let i0 = max(0, Int(((s.x - reach - x0) / step).rounded(.up))), i1 = min(n, Int(((s.x + reach - x0) / step).rounded(.down)))
                let j0 = max(0, Int(((s.y - reach - y0) / step).rounded(.up))), j1 = min(n, Int(((s.y + reach - y0) / step).rounded(.down)))
                guard i0 <= i1, j0 <= j1 else { continue }
                for i in i0...i1 {
                    let ddx = x0 + Double(i) * step - s.x
                    for j in j0...j1 {
                        let ddy = y0 + Double(j) * step - s.y
                        let d = Float((ddx * ddx + ddy * ddy).squareRoot())
                        let index = i * w + j
                        for l in 0..<level where d < distance[l][index] { distance[l][index] = d }
                    }
                }
            }
        }
        version += 1
        var result: [CoveragePiece] = []
        for l in 0..<4 {
            var field = [Float](repeating: 0, count: w * w)
            var any = false
            for i in 0...n {
                for j in 0...n {
                    // Am Rand des Abschnitts abschneiden: Die Nachbarabschnitte setzen genau dort an.
                    let edge = -Float(min(i, n - i, j, n - j)) * Float(step)
                    let value = max(distance[l][i * w + j] - Float(CoverageTrail.radius), edge)
                    field[i * w + j] = value
                    if value < 0 { any = true }
                }
            }
            guard any else { continue }
            func geo(_ p: (x: Double, y: Double)) -> GeoPoint { CoverageTrail.geo(x: x0 + p.x * step, y: y0 + p.y * step) }
            for (index, polygon) in CoverageOutline.polygons(CoverageOutline.rings(field, n: n)).enumerated() {
                result.append(CoveragePiece(
                    id: "\(group)|\(chunk)|\(l + 1)|\(index)|\(version)",
                    level: l + 1,
                    outer: polygon.outer.map(geo),
                    holes: polygon.holes.map { $0.map(geo) }
                ))
            }
        }
        return result
    }
}

/// Wachsendes Ende der Abdeckung: vom zuletzt gerechneten Punkt bis zum eigenen, gerade gezeichneten Punkt, mehrmals
/// je Sekunde. Form: Band mit rundem Ende, ohne den Kreis, den die gerechnete Fläche am letzten Punkt schon hat (sonst
/// läge die halb durchsichtige Farbe dort doppelt).
enum CoverageTip {
    static func shape(from start: GeoPoint, to end: GeoPoint) -> [GeoPoint]? {
        let a = CoverageTrail.meters(start), b = CoverageTrail.meters(end)
        let dx = b.x - a.x, dy = b.y - a.y
        let length = (dx * dx + dy * dy).squareRoot()
        guard length > 0.3, length < 300 else { return nil }
        let r = CoverageTrail.radius
        let ux = dx / length, uy = dy / length
        let normal = atan2(ux, -uy)
        var points: [GeoPoint] = []
        // Linke Seite nach vorn, rundes Ende um den eigenen Punkt, rechte Seite zurück, dann die Bucht um den Startpunkt.
        let steps = 10
        for k in 0...steps {
            let angle = normal - Double.pi * Double(k) / Double(steps)
            points.append(CoverageTrail.geo(x: b.x + r * cos(angle), y: b.y + r * sin(angle)))
        }
        for k in 0...steps {
            let angle = normal - Double.pi + Double.pi * Double(k) / Double(steps)
            points.append(CoverageTrail.geo(x: a.x + r * cos(angle), y: a.y + r * sin(angle)))
        }
        return points
    }
}
