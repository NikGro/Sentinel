import Foundation

// Argus Predict: Lagevoraussicht (Kartenobjekt) und Verwaltung der Projekte. Feldnamen wie im Server-Protokoll.

/// Einstellungen und Stand einer Lagevoraussicht. `status`, `meldung`, `zusammenfassung` und `stand` setzt der Server.
struct Voraussicht: Codable, Equatable, Hashable, Sendable {
    enum Ansicht: String, Codable, CaseIterable, Sendable {
        case durchschnitt, spitzen

        var title: String {
            switch self {
            case .durchschnitt: "Durchschnitt"
            case .spitzen: "Spitzenstunden"
            }
        }
    }

    var projekt: String
    /// Zeitraum als Kalendertage (JJJJ-MM-TT), höchstens 10 Tage.
    var von: String
    var bis: String
    /// Tägliches Zeitfenster in vollen Stunden, `bisStunde` 24 heißt bis Mitternacht.
    var vonStunde: Int
    var bisStunde: Int
    var ansicht: Ansicht
    /// Anzahl der Kacheln (Durchschnitt) bzw. Spitzenstunden.
    var anzahl: Int
    var status: String?
    var meldung: String?
    var zusammenfassung: String?
    var stand: String?

    static let maxDays = 10
    /// So viele zurückliegende Tage hält Argus im Vorrat (Ringspeicher).
    static let pastDays = 28

    static func day(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }

    static func date(_ day: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// Vorgabe für eine neue Lagevoraussicht: heute, ganzer Tag, 20 Kacheln im Durchschnitt.
    static func standard(projekt: String = "") -> Voraussicht {
        let today = day(.now)
        return Voraussicht(projekt: projekt, von: today, bis: today, vonStunde: 0, bisStunde: 24, ansicht: .durchschnitt, anzahl: 20)
    }

    var isComputing: Bool { status == nil || status == "rechnet" }
    var failed: Bool { status == "fehler" }

    /// Kurzbeschreibung der Einstellungen, z. B. „Fr 11.12. 20 Uhr – Sa 12.12. 6 Uhr, Durchschnitt, 20 Kacheln“.
    /// Der Zeitraum läuft durchgehend vom Beginn bis zum Ende.
    var settingsText: String {
        let format = Date.FormatStyle().weekday(.abbreviated).day(.twoDigits).month(.twoDigits).locale(Format.locale)
        let from = Self.date(von).map { $0.formatted(format) } ?? von
        let to = Self.date(bis).map { $0.formatted(format) } ?? bis
        let period: String
        if vonStunde == 0, bisStunde == 24 {
            period = von == bis ? from : "\(from) – \(to)"
        } else if von == bis {
            period = "\(from), \(vonStunde)–\(bisStunde) Uhr"
        } else {
            period = "\(from) \(vonStunde) Uhr – \(to) \(bisStunde) Uhr"
        }
        return "\(period), \(ansicht.title), \(anzahl) Kacheln"
    }
}

enum ArgusTrainingGoal: String, Sendable {
    /// Neues Modell, Falldaten werden ersetzt.
    case neu
    /// Vorhandenes Modell mit neuen Fällen weitertrainieren, Falldaten werden angehängt.
    case weiter
}

/// Wann das Training aufhört: nach `geduld` Versuchen ohne `minVerbesserungProzent` Verbesserung oder nach `minuten`.
struct ArgusStopRules: Codable, Equatable, Sendable {
    var geduld: Int
    var minVerbesserungProzent: Double
    var minuten: Double
}

struct ArgusProjectChoices: Decodable, Sendable {
    struct Project: Decodable, Identifiable, Hashable, Sendable {
        let name: String
        let beschreibung: String
        let trainiertBis: String
        let tage: [String]
        var id: String { name }
    }

    let verfuegbar: Bool
    let projekte: [Project]
    let fehler: String?
}

struct ArgusModelInfo: Decodable, Hashable, Sendable {
    let trainiertBis: String?
    let faelle: Int?
    let erstellt: String?
    let runden: Int?
    let merkmale: Int?
    let variante: String?
}

struct ArgusForecastInfo: Decodable, Hashable, Sendable {
    let erzeugt: String?
    let tage: [String]?
    let veraltet: Bool?
}

struct ArgusProjectSummary: Decodable, Identifiable, Hashable, Sendable {
    let name: String
    let beschreibung: String?
    let modell: ArgusModelInfo?
    let vorhersage: ArgusForecastInfo?
    let faelleVorhanden: Bool?
    let gebiet: ArgusArea?
    var id: String { name }
}

/// Gebiet eines Projekts: aus den Falldaten (äußerste Fälle bilden den Rand) oder das bisherige Gebiet (PK 35).
struct ArgusArea: Decodable, Hashable, Sendable {
    let name: String
    let kacheln: Int?
    let flaecheKm2: Double?
    let stadtteile: Int?
    let festgelegt: String?

