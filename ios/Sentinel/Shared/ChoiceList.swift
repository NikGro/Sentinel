import SwiftUI

// Gemeinsame Auswahlliste: überall, wo Ziele, Fahnder, Fahrzeuge oder Tracker gewählt werden (Einsteigen, Spuren im
// Standortverlauf, Geofence, Beziehungen, Tracker), sieht die Auswahl gleich aus und funktioniert gleich.
//
// Aufbau: Suchfeld oben. Der Hauptabschnitt (meist Ziele) steht direkt in der Liste, seine Gruppen als Zeilen mit
// Untermenü wie im Ziele-Tab, darunter die Einträge ohne Gruppe. Weitere Abschnitte (Fahnder, Einsatzfahrzeuge,
// Tracker) sind je eine Zeile mit Untermenü. Während einer Suche stehen alle Treffer flach nach Abschnitten.
// Einfachauswahl: Antippen wählt und schließt. Mehrfachauswahl: Häkchen setzen, „Fertig“ übernimmt; in Gruppen und
// Abschnitten gibt es „Alle wählen“.

/// Ein wählbarer Eintrag.
struct ChoiceItem: Identifiable {
    /// Eindeutig über alle Abschnitte (z. B. „target:…“, wenn mehrere Arten in einer Liste stehen).
    let id: String
    let title: String
    let subtitle: String
    /// ÖPNV: Linienschild statt Symbol.
    var badge: NearbyStop.Line?
    var distance: Double?
    /// Ziele-Gruppe (eigene Unterliste wie im Ziele-Tab); `nil` ohne Gruppe.
    var groupId: String?
    /// Weitere Suchbegriffe (Kennzeichen, Bezeichnung, Anschrift).
    var searchTerms: [String] = []
    /// Symbol vor dem Namen, z. B. die Art des Ziels.
    var symbol: String?

    func matches(_ query: String) -> Bool {
        ([title, subtitle] + searchTerms).contains { $0.matches(search: query) }
    }
}

/// Ein Abschnitt der Auswahlliste.
struct ChoiceSection: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let items: [ChoiceItem]
    /// Direkt in der Liste (mit Gruppen) statt als Zeile mit Untermenü. Höchstens ein Abschnitt sollte das sein.
    var inline = false
    /// Mehrzahl für die Anzahl in der Abschnittszeile, z. B. „Fahrzeuge“.
    var unit: (singular: String, plural: String) = ("Eintrag", "Einträge")

    func count(_ n: Int) -> String { n == 1 ? "1 \(unit.singular)" : "\(n) \(unit.plural)" }
}

/// Einfach- oder Mehrfachauswahl.
enum ChoiceMode {
    /// Antippen wählt und schließt; `selected` bekommt das Häkchen.
    case single(selected: String?, pick: (String) -> Void)
    /// Häkchen setzen, „Fertig“ übergibt die Auswahl.
    case multiple(initial: Set<String>, commit: (Set<String>) -> Void)
}

extension EnvironmentValues {
    /// Schließt die ganze Auswahlliste, auch aus einer Unterliste heraus (dort würde `dismiss` nur zurückgehen).
    @Entry var closeChoice: () -> Void = {}
}

/// Suchfeld oben in Auswahllisten, überall gleich.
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

/// Eine Zeile der Auswahl: Symbol bzw. Linienschild, Name groß, darunter Zusatz, rechts Entfernung und Haken. Auch für
/// Sonderzeilen („Anderes Fahrzeug“, „Kein Tracker“) und die Fahrzeugwahl der Kräfte.
struct ChoiceRow: View {
    let title: String
    var subtitle: String?
    var symbol: String?
    var badge: NearbyStop.Line?
    var distance: Double?
    let isSelected: Bool
    /// Nach dem Antippen die Auswahlliste schließen (Einfachauswahl).
    var closes = true
    let action: () -> Void

    @Environment(\.closeChoice) private var closeChoice

