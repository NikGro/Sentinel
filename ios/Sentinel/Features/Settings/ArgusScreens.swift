import Charts
import SwiftUI
import UniformTypeIdentifiers

// Argus Predict verwalten (Mehr > Argus Predict): Projekte, Falldaten, Training, Modell und Rückblick-Test.
// Die Lagevoraussicht selbst legt man auf der Karte über das Plus an.

/// Übersicht: laufender Auftrag und alle Projekte.
struct ArgusScreen: View {
    @Environment(AppModel.self) private var model
    @State private var status: ArgusStatus?
    @State private var failure: String?
    @State private var creating = false

    var body: some View {
        List {
            if let status {
                if !status.verfuegbar {
                    Section {
                        Label(status.fehler ?? "Argus Predict ist nicht erreichbar.", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    if let job = status.job {
                        ArgusJobSection(job: job)
                    }
                    Section {
                        if status.projekte.isEmpty {
                            Text("Noch keine Projekte. Mit + ein Projekt anlegen und Falldaten hochladen.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(status.projekte) { project in
                            NavigationLink { ArgusProjectScreen(name: project.name) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(project.name)
                                    Text(Self.subtitle(project))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    } header: {
                        Text("Projekte")
                    } footer: {
                        Text("Jedes Projekt hat eigene Falldaten und ein eigenes Modell. Die Lagevoraussicht legt man auf der Karte über das Plus an.")
                    }
                }
            } else {
                Section { LabeledContent("Argus Predict") { ProgressView() } }
            }
        }
        .navigationTitle("Argus Predict")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if status?.verfuegbar == true {
                ToolbarItem(placement: .primaryAction) {
                    Button("Neues Projekt", systemImage: "plus") { creating = true }
                        .tint(.primary)
                }
            }
        }
        .sheet(isPresented: $creating) {
            ArgusProjectCreator { await reload() }
                .presentationDetents([.medium])
        }
        .alert("Hinweis", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
        .refreshable { await reload() }
        // Läuft ein Auftrag, alle paar Sekunden auffrischen.
        .task {
            while !Task.isCancelled {
                await reload()
                try? await Task.sleep(for: .seconds(status?.job?.isRunning == true ? 3 : 20))
            }
        }
    }

    private func reload() async {
        guard let client = model.client else { return }
        do {
            status = try await client.argusStatus()
        } catch {
            if status == nil { failure = error.localizedDescription }
        }
    }

    static func subtitle(_ project: ArgusProjectSummary) -> String {
        guard let modell = project.modell else {
            return project.faelleVorhanden == true ? "Falldaten vorhanden, noch kein Modell" : "Noch keine Falldaten"
        }
        var parts = ["Modell bis \(ArgusFormat.day(modell.trainiertBis))"]
        if let faelle = modell.faelle { parts.append("\(faelle) Fälle") }
        if project.vorhersage?.veraltet == true { parts.append("Vorhersage veraltet") }
        return parts.joined(separator: " · ")
    }
}

/// Laufender oder zuletzt beendeter Auftrag mit dem Ende des Protokolls.
private struct ArgusJobSection: View {
    let job: ArgusJob

    var body: some View {
        Section {
            if job.isRunning {
                LabeledContent(job.title) { ProgressView() }
            } else {
                Label(job.title, systemImage: job.status == "fehler" ? "exclamationmark.triangle.fill" : "checkmark.circle")
                    .foregroundStyle(job.status == "fehler" ? Color.red : Color.primary)
            }
            if let log = job.protokoll?.split(separator: "\n").suffix(4).joined(separator: "\n"), !log.isEmpty {
                Text(log)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(6)
            }
        } header: {
            Text(job.isRunning ? "Läuft gerade" : "Letzter Auftrag")
        }
    }
}

/// Neues Projekt: Name und Beschreibung.
private struct ArgusProjectCreator: View {
    let created: () async -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var description = ""
    @State private var failure: String?

    private var valid: Bool { name.wholeMatch(of: #/[A-Za-z0-9_-]{1,40}/#) != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .clearable($name)
                    TextField("Beschreibung", text: $description)
                        .clearable($description)
                } footer: {
                    Text(failure ?? "Name: Buchstaben ohne Umlaute, Ziffern, - und _, z. B. „hamburg-wed“. Das Gebiet ergibt sich aus den ersten Falldaten: Die äußersten Fälle bilden den Rand, innerhalb Hamburgs.")
                        .foregroundStyle(failure == nil ? .secondary : Color.red)
                }
            }
            .navigationTitle("Neues Projekt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", systemImage: "xmark", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern", systemImage: "checkmark", role: .confirm) {
                        Task {
                            do {
                                try await model.client?.createArgusProject(name: name, description: description)
                                await created()
                                dismiss()
                            } catch {
                                failure = error.localizedDescription
                            }
                        }
                    }
                    .disabled(!valid)
                }
            }
        }
    }
}

/// Ein Projekt: Modell, Falldaten, Training (mit Live-Verlauf), Wichtigkeit und Rückblick-Test.
struct ArgusProjectScreen: View {
    let name: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var detail: ArgusProjectDetail?
    @State private var failure: String?
    @State private var training: ArgusTrainingGoal?
    @State private var renaming = false
    @State private var newName = ""
    @State private var deleting: String?
    @State private var currentName: String

