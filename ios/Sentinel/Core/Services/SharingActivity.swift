import ActivityKit
import AppIntents
import Foundation

/// Live-Aktivität „SENTINEL teilt deinen Standort“ (Dynamic Island und Sperrbildschirm) mit den wichtigsten
/// Einsatzangaben. Wird von App und Widget-Erweiterung gemeinsam genutzt.
struct SharingAttributes: ActivityAttributes {
    /// Neue Felder immer optional: Eine noch laufende Aktivität einer älteren Version muss weiter lesbar bleiben.
    struct ContentState: Codable, Hashable {
        /// Zweite Zeile: Name der Instanz.
        var detail: String
        /// Verbundene Kräfte im Dienst.
        var online: Int?
        var funkkanal: String?
        /// Wer die A hat („frei“, wenn niemand), und wie sie unterwegs ist (SF-Symbol).
        var aName: String?
        var aSymbol: String?
        /// Eigener Standort still pausiert: Die App läuft weiter, es geht aber keine Position an den Server.
        var paused: Bool?

        init(detail: String, online: Int? = nil, funkkanal: String? = nil, aName: String? = nil, aSymbol: String? = nil, paused: Bool? = nil) {
            self.detail = detail
            self.online = online
            self.funkkanal = funkkanal
            self.aName = aName
            self.aSymbol = aSymbol
            self.paused = paused
        }

        var isPaused: Bool { paused ?? false }
    }

    var title: String
}

/// Startet und beendet die Live-Aktivität, solange man im Dienst ist.
@MainActor
enum SharingActivity {
    /// Nach dieser Zeit ohne Verlängerung gilt die Anzeige als veraltet (z. B. wenn die App beendet wurde).
    static let lifetime: TimeInterval = 5 * 60

    /// Eine vom letzten Lauf liegengebliebene Aktivität wird hier übernommen (aktualisiert) statt neu angelegt; außer
    /// Dienst beendet `end()` sie. Nicht schon beim App-Start aufrufen: ActivityKit so früh (vor der ersten Szene) ließ
    /// die App im UI-Test beim zweiten Start nicht hochkommen.
    static func start(_ state: SharingAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let content = ActivityContent(state: state, staleDate: .now.addingTimeInterval(lifetime))
        if let running = Activity<SharingAttributes>.activities.first {
            Task { await running.update(content) }
            return
        }
        _ = try? Activity.request(attributes: SharingAttributes(title: "Standort wird geteilt"), content: content, pushType: nil)
    }

    /// Aktualisiert und verlängert die Anzeige (bei laufender Übertragung regelmäßig und bei jeder Änderung).
    static func refresh(_ state: SharingAttributes.ContentState) {
        let content = ActivityContent(state: state, staleDate: .now.addingTimeInterval(lifetime))
        for activity in Activity<SharingAttributes>.activities {
            Task { await activity.update(content) }
        }
    }

    static func end() {
        for activity in Activity<SharingAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}

/// Knopf „Sitzung verlassen“ in der Live-Aktivität. Läuft im Prozess der App, die über `SessionActions` die
/// aktuelle Instanz verlässt (wie „Verlassen“ im Hauptmenü).
struct LeaveSessionIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Sitzung verlassen"
    static var description = IntentDescription("Verlässt die geöffnete Instanz. Ohne weitere Instanz ist man außer Dienst und der Standort wird nicht mehr geteilt.")

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        SessionActions.leave?()
        return .result()
    }
}

/// Verbindung vom Intent zur App; in der Widget-Erweiterung bleibt sie leer.
@MainActor
enum SessionActions {
    static var leave: (() -> Void)?
}
