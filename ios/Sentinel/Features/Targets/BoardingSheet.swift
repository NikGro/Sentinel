import SwiftUI

/// Ein Fahrzeug oder Objekt, in das eine Zielperson einsteigen kann.
struct BoardingCandidate: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    /// ÖPNV: Linienschild statt Text.
    var badge: NearbyStop.Line?
    var distance: Double?
    /// Gruppe des Ziels (Abschnitt in der Liste); `nil` ohne Gruppe.
    var group: String?
    /// Weitere Suchbegriffe (Kennzeichen, Bezeichnung, Anschrift).
    var searchTerms: [String] = []

    func matches(_ query: String) -> Bool {
        ([title, subtitle] + searchTerms).contains { $0.matches(search: query) }
    }
}

/// Suchfeld oben in Auswahllisten (Einsteigen der Kräfte und der Zielpersonen), überall gleich.
struct ChoiceSearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        Section {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(prompt, text: $text)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .clearable($text)
            }
        }
    }
}

/// Einsteigen einer Zielperson: aufgebaut wie die Fahrzeugwahl der Kräfte (Fortbewegung), damit beides gleich aussieht.
struct BoardingSheet: View {
    let art: TargetBinding.Art
    let candidates: [BoardingCandidate]
    let selected: String?
    /// Die Person sitzt schon in einem anderen, nicht angelegten Fahrzeug.
    var otherSelected = false
    let pick: (String?) -> Void
    /// Neues Zielfahrzeug bzw. Zielobjekt anlegen und gleich einsteigen (nicht beim ÖPNV).
    var createNew: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [BoardingCandidate] { candidates.filter { $0.matches(query) } }

    /// Abschnitte nach Gruppen (ohne Gruppe zuletzt); ÖPNV und Treffer einer Suche ohne Gruppen.
    private var sections: [(title: String, items: [BoardingCandidate])] {
        let items = filtered
        guard art != .oepnv, query.isEmpty, items.contains(where: { $0.group != nil }) else { return [(listTitle, items)] }
        let names = Array(Set(items.compactMap(\.group))).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        var result = names.map { name in (title: name, items: items.filter { $0.group == name }) }
        let loose = items.filter { $0.group == nil }
        if !loose.isEmpty { result.append((title: "Ohne Gruppe", items: loose)) }
        return result
    }

    private var title: String {
        switch art {
        case .oepnv: "ÖPNV-Fahrzeug wählen"
        case .objekt: "Gebäude wählen"
        case .fahrzeug, .fuss: "Fahrzeug wählen"
        }
    }

    private var listTitle: String {
        switch art {
        case .oepnv: "ÖPNV-Fahrzeuge in der Lage"
        case .objekt: "Zielobjekte"
        case .fahrzeug, .fuss: "Zielfahrzeuge"
        }
    }

    private var emptyText: String {
        switch art {
        case .oepnv: "Noch kein ÖPNV-Fahrzeug in der Lage. Fahrzeuge kommen über ÖPNV im Plus-Menü der Karte dazu."
        case .objekt: "Noch kein Zielobjekt angelegt."
        case .fahrzeug, .fuss: "Noch kein Zielfahrzeug angelegt."
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if candidates.count > 3 {
                    ChoiceSearchField(prompt: art == .oepnv ? "Linie oder Richtung suchen" : "Name, Kennzeichen, Anschrift suchen", text: $query)
                }
                if candidates.isEmpty || filtered.isEmpty {
                    Section {
                        Text(candidates.isEmpty ? emptyText : "Kein Treffer.")
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(sections, id: \.title) { section in
                    if !section.items.isEmpty {
                        Section(section.title) {
                            ForEach(section.items) { candidate in
                                choice(candidate.title, subtitle: candidate.subtitle, badge: candidate.badge, distance: candidate.distance, isSelected: selected == candidate.id) {
                                    pick(candidate.id)
                                }
                            }
                        }
                    }
                }
                if art == .fahrzeug || createNew != nil {
                    Section {
                        if art == .fahrzeug {
                            choice("Anderes Fahrzeug", subtitle: "Nicht als Zielfahrzeug angelegt", isSelected: otherSelected) {
                                pick(nil)
                            }
                        }
                        if let createNew {
                            choice(art == .objekt ? "Neues Zielobjekt" : "Neues Zielfahrzeug", subtitle: "Am Standort der Person anlegen und einsteigen", isSelected: false) {
                                createNew()
                            }
                        }
                    } header: {
                        Text("Sonstiges")
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen", systemImage: "xmark", role: .close) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// Eine Zeile wie in der Fahrzeugwahl der Kräfte: Name groß, darunter Zusatz, rechts Entfernung und Haken.
    private func choice(_ title: String, subtitle: String, badge: NearbyStop.Line? = nil, distance: Double? = nil, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            action()
            dismiss()
        } label: {
            HStack(spacing: 12) {
                if let badge { LineBadge(line: badge, size: 15) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if let distance {
                    Text(Format.distance(distance))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                }
            }
        }
        .tint(.primary)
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
                    group: other.data.gruppeId.flatMap { targetGroups[$0]?.data.name },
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