    init(name: String) {
        self.name = name
        _currentName = State(initialValue: name)
    }

    var body: some View {
        List {
            if let detail {
                if let live = detail.training {
                    ArgusLiveSection(live: live) {
                        await act { try await $0.controlArgusTraining(currentName, stop: true) }
                    }
                } else if let job = detail.auftrag {
                    Section { LabeledContent(job.title) { ProgressView() } }
                }
                modelSection(detail)
                if let area = detail.gebiet {
                    Section {
                        LabeledContent(area.name, value: area.summary)
                    } header: {
                        Text("Gebiet")
                    } footer: {
                        Text("Neu trainieren legt das Gebiet aus den Falldaten fest: Die äußersten Fälle bilden den Rand, innerhalb Hamburgs. Weitertrainieren behält es; Fälle außerhalb zählen dann nicht.")
                    }
                }
                casesSection(detail)
                importSection(detail)
                Section {
                    Button("Neu trainieren …", systemImage: "sparkles") { training = .neu }
                    Button("Mit neuen Fällen weitertrainieren …", systemImage: "plus.square.on.square") { training = .weiter }
                        .disabled(detail.modell == nil)
                } header: {
                    Text("Training")
                } footer: {
                    Text("Neu: Falldaten ersetzen und ein neues Modell suchen. Weitertrainieren: neue Fälle anhängen und das Modell fortführen. Die Vorhersage rechnet Argus von selbst: jeden Tag für die nächsten 10 Tage und nach jedem Training. Zurückliegende Tage bleiben 4 Wochen auswertbar.")
                }
                importanceSection(detail)
                backtestSection(detail)
                Section {
                    Button("Umbenennen", systemImage: "pencil") {
                        newName = currentName
                        renaming = true
                    }
                    Button("Projekt löschen", systemImage: "trash", role: .destructive) { deleting = currentName }
                }
            } else {
                Section { LabeledContent(currentName) { ProgressView() } }
            }
        }
        .navigationTitle(currentName)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $training) { goal in
            ArgusTrainingSheet(project: currentName, goal: goal, defaults: detail?.standard) { await reload() }
        }
        .alert("Projekt umbenennen", isPresented: $renaming) {
            TextField("Name", text: $newName)
                .textInputAutocapitalization(.never)
            Button("Abbrechen", role: .cancel) {}
            Button("Umbenennen") {
                let target = newName
                Task {
                    await act { try await $0.renameArgusProject(currentName, to: target) }
                    if failure == nil { currentName = target; await reload() }
                }
            }
        }
        .confirmsDeletion($deleting, name: { $0 }, message: "Falldaten, Modell und Vorhersage dieses Projekts verschwinden. Lagevoraussichten mit diesem Projekt zeigen danach einen Fehler.") { project in
            Task {
                await act { try await $0.deleteArgusProject(project) }
                if failure == nil { dismiss() }
            }
        }
        .alert("Hinweis", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
        .refreshable { await reload() }
        .task(id: currentName) {
            while !Task.isCancelled {
                await reload()
                try? await Task.sleep(for: .seconds(detail?.training == nil && detail?.auftrag == nil ? 20 : 3))
            }
        }
    }

