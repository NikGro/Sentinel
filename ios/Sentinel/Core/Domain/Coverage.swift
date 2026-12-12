import Foundation

// Abdeckung der Standortspur: welcher Bereich wie oft eingesehen wurde.
//
// Statt einer dünnen Linie zählt ein feines Raster (4 m), wie oft jede Stelle in einem Band von 30 m Breite um den
// gefahrenen Weg berührt wurde. Eine neue Durchfahrt zählt erst, wenn die Stelle zwischendurch mindestens 60 m
// Fahrstrecke lang nicht berührt wurde: Stehenbleiben, Abbiegen oder GPS-Zittern zählen nicht doppelt, Wenden in der
// Sackgasse und eine zweite Runde schon. Daraus werden Flächen je Stufe (1×, 2×, 3×, 4× und öfter), mit klaren Rändern.

/// Zählraster einer Person. Wächst Punkt für Punkt; frühere Zellen ändern sich nur, wenn man wieder vorbeikommt.
struct CoverageGrid: Sendable {
    /// Kantenlänge einer Zelle in Metern.
    static let cell = 4.0
    /// Halbe Breite des eingesehenen Bereichs.
    static let radius = 15.0
    /// So viele Meter Fahrstrecke ohne Berührung, bis eine Stelle wieder als neue Durchfahrt zählt.
    static let newPassAfter = 60.0
    /// Zellen je Kartenabschnitt (Kantenlänge, 64 × 4 m = 256 m). Beim Fahren wird nur der berührte Abschnitt neu
    /// gezeichnet, nicht die ganze Fläche.
    static let chunk: Int32 = 64
    /// Meter je Grad (fest für Hamburg; die kleine Verzerrung spielt für 4 m keine Rolle).
    static let metersPerLat = 110_540.0
    static let metersPerLon = 111_320.0 * cos(53.5 * Double.pi / 180)

    struct Entry: Sendable {
        var count: Int32
        /// Fahrstrecke bei der letzten Berührung.
        var last: Double
    }

    private(set) var cells: [Int64: Entry] = [:]
    /// Abschnitte, in denen sich seit dem letzten Abholen etwas geändert hat.
    private(set) var dirty: Set<Int64> = []
    private(set) var firstDate: Date?
    private(set) var lastDate: Date?
    private var along = 0.0
    private var previous: (x: Double, y: Double, date: Date)?

    /// Zellen im Kreis um die Mitte (vorberechnet).
    private static let disk: [(Int32, Int32)] = {
        let r = Int32((radius / cell).rounded(.up))
        var result: [(Int32, Int32)] = []
        for dx in -r...r {
            for dy in -r...r where (Double(dx) * cell) * (Double(dx) * cell) + (Double(dy) * cell) * (Double(dy) * cell) <= radius * radius {
                result.append((dx, dy))
            }
        }
        return result
    }()

    static func key(_ x: Int32, _ y: Int32) -> Int64 { Int64(x) << 32 | Int64(UInt32(bitPattern: y)) }
    static func unkey(_ key: Int64) -> (x: Int32, y: Int32) { (Int32(truncatingIfNeeded: key >> 32), Int32(truncatingIfNeeded: key)) }
    static func chunkKey(_ x: Int32, _ y: Int32) -> Int64 {
        key(Int32((Double(x) / Double(chunk)).rounded(.down)), Int32((Double(y) / Double(chunk)).rounded(.down)))
    }

    /// Punkt in Metern (feste Abbildung).
    static func meters(_ point: GeoPoint) -> (x: Double, y: Double) { (point.lon * metersPerLon, point.lat * metersPerLat) }
    /// Rasterecke zurück in Koordinaten.
    static func geo(cornerX x: Int32, y: Int32) -> GeoPoint {
        GeoPoint(lat: Double(y) * cell / metersPerLat, lon: Double(x) * cell / metersPerLon)
    }