    var summary: String {
        var parts: [String] = []
        if let kacheln { parts.append("\(kacheln) Kacheln") }
        if let flaecheKm2 { parts.append("\(ArgusFormat.number(flaecheKm2)) km²") }
        if let stadtteile { parts.append("\(stadtteile) Stadtteile") }
        return parts.joined(separator: ", ")
    }
}

struct ArgusJob: Decodable, Hashable, Sendable {
    let id: String
    let projekt: String?
    let beschreibung: String
    /// laeuft, fertig oder fehler
    let status: String
    /// training, vorhersage oder rueckblick
    let art: String?
    let start: String?
    let protokoll: String?

    var isRunning: Bool { status == "laeuft" }

    /// Überschrift in Klartext, z. B. „Vorhersage wird berechnet“.
    var title: String {
        let project = projekt.map { " (\($0))" } ?? ""
        switch (art, isRunning) {
        case ("vorhersage", true): return "Vorhersage wird berechnet" + project
        case ("vorhersage", false): return "Vorhersage berechnet" + project
        case ("rueckblick", true): return "Rückblick-Test läuft" + project
        case ("training", true): return "Training läuft" + project
        default: return beschreibung
        }
    }
}

struct ArgusStatus: Decodable, Sendable {
    let verfuegbar: Bool
    let fehler: String?
    let projekte: [ArgusProjectSummary]
    let job: ArgusJob?
    let standard: ArgusStopRulesOptional?
}

/// Stopp-Regeln, wie der Rechenkern sie liefert (einzelne Werte können fehlen = Regel aus).
struct ArgusStopRulesOptional: Decodable, Hashable, Sendable {
    let geduld: Int?
    let minVerbesserungProzent: Double?
    let minuten: Double?
}

struct ArgusLiveTraining: Decodable, Hashable, Sendable {
    let phase: String?
    let grund: String?
    let sekunden: Int?
    let versuche: Int?
    let runden: Int?
    let qualitaet: Double?
    /// Punkte [Minuten, Qualität in %].
    let kurve: [[Double]]?

    var phaseTitle: String {
        switch phase {
        case "suche": "Modell wird gesucht"
        case "endmodell": "Endmodell wird trainiert"
        case "import": "Falldaten werden gelesen"
        case "aufbereiten": "Falldaten werden aufbereitet"
        case "ergaenzen": "Merkmale werden ergänzt"
        case let other?: other.prefix(1).uppercased() + other.dropFirst()
        case nil: "Wird vorbereitet"
        }
    }
}

struct ArgusProjectDetail: Decodable, Sendable {
    struct Importance: Decodable, Hashable, Sendable {
        let gruppe: String
        let prozent: Double
    }

    struct Search: Decodable, Hashable, Sendable {
        let versuche: Int?
        let dauerMin: Double?
        let grund: String?
        let kurve: [[Double]]?
    }

    struct Backtest: Decodable, Hashable, Sendable {
        struct Result: Decodable, Hashable, Sendable {
            let verfahren: String
            let treffer: Double
            let ci95: [Double]?
        }

        let zeitraum: String?
        let faelle: Double?
        let erstellt: String?
        let ergebnisse: [Result]
    }

    struct Cases: Decodable, Hashable, Sendable {
        let gelesen: Int?
        let genutzt: Int?
        let koordinatenNachgetragen: Int?
        let letzterFall: String?
        let gruppen: [String: Int]?
        let ausgeschlossen: [String: Int]?
    }

    struct ImportCheck: Decodable, Hashable, Sendable {
        let zeit: String?
        let zeilenNeu: Int?
        let netto: Int?
        let doppelt: Int?
        let hinweise: [String]?
    }

    let name: String
    let beschreibung: String?
    let modell: ArgusModelInfo?
    let vorhersage: ArgusForecastInfo?
    let faelleVorhanden: Bool?
    let gebiet: ArgusArea?
    let wichtigkeit: [Importance]?
    let letzteSuche: Search?
    let rueckblick: Backtest?
    let faelle: Cases?
    /// Prüfung der zuletzt importierten Datei (Hinweise zu Lücken, Doppelten, unplausiblen Angaben).
    let letzterImport: ImportCheck?
    let steuerung: ArgusStopRulesOptional?
    let standard: ArgusStopRulesOptional?
    let training: ArgusLiveTraining?
    /// Anderer laufender Auftrag dieses Projekts (Vorhersage, Rückblick-Test).
    let auftrag: ArgusJob?
}
