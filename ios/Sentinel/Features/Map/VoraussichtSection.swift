import SwiftUI

/// Lagevoraussicht im Editor: Projekt, Ansicht, Zeitraum (höchstens 10 Tage), Uhrzeit und Anzahl der Kacheln.
/// Argus Predict rechnet auf dem Server; die Kacheln erscheinen als Flächen für alle in der Instanz.
struct VoraussichtSection: View {
    @Binding var object: MapObject
    let isNew: Bool
    @Environment(AppModel.self) private var model
    @State private var choices: ArgusProjectChoices?
    @State private var loadError: String?

    private var settings: Binding<Voraussicht> {
        Binding(get: { object.voraussicht ?? .standard() }, set: { object.voraussicht = $0 })
    }

    private var today: Date { Calendar.current.startOfDay(for: .now) }
    private var lastDay: Date { Calendar.current.date(byAdding: .day, value: Voraussicht.maxDays - 1, to: today) ?? today }

    private var fromDate: Binding<Date> {
        Binding(
            get: { Voraussicht.date(settings.wrappedValue.von) ?? today },
            set: { date in
                settings.wrappedValue.von = Voraussicht.day(date)
                // Ende mitziehen: nie vor dem Beginn, höchstens 10 Tage danach.
                let to = Voraussicht.date(settings.wrappedValue.bis) ?? date
                let latest = Calendar.current.date(byAdding: .day, value: Voraussicht.maxDays - 1, to: date) ?? date
                if to < date || to > latest { settings.wrappedValue.bis = Voraussicht.day(min(max(to, date), latest)) }
            }
        )
    }

    private var toDate: Binding<Date> {
        Binding(
            get: { Voraussicht.date(settings.wrappedValue.bis) ?? today },
            set: { settings.wrappedValue.bis = Voraussicht.day($0) }
        )
    }

    private var toRange: ClosedRange<Date> {
        let from = fromDate.wrappedValue
        let latest = min(Calendar.current.date(byAdding: .day, value: Voraussicht.maxDays - 1, to: from) ?? from, lastDay)
        return from...max(from, latest)
    }

    var body: some View {
        if !isNew, let v = object.voraussicht {
            Section {
                Label(v.failed ? "Fehler" : v.isComputing ? "Wird berechnet" : "Aktuell", systemImage: v.failed ? "exclamationmark.triangle.fill" : v.isComputing ? "hourglass" : "checkmark.circle.fill")
                    .foregroundStyle(v.failed ? Color.red : v.isComputing ? Color.secondary : Color.primary)
                if let meldung = v.meldung, !meldung.isEmpty {
                    Text(meldung).foregroundStyle(.secondary)
                }
                if let summary = v.zusammenfassung, !summary.isEmpty {
                    Text(summary)
                }
            } header: {
                Text("Stand")
            }
        }

        Section {
            if let choices, !choices.projekte.isEmpty {
                Picker("Projekt", selection: settings.projekt) {
                    if !choices.projekte.contains(where: { $0.name == settings.wrappedValue.projekt }) {
                        Text("Bitte wählen").tag(settings.wrappedValue.projekt)
                    }
                    ForEach(choices.projekte) { project in
                        Text(project.name).tag(project.name)
                    }
                }
            } else if choices == nil, loadError == nil {
                LabeledContent("Projekt") { ProgressView() }
            } else {
                LabeledContent("Projekt", value: settings.wrappedValue.projekt.isEmpty ? "keins verfügbar" : settings.wrappedValue.projekt)
            }
            Picker("Ansicht", selection: settings.ansicht) {
                ForEach(Voraussicht.Ansicht.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Stepper(value: settings.anzahl, in: 1...100, step: settings.wrappedValue.anzahl < 10 ? 1 : 5) {
                LabeledContent(settings.wrappedValue.ansicht == .spitzen ? "Spitzenstunden" : "Kacheln", value: "\(settings.wrappedValue.anzahl)")
            }
        } header: {
            Text("Argus Predict")
        } footer: {
            Text(footer)
        }

        Section {
            DatePicker("Von", selection: fromDate, in: today...lastDay, displayedComponents: .date)
            DatePicker("Bis", selection: toDate, in: toRange, displayedComponents: .date)
            Picker("Uhrzeit von", selection: settings.vonStunde) {
                ForEach(0..<24, id: \.self) { Text("\($0) Uhr").tag($0) }
            }
            Picker("Uhrzeit bis", selection: settings.bisStunde) {
                ForEach((settings.wrappedValue.vonStunde + 1)...24, id: \.self) { Text("\($0) Uhr").tag($0) }
            }
        } header: {
            Text("Zeitraum")
        } footer: {
            Text("Höchstens \(Voraussicht.maxDays) Tage; die Vorhersage reicht bis \(lastDay.formatted(.dateTime.day().month().year().locale(Format.locale))). Die Uhrzeit gilt für jeden Tag.")
        }
        .onChange(of: settings.wrappedValue.vonStunde) { _, from in
            if settings.wrappedValue.bisStunde <= from { settings.wrappedValue.bisStunde = min(from + 1, 24) }
        }
        .task { await load() }
    }

    private var footer: String {
        if let loadError { return loadError }
        if let choices, !choices.verfuegbar { return choices.fehler ?? "Argus Predict ist nicht erreichbar." }
        if let choices, choices.projekte.isEmpty { return "Noch kein Projekt mit Modell. Unter Mehr, Argus Predict ein Projekt anlegen und trainieren." }
        return settings.wrappedValue.ansicht == .spitzen
            ? "Die stärksten einzelnen Stunden im Zeitraum, je Kachel mit Uhrzeit und Wahrscheinlichkeit."
            : "Die Kacheln mit der höchsten durchschnittlichen Lage im Zeitraum. Alle in der Instanz sehen sie."
    }

    private func load() async {
        guard let client = model.client else { loadError = "Nicht verbunden."; return }
        do {
            let result = try await client.argusProjects()
            choices = result
            // Neue Lagevoraussicht: erstes Projekt vorwählen.
            if settings.wrappedValue.projekt.isEmpty, let first = result.projekte.first {
                settings.wrappedValue.projekt = first.name
            }
        } catch {
            loadError = error.localizedDescription
        }
    }
}