    /// Neue Punkte anhängen (zeitlich nach den bisherigen; ältere werden übersprungen).
    mutating func add(_ punkte: [SpurPunkt]) {
        for punkt in punkte {
            if let lastDate, punkt.date <= lastDate { continue }
            if firstDate == nil { firstDate = punkt.date }
            lastDate = punkt.date
            let p = Self.meters(punkt.point)
            guard let prev = previous else {
                previous = (p.x, p.y, punkt.date)
                stamp(p.x, p.y)
                continue
            }
            let dx = p.x - prev.x, dy = p.y - prev.y
            let length = (dx * dx + dy * dy).squareRoot()
            // Lücke (lange ohne Daten und weit bewegt, wie bei der Spur): nicht dazwischen einfärben.
            let gap = punkt.date.timeIntervalSince(prev.date) > Spur.gapSeconds && length > Spur.gapMeters
            if gap || length < 0.01 {
                along += length
                stamp(p.x, p.y)
            } else {
                // Alle 2 m entlang des Stücks stempeln (halbe Zelle, damit keine Lücken entstehen).
                let steps = max(1, Int((length / (Self.cell / 2)).rounded(.up)))
                var lastCenter: Int64?
                for i in 1...steps {
                    let f = Double(i) / Double(steps)
                    along += length / Double(steps)
                    let x = prev.x + dx * f, y = prev.y + dy * f
                    let center = Self.key(Int32((x / Self.cell).rounded(.down)), Int32((y / Self.cell).rounded(.down)))
                    if center == lastCenter, i < steps { continue }
                    lastCenter = center
                    stamp(x, y)
                }
            }
            previous = (p.x, p.y, punkt.date)
        }
    }

    private mutating func stamp(_ x: Double, _ y: Double) {
        let cx = Int32((x / Self.cell).rounded(.down)), cy = Int32((y / Self.cell).rounded(.down))
        for (dx, dy) in Self.disk {
            let k = Self.key(cx + dx, cy + dy)
            if var entry = cells[k] {
                if along - entry.last > Self.newPassAfter {
                    entry.count += 1
                    dirty.insert(Self.chunkKey(cx + dx, cy + dy))
                }
                entry.last = along
                cells[k] = entry
            } else {
                cells[k] = Entry(count: 1, last: along)
                dirty.insert(Self.chunkKey(cx + dx, cy + dy))
            }
        }
    }

    /// Geänderte Abschnitte abholen (danach gelten sie als gezeichnet).
    mutating func takeDirty() -> Set<Int64> {
        defer { dirty = [] }
        return dirty
    }
}

/// Eine Fläche einer Stufe: Außenrand und Löcher, in Koordinaten.
struct CoveragePiece: Identifiable, Sendable {
    let id: String
    /// 1 bis 4 (4 = viermal und öfter).
    let level: Int
    let outer: [GeoPoint]
    let holes: [[GeoPoint]]
}

