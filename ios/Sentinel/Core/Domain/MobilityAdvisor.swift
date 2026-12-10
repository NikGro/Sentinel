import Foundation

/// Schlägt nach etwa fünf Minuten passender Bewegung vor, die eigene Fortbewegung umzustellen: zu Fuß, aber schnell
/// unterwegs → „Eingestiegen?“; im Fahrzeug oder ÖPNV, aber in Gehgeschwindigkeit ein Stück weiter → „Ausgestiegen?“.
/// Wer einen Vorschlag ablehnt, bekommt ihn nicht wieder, bis sich die Fortbewegung ändert.
struct MobilityAdvisor {
    enum Suggestion: Equatable {
        case board
        case alight
    }

    struct Sample {
        let date: Date
        let point: GeoPoint
        /// Geschwindigkeit in m/s, wenn bekannt.
        let speed: Double?
    }

    /// So lange muss die Bewegung anhalten.
    static let window: TimeInterval = 5 * 60
    /// Ab hier fährt man (zu Fuß und joggend bleibt man darunter).
    static let ridingSpeed: Double = 5
    /// Darunter geht man (und fährt nicht nur langsam im Stau, siehe Mindeststrecke).
    static let walkingSpeed: Double = 2.5
    static let ridingDistance: Double = 1000
    static let walkingDistance: Double = 150

    private(set) var samples: [Sample] = []
    private var mobility: Fortbewegung?
    /// Abgelehnte bzw. schon gezeigte Vorschläge seit dem letzten Wechsel der Fortbewegung.
    private var done: Set<String> = []

    /// Neue Position aufnehmen und prüfen. Liefert einen Vorschlag höchstens einmal je Fortbewegung.
    mutating func add(_ sample: Sample, mobility current: Fortbewegung) -> Suggestion? {
        if mobility != current {
            mobility = current
            samples.removeAll()
            done.removeAll()
        }
        samples.append(sample)
        samples.removeAll { sample.date.timeIntervalSince($0.date) > Self.window + 60 }
        guard let suggestion = evaluate(mobility: current, now: sample.date), !done.contains(key(suggestion)) else { return nil }
        done.insert(key(suggestion))
        return suggestion
    }

    private func key(_ suggestion: Suggestion) -> String { suggestion == .board ? "board" : "alight" }

    /// Auswertung der letzten fünf Minuten.
    func evaluate(mobility: Fortbewegung, now: Date) -> Suggestion? {
        let recent = samples.filter { now.timeIntervalSince($0.date) <= Self.window }
        guard let first = recent.first, let last = recent.last,
              let oldest = samples.first, now.timeIntervalSince(oldest.date) >= Self.window,
              recent.count >= 5 else { return nil }
        let speeds = recent.compactMap(\.speed)
        let path = zip(recent, recent.dropFirst()).reduce(0) { $0 + $1.0.point.distance(to: $1.1.point) }
        let net = first.point.distance(to: last.point)
        switch mobility {
        case .fuss:
            // Überwiegend schnell und deutlich vom Fleck gekommen.
            let fast = speeds.filter { $0 >= Self.ridingSpeed }.count
            guard !speeds.isEmpty, Double(fast) >= Double(speeds.count) * 0.7, net >= Self.ridingDistance else { return nil }
            return .board
        case .fahrzeug, .oepnv:
            // Durchgehend Gehgeschwindigkeit und dabei ein Stück gegangen; wer im geparkten Auto observiert, bewegt
            // sich nicht und bekommt keinen Vorschlag.
            guard speeds.allSatisfy({ $0 < Self.walkingSpeed }), path >= Self.walkingDistance, net >= Self.walkingDistance / 2 else { return nil }
            return .alight
        }
    }
}
