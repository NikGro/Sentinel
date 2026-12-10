import SwiftUI

/// Ein Fahrzeug oder Objekt, in das eine Zielperson einsteigen kann: ein Eintrag der gemeinsamen Auswahlliste.
typealias BoardingCandidate = ChoiceItem

/// Einsteigen einer Zielperson: die gemeinsame Auswahlliste (Suche, Gruppen wie im Ziele-Tab), Einfachauswahl.
struct BoardingSheet: View {
    let art: TargetBinding.Art
    let candidates: [BoardingCandidate]
    let selected: String?
    /// Die Person sitzt schon in einem anderen, nicht angelegten Fahrzeug.
    var otherSelected = false
    let pick: (String?) -> Void
    /// Neues Zielfahrzeug bzw. Zielobjekt anlegen und gleich einsteigen (nicht beim ÖPNV).
    var createNew: (() -> Void)?

    private var title: String {
        switch art {
        case .oepnv: "ÖPNV-Fahrzeug wählen"
        case .objekt: "Gebäude wählen"
        case .fahrzeug, .fuss: "Fahrzeug wählen"
        }
    }

    private var section: ChoiceSection {
        switch art {
        case .oepnv:
            ChoiceSection(id: "oepnv", title: "ÖPNV-Fahrzeuge in der Lage", symbol: "tram.fill", items: candidates, inline: true, unit: ("Fahrzeug", "Fahrzeuge"))
        case .objekt:
            ChoiceSection(id: "objekt", title: "Zielobjekte", symbol: "building.2.fill", items: candidates, inline: true, unit: ("Gebäude", "Gebäude"))
        case .fahrzeug, .fuss:
            ChoiceSection(id: "fahrzeug", title: "Zielfahrzeuge", symbol: "car.fill", items: candidates, inline: true, unit: ("Fahrzeug", "Fahrzeuge"))
        }
    }

    private var emptyText: String {
        switch art {
        case .oepnv: "Noch kein ÖPNV-Fahrzeug in der Lage. Fahrzeuge kommen über ÖPNV im Plus-Menü der Karte dazu."
        case .objekt: "Noch kein Zielobjekt angelegt."
        case .fahrzeug, .fuss: "Noch kein Zielfahrzeug angelegt."
        }
    }

    private var prompt: String { art == .oepnv ? "Linie oder Richtung suchen" : "Name, Kennzeichen, Anschrift suchen" }
    private var mode: ChoiceMode { .single(selected: selected, pick: { pick($0) }) }

    var body: some View {
        if art == .fahrzeug || createNew != nil {
            ChoiceSheet(title: title, sections: [section], mode: mode, searchPrompt: prompt, emptyText: emptyText) {
                if art == .fahrzeug {
                    ChoiceRow(title: "Anderes Fahrzeug", subtitle: "Nicht als Zielfahrzeug angelegt", isSelected: otherSelected) { pick(nil) }
                }
                if let createNew {
                    ChoiceRow(title: art == .objekt ? "Neues Zielobjekt" : "Neues Zielfahrzeug",
                              subtitle: "Am Standort der Person anlegen und einsteigen", symbol: "plus.circle", isSelected: false, action: createNew)
                }
            }
        } else {
            ChoiceSheet(title: title, sections: [section], mode: mode, searchPrompt: prompt, emptyText: emptyText)
        }
    }
}

extension LageStore {
    /// Fahrzeuge bzw. Gebäude, in die eine Zielperson einsteigen kann, nächstgelegene zuerst.
    func boardingCandidates(for art: TargetBinding.Art, excluding targetId: String, near reference: GeoPoint?) -> [BoardingCandidate] {
        var list: [(candidate: BoardingCandidate, point: GeoPoint?)] = []
        switch art {
        case .fuss:
            return []
        case .oepnv:
            list = mapObjects.values.filter { ($0.data.typ == .oepnvfahrzeug || $0.data.hasRealVehicle) && !$0.data.isExpired() }.map { object in
                let line = object.data.linie
                return (BoardingCandidate(
                    id: object.id,
                    title: object.data.titel.isEmpty ? (line?.ref ?? "ÖPNV-Fahrzeug") : object.data.titel,
                    subtitle: line.map { "Richtung \($0.richtung)" } ?? "ÖPNV-Fahrzeug",
                    badge: line?.badge,
                    searchTerms: [line?.ref, line?.richtung].compactMap { $0 }
                ), position(ofObject: object.data))
            }
        case .fahrzeug, .objekt:
            let wanted: ZielArt = art == .fahrzeug ? .fahrzeug : .objekt
            list = sortedTargets.filter { $0.data.art == wanted && $0.id != targetId }.map { other in
                let inside = passengers(of: other.id).filter { $0.id != targetId }.map(\.data.displayName)
                return (BoardingCandidate(
                    id: other.id,
                    title: other.data.displayName,
                    subtitle: inside.isEmpty ? (other.data.kennzeichen.isEmpty ? other.data.art.title : other.data.kennzeichen) : "Darin: \(inside.joined(separator: ", "))",
                    badge: nil,
                    groupId: other.data.gruppeId,
                    searchTerms: [other.data.kennzeichen, other.data.bezeichnung, other.data.anschrift]
                ), position(ofTarget: other)?.point)
            }
        }
        return list
            .map { item in
                var candidate = item.candidate
                if let r = reference, let p = item.point { candidate.distance = r.distance(to: p) }
                return candidate
            }
            .sorted { ($0.distance ?? .greatestFiniteMagnitude) < ($1.distance ?? .greatestFiniteMagnitude) }
    }
}