/// Umrisse aus Rasterzellen (genaue Kanten, sodass benachbarte Stufen lückenlos aneinanderstoßen).
enum CoverageOutline {
    /// Ringe aus Rasterecken: außen gegen den Uhrzeigersinn, Löcher im Uhrzeigersinn.
    static func rings(_ cells: Set<Int64>) -> [[(x: Int32, y: Int32)]] {
        // Kanten so gerichtet, dass die Fläche links liegt.
        var edges: [Int64: [Int64]] = [:]
        func add(_ ax: Int32, _ ay: Int32, _ bx: Int32, _ by: Int32) {
            edges[CoverageGrid.key(ax, ay), default: []].append(CoverageGrid.key(bx, by))
        }
        for k in cells {
            let (x, y) = CoverageGrid.unkey(k)
            if !cells.contains(CoverageGrid.key(x, y - 1)) { add(x, y, x + 1, y) }
            if !cells.contains(CoverageGrid.key(x + 1, y)) { add(x + 1, y, x + 1, y + 1) }
            if !cells.contains(CoverageGrid.key(x, y + 1)) { add(x + 1, y + 1, x, y + 1) }
            if !cells.contains(CoverageGrid.key(x - 1, y)) { add(x, y + 1, x, y) }
        }
        var rings: [[(x: Int32, y: Int32)]] = []
        while let start = edges.first(where: { !$0.value.isEmpty }) {
            var ring: [(x: Int32, y: Int32)] = []
            var from = start.key
            var to = edges[from]!.removeLast()
            ring.append(CoverageGrid.unkey(from))
            while true {
                let a = CoverageGrid.unkey(from), b = CoverageGrid.unkey(to)
                if to == start.key { break }
                ring.append(b)
                guard var next = edges[to], !next.isEmpty else { break }
                // Berühren sich zwei Zellen nur an einer Ecke, links abbiegen: Die Flächen bleiben getrennte Ringe.
                let dir = (b.x - a.x, b.y - a.y)
                let left = (-dir.1, dir.0)
                let pick = next.firstIndex { n in
                    let c = CoverageGrid.unkey(n)
                    return (c.x - b.x, c.y - b.y) == left
                } ?? next.firstIndex { n in
                    let c = CoverageGrid.unkey(n)
                    return (c.x - b.x, c.y - b.y) == dir
                } ?? 0
                let chosen = next.remove(at: pick)
                edges[to] = next
                from = to
                to = chosen
            }
            if edges[start.key]?.isEmpty == true { edges[start.key] = nil }
            rings.append(simplify(ring))
        }
        return rings.filter { $0.count >= 4 }
    }

    /// Punkte auf geraden Strecken weglassen.
    static func simplify(_ ring: [(x: Int32, y: Int32)]) -> [(x: Int32, y: Int32)] {
        guard ring.count > 3 else { return ring }
        var result: [(x: Int32, y: Int32)] = []
        for i in ring.indices {
            let a = ring[(i + ring.count - 1) % ring.count], b = ring[i], c = ring[(i + 1) % ring.count]
            let cross = Int64(b.x - a.x) * Int64(c.y - b.y) - Int64(b.y - a.y) * Int64(c.x - b.x)
            if cross != 0 { result.append(b) }
        }
        return result
    }

    /// Doppelte Fläche (positiv = gegen den Uhrzeigersinn).
    static func area2(_ ring: [(x: Int32, y: Int32)]) -> Int64 {
        var sum: Int64 = 0
        for i in ring.indices {
            let a = ring[i], b = ring[(i + 1) % ring.count]
            sum += Int64(a.x) * Int64(b.y) - Int64(b.x) * Int64(a.y)
        }
        return sum
    }

    static func contains(_ ring: [(x: Int32, y: Int32)], _ px: Double, _ py: Double) -> Bool {
        var inside = false
        var j = ring.count - 1
        for i in ring.indices {
            let xi = Double(ring[i].x), yi = Double(ring[i].y), xj = Double(ring[j].x), yj = Double(ring[j].y)
            if (yi > py) != (yj > py), px < (xj - xi) * (py - yi) / (yj - yi) + xi { inside.toggle() }
            j = i
        }
        return inside
    }

    /// Flächen mit ihren Löchern.
    static func polygons(_ cells: Set<Int64>) -> [(outer: [(x: Int32, y: Int32)], holes: [[(x: Int32, y: Int32)]])] {
        let all = rings(cells)
        var outers = all.filter { area2($0) > 0 }.map { (outer: $0, holes: [[(x: Int32, y: Int32)]](), area: area2($0)) }
        for hole in all where area2(hole) < 0 {
            // Prüfpunkt knapp neben der ersten Kante, auf der Seite der Fläche (links der Kante).
            let a = hole[0], b = hole[1]
            let mx = (Double(a.x) + Double(b.x)) / 2, my = (Double(a.y) + Double(b.y)) / 2
            let dx = Double(b.x - a.x), dy = Double(b.y - a.y)
            let length = max((dx * dx + dy * dy).squareRoot(), 1)
            let px = mx - dy / length * 0.25, py = my + dx / length * 0.25
            if let index = outers.indices.filter({ contains(outers[$0].outer, px, py) }).min(by: { outers[$0].area < outers[$1].area }) {
                outers[index].holes.append(hole)
            }
        }
        return outers.map { ($0.outer, $0.holes) }
    }
}

