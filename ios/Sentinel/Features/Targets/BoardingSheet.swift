import SwiftUI

/// Ein Fahrzeug oder Objekt, in das eine Zielperson einsteigen kann.
struct BoardingCandidate: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    /// ÖPNV: Linienschild statt Text.
    var badge: NearbyStop.Line?
    var distance: Double?
    /// Gruppe des Ziels (eigene Unterliste wie im Ziele-Tab); `nil` ohne Gruppe.
    var groupId: String?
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

/// Unterliste einer Gruppe in der Einsteigen-Auswahl.
private struct BoardingGroupRoute: Hashable {
    let id: String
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
    @Environment(LageStore.self) private var lage
    @State private var query = ""

    private var filtered: [BoardingCandidate] { candidates.filter { $0.matches(query) } }

    /// Gruppen wie im Ziele-Tab: erst nur die Gruppen, Antippen öffnet ihre Mitglieder. Nicht beim ÖPNV und nicht
    /// während einer Suche (dann alle Treffer flach).
    private var showsGroups: Bool {
        art != .oepnv && query.isEmpty && candidates.contains { $0.groupId != nil }
    }

    /// Gruppen mit mindestens einem Kandidaten, in der Reihenfolge des Ziele-Tabs.
    private var groups: [Versioned<TargetGroup>] {
        let ids = Set(candidates.compactMap(\.groupId))
        return lage.sortedTargetGroups.filter { ids.contains($0.id) }
    }

    /// Ohne (noch vorhandene) Gruppe: direkt in der Liste.
    private var ungrouped: [BoardingCandidate] {
        candidates.filter { candidate in candidate.groupId.map { lage.targetGroups[$0] == nil } ?? true }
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
                if !candidates.isEmpty {
                    ChoiceSearchField(prompt: art == .oepnv ? "Linie oder Richtung suchen" : "Name, Kennzeichen, Anschrift suchen", text: $query)
                }
                if candidates.isEmpty || filtered.isEmpty {
                    Section {
                        Text(candidates.isEmpty ? emptyText : "Kein Treffer.")
                            .foregroundStyle(.secondary)
                    }
                }
                if showsGroups {
                    Section {
                        ForEach(groups) { group in
                            let members = candidates.filter { $0.groupId == group.id }
                            NavigationLink(value: BoardingGroupRoute(id: group.id)) {
                                HStack {
                                    TargetGroupLabel(group: group.data, subtitle: countText(members.count))
                                    Spacer()
                                    if members.contains(where: { $0.id == selected }) {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(.tint)
                                    }
                                }
                            }
                        }
                    } header: {
                        Label("Gruppen", systemImage: "folder")
                    }
                    if !ungrouped.isEmpty {
                        Section(listTitle) { rows(ungrouped) }
                    }
                } else if !filtered.isEmpty {
                    Section(listTitle) { rows(filtered) }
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
            .navigationDestination(for: BoardingGroupRoute.self) { route in
                List {
                    Section { rows(candidates.filter { $0.groupId == route.id }) }
                }
                .navigationTitle(lage.targetGroups[route.id]?.data.name ?? "Gruppe")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func rows(_ items: [BoardingCandidate]) -> some View {
        ForEach(items) { candidate in
            choice(candidate.title, subtitle: candidate.subtitle, badge: candidate.badge, distance: candidate.distance, isSelected: selected == candidate.id) {
                pick(candidate.id)
            }
        }
    }

    private func countText(_ count: Int) -> String {
        switch art {
        case .objekt: count == 1 ? "1 Gebäude" : "\(count) Gebäude"
        default: count == 1 ? "1 Fahrzeug" : "\(count) Fahrzeuge"
        }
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