    @ViewBuilder private func modelSection(_ detail: ArgusProjectDetail) -> some View {
        Section {
            if let modell = detail.modell {
                LabeledContent("Trainiert bis", value: ArgusFormat.day(modell.trainiertBis))
                if let faelle = modell.faelle { LabeledContent("Fälle", value: "\(faelle)") }
                if let runden = modell.runden { LabeledContent("Runden", value: "\(runden)") }
                if let merkmale = modell.merkmale { LabeledContent("Merkmale", value: "\(merkmale)") }
                if let erstellt = modell.erstellt { LabeledContent("Erstellt", value: ArgusFormat.dateTime(erstellt)) }
            } else {
                Text("Noch kein Modell. Falldaten hochladen und neu trainieren.")
                    .foregroundStyle(.secondary)
            }
            if let vorhersage = detail.vorhersage {
                LabeledContent("Vorhersage", value: ArgusFormat.dateTime(vorhersage.erzeugt ?? ""))
                if let tage = vorhersage.tage, let first = tage.first, let last = tage.last {
                    LabeledContent("Reicht", value: "\(ArgusFormat.day(first)) – \(ArgusFormat.day(last))")
                }
                if vorhersage.veraltet == true {
                    Label("Wird demnächst neu berechnet", systemImage: "hourglass")
                        .foregroundStyle(.secondary)
                }
            }
            if let search = detail.letzteSuche, let points = search.kurve, points.count > 1 {
                ArgusQualityChart(points: points)
                if let grund = search.grund, !grund.isEmpty {
                    Text("Suche beendet: \(grund)").font(.caption).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Modell")
        }
    }

    @ViewBuilder private func casesSection(_ detail: ArgusProjectDetail) -> some View {
        if let faelle = detail.faelle {
            Section("Falldaten") {
                if let gelesen = faelle.gelesen { LabeledContent("Gelesen", value: "\(gelesen)") }
                if let genutzt = faelle.genutzt { LabeledContent("Genutzt", value: "\(genutzt)") }
                if let nachgetragen = faelle.koordinatenNachgetragen, nachgetragen > 0 {
                    LabeledContent("Koordinaten ergänzt", value: "\(nachgetragen)")
                }
                if let letzter = faelle.letzterFall, !letzter.isEmpty { LabeledContent("Letzter Fall", value: ArgusFormat.day(letzter)) }
                ForEach((faelle.ausgeschlossen ?? [:]).sorted { $0.value > $1.value }, id: \.key) { grund, anzahl in
                    LabeledContent("Ausgeschlossen: \(grund)", value: "\(anzahl)")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder private func importSection(_ detail: ArgusProjectDetail) -> some View {
        if let check = detail.letzterImport {
            let hinweise = check.hinweise ?? []
            let wann = check.zeit.map { " vom \(ArgusFormat.dateTime($0))" } ?? ""
            Section {
                if let neu = check.zeilenNeu { LabeledContent("Zeilen in der Datei", value: "\(neu)") }
                if let netto = check.netto { LabeledContent("Neue Fälle", value: "\(netto)") }
                if let doppelt = check.doppelt, doppelt > 0 { LabeledContent("Schon vorhanden", value: "\(doppelt)") }
                ForEach(hinweise, id: \.self) { hinweis in
                    Label(hinweis, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .symbolRenderingMode(.multicolor)
                }
            } header: {
                Text("Letzter Import")
            } footer: {
                Text(hinweise.isEmpty
                     ? "Die Datei\(wann) war in Ordnung."
                     : "Hinweise zur Datei\(wann). Die Fälle wurden übernommen; fehlen Daten oder sind Angaben falsch, den Export korrigiert nachliefern.")
            }
        }
    }

    @ViewBuilder private func importanceSection(_ detail: ArgusProjectDetail) -> some View {
        if let items = detail.wichtigkeit, !items.isEmpty {
            Section {
                ForEach(items, id: \.gruppe) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        LabeledContent(item.gruppe, value: "\(ArgusFormat.number(item.prozent)) %")
                        ProgressView(value: min(max(item.prozent, 0), 100), total: 100)
                    }
                }
            } header: {
                Text("Was das Modell nutzt")
            } footer: {
                Text("Anteil der Merkmalsgruppen an den Entscheidungen des Modells.")
            }
        }
    }

    @ViewBuilder private func backtestSection(_ detail: ArgusProjectDetail) -> some View {
        Section {
            if let rb = detail.rueckblick {
                if let zeitraum = rb.zeitraum { LabeledContent("Zeitraum", value: zeitraum) }
                if let faelle = rb.faelle { LabeledContent("Fälle im Test", value: ArgusFormat.number(faelle)) }
                ForEach(rb.ergebnisse, id: \.verfahren) { result in
                    LabeledContent(result.verfahren, value: ArgusFormat.percent(result.treffer) + (result.ci95.map { " (\(ArgusFormat.percent($0.first ?? 0))–\(ArgusFormat.percent($0.last ?? 0)))" } ?? ""))
                }
            }
            Button("Rückblick-Test starten", systemImage: "clock.arrow.circlepath") {
                Task { await act { try await $0.startArgusBacktest(currentName) } }
            }
            .disabled(detail.modell == nil)
        } header: {
            Text("Rückblick-Test")
        } footer: {
            Text("Prüft an zurückliegenden Wochen, wie viele Fälle in den 5 % auffälligsten Kacheln lagen, verglichen mit einfachen Verfahren.")
        }
    }

    private func reload() async {
        guard let client = model.client else { return }
        do {
            detail = try await client.argusProject(currentName)
        } catch {
            if detail == nil { failure = error.localizedDescription }
        }
    }

    private func act(_ action: (APIClient) async throws -> Void) async {
        guard let client = model.client else { return }
        do {
            try await action(client)
            await reload()
        } catch {
            failure = error.localizedDescription
        }
    }
}

extension ArgusTrainingGoal: Identifiable {
    var id: String { rawValue }
}

/// Training läuft: Schritt, Versuche, Qualität und Verlauf; anhalten jederzeit.
private struct ArgusLiveSection: View {
    let live: ArgusLiveTraining
    let stop: () async -> Void
    @State private var confirming = false

    var body: some View {
        Section {
            LabeledContent(live.phaseTitle) { ProgressView() }
            if let sekunden = live.sekunden { LabeledContent("Dauer", value: Format.clock(TimeInterval(sekunden))) }
            if let versuche = live.versuche { LabeledContent("Versuche", value: "\(versuche)") }
            if let qualitaet = live.qualitaet { LabeledContent("Verbesserung", value: "\(ArgusFormat.number(qualitaet)) %") }
            if let points = live.kurve, points.count > 1 { ArgusQualityChart(points: points) }
            Button("Training beenden", systemImage: "stop.circle") { confirming = true }
        } header: {
            Text("Training läuft")
        } footer: {
            Text("Beenden behält das beste bisher gefundene Modell.")
        }
        .confirmationDialog("Training beenden?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Beenden") { Task { await stop() } }
        } message: {
            Text("Argus trainiert das beste bisher gefundene Modell fertig.")
        }
    }
}

/// Verlauf der Modellqualität über die Trainingszeit.
private struct ArgusQualityChart: View {
    let points: [[Double]]

    var body: some View {
        Chart {
            ForEach(points.indices, id: \.self) { i in
                if points[i].count >= 2 {
                    LineMark(x: .value("Minuten", points[i][0]), y: .value("Verbesserung", points[i][1]))
                }
            }
        }
        .chartXAxisLabel("Minuten")
        .chartYAxisLabel("Verbesserung %")
        .frame(height: 140)
        .accessibilityLabel("Verlauf der Modellqualität")
    }
}

/// Training starten: optional neue Falldaten (CSV) und, beim neuen Modell, die Stopp-Regeln.
private struct ArgusTrainingSheet: View {
    let project: String
    let goal: ArgusTrainingGoal
    let defaults: ArgusStopRulesOptional?
    let started: () async -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var file: (name: String, data: Data)?
    @State private var importing = false
    @State private var geduld = 40
    @State private var verbesserung = 0.5
    @State private var minuten = 60.0
    @State private var busy = false
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button(file == nil ? "CSV-Datei wählen" : "Andere Datei wählen", systemImage: "doc.badge.plus") { importing = true }
                    if let file {
                        LabeledContent(file.name, value: ByteCountFormatter.string(fromByteCount: Int64(file.data.count), countStyle: .file))
                    }
                } header: {
                    Text("Falldaten")
                } footer: {
                    Text(goal == .neu
                         ? "Ersetzt die Falldaten des Projekts. Ohne Datei werden die vorhandenen Fälle neu trainiert. Die äußersten Fälle legen das Gebiet fest (innerhalb Hamburgs). Falldaten bleiben auf dem Server."
                         : "Neue Fälle werden an die vorhandenen angehängt; doppelte erkennt Argus.")
                }
                if goal == .neu {
                    Section {
                        Stepper("Geduld: \(geduld) Versuche", value: $geduld, in: 5...500, step: 5)
                        Stepper("Mindestens \(ArgusFormat.number(verbesserung)) % besser", value: $verbesserung, in: 0.1...10, step: 0.1)
                        Stepper("Höchstens \(Int(minuten)) Minuten", value: $minuten, in: 5...720, step: 5)
                    } header: {
                        Text("Wann aufhören")
                    } footer: {
                        Text("Die Suche endet, wenn seit der eingestellten Zahl von Versuchen keine Verbesserung um den Mindestwert kam, oder nach der Höchstdauer.")
                    }
                }
                if let failure {
                    Section { Text(failure).foregroundStyle(.red) }
                }
            }
            .navigationTitle(goal == .neu ? "Neu trainieren" : "Weitertrainieren")
            .navigationBarTitleDisplayMode(.inline)
            .fileImporter(isPresented: $importing, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
                guard case .success(let url) = result else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    file = (url.lastPathComponent, try Data(contentsOf: url))
                } catch {
                    failure = error.localizedDescription
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", systemImage: "xmark", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Starten", systemImage: "checkmark", role: .confirm, action: start)
                        .disabled(busy || (goal == .weiter && file == nil))
                }
            }
            .onAppear {
                if let defaults {
                    geduld = defaults.geduld ?? geduld
                    verbesserung = defaults.minVerbesserungProzent ?? verbesserung
                    minuten = defaults.minuten ?? minuten
                }
            }
        }
    }

    private func start() {
        busy = true
        Task {
            defer { busy = false }
            do {
                let rules = goal == .neu ? ArgusStopRules(geduld: geduld, minVerbesserungProzent: verbesserung, minuten: minuten) : nil
                try await model.client?.startArgusTraining(project, goal: goal, cases: file?.data, rules: rules)
                await started()
                dismiss()
            } catch {
                failure = error.localizedDescription
            }
        }
    }
}

/// Anzeigeformate für Werte aus Argus Predict.
enum ArgusFormat {
    /// „2026-10-23“ → „23.10.2026“.
    static func day(_ iso: String?) -> String {
        guard let iso, let date = Voraussicht.date(String(iso.prefix(10))) else { return iso ?? "–" }
        return date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year().locale(Format.locale))
    }

    /// „2026-12-11 06:00“ → „11.12.2026, 06:00“.
    static func dateTime(_ text: String) -> String {
        guard text.count >= 16 else { return day(text) }
        return "\(day(String(text.prefix(10)))), \(text.dropFirst(11).prefix(5))"
    }

    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(Format.locale))
    }

    static func percent(_ fraction: Double) -> String {
        (fraction * 100).formatted(.number.precision(.fractionLength(1)).locale(Format.locale)) + " %"
    }
}