/// Rechnet die Abdeckung im Hintergrund und merkt sich die Flächen je Abschnitt: Neu gerechnet wird nur, was sich
/// geändert hat; unveränderte Flächen behalten ihre Kennung (die Karte zeichnet sie dann nicht neu).
actor CoverageEngine {
    private var grids: [String: CoverageGrid] = [:]
    /// Flächen je Gruppe (eine Person oder das ganze Team) und Abschnitt.
    private var pieces: [String: [Int64: [CoveragePiece]]] = [:]
    private var team = false
    private var version = 0

    /// Spuren je Person (Schlüssel) mit allen Punkten; `team`: alle zusammenzählen statt je Person.
    func update(_ tracks: [(key: String, punkte: [SpurPunkt])], team: Bool) -> [CoveragePiece] {
        let keys = Set(tracks.map(\.key))
        var changed: [String: Set<Int64>] = [:]
        var rebuild = team != self.team || Set(grids.keys) != keys
        self.team = team
        for key in grids.keys where !keys.contains(key) { grids[key] = nil }
        for track in tracks {
            var grid = grids[track.key] ?? CoverageGrid()
            // Anderer Anfang (Zeitraum geändert, Spur neu): von vorn rechnen.
            if let first = grid.firstDate, track.punkte.first.map({ $0.date != first }) ?? true {
                grid = CoverageGrid()
                rebuild = true
            }
            grid.add(track.punkte)
            changed[track.key] = grid.takeDirty()
            grids[track.key] = grid
        }
        if rebuild { pieces = [:] }
        let groups: [(name: String, members: [String])] = team ? [("team", keys.sorted())] : keys.sorted().map { ($0, [$0]) }
        for group in groups {
            var cache = pieces[group.name] ?? [:]
            let members = group.members.compactMap { grids[$0] }
            let dirty: Set<Int64> = rebuild || cache.isEmpty
                ? Set(members.flatMap { $0.cells.keys.map { k in let c = CoverageGrid.unkey(k); return CoverageGrid.chunkKey(c.x, c.y) } })
                : group.members.reduce(into: Set<Int64>()) { $0.formUnion(changed[$1] ?? []) }
            for chunk in dirty {
                cache[chunk] = build(chunk: chunk, members: members, group: group.name)
            }
            pieces[group.name] = cache
        }
        return pieces.values.flatMap { $0.values.flatMap { $0 } }
    }

    private func build(chunk: Int64, members: [CoverageGrid], group: String) -> [CoveragePiece] {
        let (cx, cy) = CoverageGrid.unkey(chunk)
        let n = CoverageGrid.chunk
        var levels: [Int: Set<Int64>] = [:]
        for x in (cx * n)..<((cx + 1) * n) {
            for y in (cy * n)..<((cy + 1) * n) {
                let k = CoverageGrid.key(x, y)
                let count = members.reduce(0) { $0 + Int($1.cells[k]?.count ?? 0) }
                if count > 0 { levels[min(count, 4), default: []].insert(k) }
            }
        }
        version += 1
        var result: [CoveragePiece] = []
        for (level, cells) in levels.sorted(by: { $0.key < $1.key }) {
            for (i, polygon) in CoverageOutline.polygons(cells).enumerated() {
                result.append(CoveragePiece(
                    id: "\(group)|\(chunk)|\(level)|\(i)|\(version)",
                    level: level,
                    outer: polygon.outer.map { CoverageGrid.geo(cornerX: $0.x, y: $0.y) },
                    holes: polygon.holes.map { $0.map { CoverageGrid.geo(cornerX: $0.x, y: $0.y) } }
                ))
            }
        }
        return result
    }
}