    var body: some View {
        Button {
            action()
            if closes { closeChoice() }
        } label: {
            HStack(spacing: 12) {
                if let badge {
                    LineBadge(line: badge, size: 15)
                } else if let symbol {
                    Image(systemName: symbol)
                        .foregroundStyle(.secondary)
                        .frame(width: 24)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .lineLimit(1)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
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
            .contentShape(.rect)
        }
        .tint(.primary)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Unterliste: eine Ziele-Gruppe oder ein ganzer Abschnitt.
private enum ChoiceRoute: Hashable {
    case group(String)
    case section(String)
}

/// Die gemeinsame Auswahlliste als Blatt.
struct ChoiceSheet<Extra: View>: View {
    let title: String
    let sections: [ChoiceSection]
    let mode: ChoiceMode
    var searchPrompt = "Suchen"
    var emptyText = "Noch nichts angelegt."
    /// Zusätzliche Zeilen unten, z. B. „Anderes Fahrzeug“ oder „Neu anlegen“ (mit `ChoiceRow`).
    @ViewBuilder var extra: () -> Extra

    @Environment(\.dismiss) private var dismiss
    @Environment(LageStore.self) private var lage
    @State private var query = ""
    @State private var chosen: Set<String> = []

    private var isMultiple: Bool {
        if case .multiple = mode { true } else { false }
    }

    private var allItems: [ChoiceItem] { sections.flatMap(\.items) }

    /// Übernahme bei Mehrfachauswahl.
    private var commit: ((Set<String>) -> Void)? {
        if case .multiple(_, let commit) = mode { commit } else { nil }
    }

    var body: some View {
        NavigationStack {
            List {
                if !allItems.isEmpty {
                    ChoiceSearchField(prompt: searchPrompt, text: $query)
                }
                if query.isEmpty {
                    overview
                } else {
                    searchResults
                }
                if Extra.self != EmptyView.self, query.isEmpty {
                    Section("Sonstiges") { extra() }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { sheetToolbar }
            .navigationDestination(for: ChoiceRoute.self) { route in
                List {
                    switch route {
                    case .group(let id):
                        let items = allItems.filter { $0.groupId == id }
                        if isMultiple { selectAllRow(items) }
                        Section { rows(items) }
                    case .section(let id):
                        let items = sections.first { $0.id == id }?.items ?? []
                        if isMultiple, !items.isEmpty { selectAllRow(items) }
                        Section {
                            if items.isEmpty {
                                Text(emptyText).foregroundStyle(.secondary)
                            }
                            rows(items)
                        }
                    }
                }
                .navigationTitle(routeTitle(route))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { doneButton }
            }
        }
        .environment(\.closeChoice, { dismiss() })
        .presentationDetents([.medium, .large])
        .onAppear {
            if case .multiple(let initial, _) = mode { chosen = initial }
        }
    }

    @ToolbarContentBuilder private var sheetToolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Schließen", systemImage: "xmark", role: .close) { dismiss() }
        }
        doneButton
    }

    /// Mehrfachauswahl: „Fertig“ übernimmt, auch aus einer Unterliste.
    @ToolbarContentBuilder private var doneButton: some ToolbarContent {
        if let commit {
            ToolbarItem(placement: .confirmationAction) {
                Button("Fertig", role: .confirm) {
                    commit(chosen)
                    dismiss()
                }
            }
        }
    }

    // MARK: Übersicht

    @ViewBuilder private var overview: some View {
        if allItems.isEmpty {
            Section { Text(emptyText).foregroundStyle(.secondary) }
        }
        ForEach(sections.filter(\.inline)) { section in
            let sectionGroups = self.groups(in: section)
            if !sectionGroups.isEmpty {
                Section {
                    ForEach(sectionGroups) { group in
                        let members = section.items.filter { $0.groupId == group.id }
                        NavigationLink(value: ChoiceRoute.group(group.id)) {
                            HStack {
                                TargetGroupLabel(group: group.data, subtitle: selectionText(members, count: section.count(members.count)))
                                Spacer()
                                if members.contains(where: isSelected) {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                } header: {
                    Label("Gruppen", systemImage: "folder")
                }
            }
            let loose = section.items.filter { item in item.groupId.map { lage.targetGroups[$0] == nil } ?? true }
            if !loose.isEmpty {
                Section(section.title) { rows(loose) }
            } else if section.items.isEmpty, sections.count > 1 {
                Section(section.title) { Text(emptyText).foregroundStyle(.secondary) }
            }
        }
        let nested = sections.filter { !$0.inline }
        if !nested.isEmpty {
            Section {
                ForEach(nested) { section in
                    NavigationLink(value: ChoiceRoute.section(section.id)) {
                        HStack(spacing: 12) {
                            Image(systemName: section.symbol)
                                .foregroundStyle(.tint)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(section.title).font(.headline)
                                Text(selectionText(section.items, count: section.count(section.items.count)))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if section.items.contains(where: isSelected) {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                    }
                }
            } header: {
                if sections.contains(where: \.inline) { Text("Weitere") }
            }
        }
    }

    @ViewBuilder private var searchResults: some View {
        let hits = sections.map { section in ChoiceSection(id: section.id, title: section.title, symbol: section.symbol, items: section.items.filter { $0.matches(query) }) }
            .filter { !$0.items.isEmpty }
        if hits.isEmpty {
            Section { Text("Kein Treffer.").foregroundStyle(.secondary) }
        }
        ForEach(hits) { section in
            Section(section.title) { rows(section.items) }
        }
    }

    // MARK: Zeilen

    private func rows(_ items: [ChoiceItem]) -> some View {
        ForEach(items) { item in
            ChoiceRow(title: item.title, subtitle: item.subtitle, symbol: item.symbol, badge: item.badge, distance: item.distance,
                      isSelected: isSelected(item), closes: !isMultiple) {
                switch mode {
                case .single(_, let pick):
                    pick(item.id)
                case .multiple:
                    if chosen.contains(item.id) { chosen.remove(item.id) } else { chosen.insert(item.id) }
                }
            }
        }
    }

    private func selectAllRow(_ items: [ChoiceItem]) -> some View {
        let all = !items.isEmpty && items.allSatisfy { chosen.contains($0.id) }
        return Section {
            Button(all ? "Keine wählen" : "Alle wählen", systemImage: all ? "circle" : "checkmark.circle") {
                if all { chosen.subtract(items.map(\.id)) } else { chosen.formUnion(items.map(\.id)) }
            }
        }
    }

    private func isSelected(_ item: ChoiceItem) -> Bool {
        switch mode {
        case .single(let selected, _): selected == item.id
        case .multiple: chosen.contains(item.id)
        }
    }

    /// Anzahl, bei Mehrfachauswahl mit der Zahl der gewählten.
    private func selectionText(_ items: [ChoiceItem], count: String) -> String {
        guard isMultiple else { return count }
        let n = items.filter { chosen.contains($0.id) }.count
        return n == 0 ? count : "\(count), \(n) gewählt"
    }

    /// Gruppen mit mindestens einem Eintrag, in der Reihenfolge des Ziele-Tabs.
    private func groups(in section: ChoiceSection) -> [Versioned<TargetGroup>] {
        let ids = Set(section.items.compactMap(\.groupId))
        return lage.sortedTargetGroups.filter { ids.contains($0.id) }
    }

    private func routeTitle(_ route: ChoiceRoute) -> String {
        switch route {
        case .group(let id): lage.targetGroups[id]?.data.name ?? "Gruppe"
        case .section(let id): sections.first { $0.id == id }?.title ?? title
        }
    }
}

extension ChoiceSheet where Extra == EmptyView {
    init(title: String, sections: [ChoiceSection], mode: ChoiceMode, searchPrompt: String = "Suchen", emptyText: String = "Noch nichts angelegt.") {
        self.init(title: title, sections: sections, mode: mode, searchPrompt: searchPrompt, emptyText: emptyText) { EmptyView() }
    }
}

/// Tracker wählen (für ein Ziel oder ein Einsatzfahrzeug), überall gleich: mit letzter Position, damit man sieht, ob
/// der Tracker noch sendet. `pick(nil)`: kein Tracker.
struct TrackerChoiceSheet: View {
    let selected: String?
    let pick: (String?) -> Void

    @Environment(LageStore.self) private var lage

    var body: some View {
        ChoiceSheet(
            title: "Tracker wählen",
            sections: [ChoiceSection(id: "tracker", title: "GPS-Tracker", symbol: "antenna.radiowaves.left.and.right",
                                     items: lage.trackerChoices(), inline: true, unit: ("Tracker", "Tracker"))],
            mode: .single(selected: selected, pick: { pick($0) }),
            searchPrompt: "Tracker suchen",
            emptyText: "Noch kein Tracker angelegt. Tracker werden unter Mehr, GPS-Tracker angelegt."
        ) {
            ChoiceRow(title: "Kein Tracker", subtitle: "Standort von Hand bzw. aus der Besatzung", isSelected: selected == nil) { pick(nil) }
        }
    }
}

// MARK: Bausteine für die Abschnitte

extension LageStore {
    /// Ziele als Auswahl-Einträge (mit Gruppe und Art-Symbol). `prefix` macht die ID eindeutig, wenn mehrere Arten
    /// in einer Liste stehen.
    func targetChoices(prefix: String = "", excluding: Set<String> = []) -> [ChoiceItem] {
        sortedTargets.filter { !excluding.contains($0.id) }.map { target in
            ChoiceItem(
                id: prefix + target.id,
                title: target.data.displayName,
                subtitle: target.data.secondaryName ?? target.data.art.title,
                groupId: target.data.gruppeId,
                searchTerms: [target.data.kennzeichen, target.data.bezeichnung, target.data.anschrift],
                symbol: target.data.art.symbolName
            )
        }
    }

    func memberChoices(prefix: String = "") -> [ChoiceItem] {
        sortedMembers.map { member in
            ChoiceItem(id: prefix + member.id, title: label(of: member.data), subtitle: member.data.name,
                       searchTerms: [member.data.spitzname, member.data.dienststelle], symbol: "person.fill")
        }
    }

    func vehicleChoices(prefix: String = "") -> [ChoiceItem] {
        vehicles.values.sorted { $0.data.funkrufname.localizedStandardCompare($1.data.funkrufname) == .orderedAscending }.map { vehicle in
            ChoiceItem(id: prefix + vehicle.id, title: vehicle.data.funkrufname, subtitle: vehicle.data.kennzeichen,
                       searchTerms: [vehicle.data.bezeichnung], symbol: Fortbewegung.fahrzeug.symbolName)
        }
    }

    /// Tracker mit letzter Position (zeigt, ob er noch sendet).
    func trackerChoices(prefix: String = "") -> [ChoiceItem] {
        trackers.values.sorted { $0.data.name.localizedStandardCompare($1.data.name) == .orderedAscending }.map { tracker in
            let last = trackerPositions[tracker.id].map { "Letzte Position \(Format.ago($0.date))" } ?? "Noch keine Position"
            return ChoiceItem(id: prefix + tracker.id, title: tracker.data.name, subtitle: "\(tracker.data.providerTitle) · \(last)",
                              symbol: "antenna.radiowaves.left.and.right")
        }
    }
}

// MARK: Gewähltes als Pillen

/// Gewähltes als Glaspillen mit „x“, daneben das runde Plus, das die Auswahlliste öffnet. Wie im Standortverlauf und
/// in der ÖPNV-Karte. `wraps`: im Formular umbrechen statt seitlich scrollen.
struct ChoicePills: View {
    struct Pill: Identifiable {
        let id: String
        let title: String
        var symbol: String?
    }

    let pills: [Pill]
    var wraps = false
    var addLabel = "Hinzufügen"
    let remove: (String) -> Void
    let add: () -> Void

    var body: some View {
        if wraps {
            FlowLayout(spacing: 6) { content }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) { content }
            }
        }
    }

    @ViewBuilder private var content: some View {
        ForEach(pills) { pill in
            HStack(spacing: 5) {
                if let symbol = pill.symbol { Image(systemName: symbol) }
                Text(pill.title).lineLimit(1)
                Button {
                    remove(pill.id)
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(pill.title) entfernen")
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .glassEffect(.regular, in: .capsule)
        }
        ChoicePlusButton(label: addLabel, action: add)
    }
}

/// Rundes Plus neben den Pillen.
struct ChoicePlusButton: View {
    var label = "Hinzufügen"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.subheadline.weight(.bold))
                .frame(width: 32, height: 32)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(label)
    }
}

/// Einfacher Fließsatz: Elemente nebeneinander, bei Platzmangel in die nächste Zeile.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows.filter { !$0.indices.isEmpty }
    }
}
