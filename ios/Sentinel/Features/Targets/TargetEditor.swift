import MapKit
import SwiftUI

// Ziel anlegen und bearbeiten: Angaben, Standort, Tracker und „unterwegs“-Bindung.

struct TargetEditor: View {
    let context: TargetEditorContext
    /// Nach dem Sichern, mit der Kennung des Ziels (z. B. um ein neu angelegtes Ziel gleich zu verbinden).
    var onSave: ((String) -> Void)?

    @Environment(AppModel.self) private var model
    @Environment(LageStore.self) private var lage
    @Environment(\.dismiss) private var dismiss
    @State private var target: Target
    /// Geburtsdatum als Text; leer heißt unbekannt.
    @State private var birthText: String
    @State private var showsDelete = false
    @State private var showsPicker = false
    @State private var isGeocoding = false
    @State private var locationFailure: String?
    @State private var relationEditing: RelationEditorContext?
    @State private var choosingTracker = false
    @State private var groupEditing: TargetGroupEditorContext?

    init(context: TargetEditorContext, onSave: ((String) -> Void)? = nil) {
        self.context = context
        self.onSave = onSave
        var target = context.target
        target.normalize()
        _target = State(initialValue: target)
        _birthText = State(initialValue: target.birthDateText)
    }

    private var birthDate: Date? { Target.parseBirthDate(birthText) }
    private var birthTextInvalid: Bool { !birthText.trimmingCharacters(in: .whitespaces).isEmpty && birthDate == nil }

    private var isEmpty: Bool {
        [target.vorname, target.nachname, target.bezeichnung, target.kennzeichen, target.anschrift, target.hinweise]
            .allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty } && target.anhaenge.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                // Die Art steht fest: Sie wurde beim Anlegen gewählt (Zielperson, Zielfahrzeug oder Zielobjekt).
                switch target.art {
                case .person:
                    Section("Person") {
                        TextField("Vorname", text: $target.vorname)
                            .clearable($target.vorname)
                        TextField("Nachname", text: $target.nachname)
                            .clearable($target.nachname)
                        HStack {
                            TextField("Geburtsdatum (TT.MM.JJJJ)", text: $birthText)
                                .keyboardType(.numbersAndPunctuation)
                                .clearable($birthText)
                            if let birthDate, let age = Target.age(of: birthDate) {
                                Text("\(age) Jahre")
                                    .foregroundStyle(.secondary)
                            } else if birthTextInvalid {
                                Text("Datum prüfen")
                                    .foregroundStyle(.red)
                            }
                        }
                        TextField("Geburtsort", text: $target.geburtsort)
                            .clearable($target.geburtsort)
                        TextField("Staatsangehörigkeit", text: $target.staatsangehoerigkeit)
                            .clearable($target.staatsangehoerigkeit)
                    }
                case .fahrzeug:
                    Section("Fahrzeug") {
                        TextField("Fahrzeug, z. B. BMW 3er dunkelblau", text: $target.bezeichnung)
                            .clearable($target.bezeichnung)
                        TextField("Kennzeichen", text: $target.kennzeichen)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .clearable($target.kennzeichen)
                    }
                case .objekt:
                    Section("Objekt") {
                        TextField("Objekt, z. B. Mehrfamilienhaus, Firmengebäude", text: $target.bezeichnung)
                            .clearable($target.bezeichnung)
                        // Vorschläge während der Eingabe; ein gewählter Vorschlag setzt auch den Standort.
                        AddressCompletionField(address: $target.anschrift, near: target.standort?.point ?? model.myPoint) { point in
                            target.standort = TimedPoint(point)
                            target.quelle = .hand
                        }
                    }
                }

                legacySection

                // Wie „Zur Gruppe hinzufügen“ in der Zielliste: vorhandene Gruppe wählen oder gleich eine neue anlegen.
                Section {
                    Menu {
                        if target.gruppeId == nil {
                            Button("Keine", systemImage: "checkmark") {}
                        } else {
                            Button("Keine") { target.gruppeId = nil }
                        }
                        ForEach(lage.sortedTargetGroups) { group in
                            Button(group.data.name, systemImage: target.gruppeId == group.id ? "checkmark" : group.data.symbol) {
                                target.gruppeId = group.id
                            }
                        }
                        Divider()
                        Button("Neue Gruppe …", systemImage: "folder.badge.plus") {
                            groupEditing = TargetGroupEditorContext(id: LageStore.newId(), group: TargetGroup(name: ""), isNew: true)
                        }
                    } label: {
                        HStack {
                            Text("Gruppe").foregroundStyle(.primary)
                            Spacer()
                            Text(target.gruppeId.flatMap { lage.targetGroups[$0]?.data.name } ?? "Keine")
                                .foregroundStyle(.secondary)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                // Halter, Fahrer, Bewohner, Anschrift: als eigene Ziele angelegt und hier verbunden.
                if context.isNew {
                    Section("Beziehungen") {
                        Text("Nach dem Sichern lassen sich Personen, Fahrzeuge und Objekte verbinden.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    RelationsSection(targetId: context.id, opensTargets: false, editing: $relationEditing)
                }

                // „Unterwegs“ (zu Fuß, Fahrzeug, ÖPNV, Gebäude) steht nur in der Übersicht, schnell erreichbar.

                AttachmentsSection(attachments: $target.anhaenge, marksTitlePhoto: true)

                Section("Notizen") {
                    TextField(notesPrompt, text: $target.hinweise, axis: .vertical)
                        .lineLimit(4...20)
                        .clearable($target.hinweise)
                }

                locationSection

                if !context.isNew {
                    Section {
                        Button("Ziel löschen", systemImage: "trash", role: .destructive) { showsDelete = true }
                    }
                }
            }
            .navigationTitle(context.isNew ? "Neu: \(target.art.title)" : "\(target.art.title) bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", systemImage: "xmark", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern", systemImage: "checkmark", role: .confirm, action: save)
                        .disabled(isEmpty || birthTextInvalid)
                }
            }
            .alert("„\(target.displayName)“ für alle löschen?", isPresented: $showsDelete) {
                Button("Abbrechen", role: .cancel) {}
                Button("Löschen", role: .destructive) {
                    lage.delete(Target.self, id: context.id)
                    dismiss()
                }
            }
            .relationEditor($relationEditing, ownId: context.id)
            .sheet(item: $groupEditing) { group in
                TargetGroupEditor(context: group) { target.gruppeId = group.id }
            }
            .sheet(isPresented: $choosingTracker) {
                TrackerChoiceSheet(selected: target.trackerId) { id in
                    target.trackerId = id
                    target.quelle = id == nil ? .hand : .tracker
                }
            }
            .sheet(isPresented: $showsPicker) {
                LocationPickerSheet(title: "Standort wählen", initial: target.standort?.point ?? lage.targets[context.id].flatMap { lage.position(ofTarget: $0)?.point }) { point in
                    target.standort = TimedPoint(point)
                    target.quelle = .hand
                }
            }
        }
    }


    /// Frühere Freitextangaben (Halter beim Fahrzeug, Wohnanschrift und genutztes Fahrzeug bei der Person, Bewohner
    /// beim Objekt) bleiben sichtbar und lassen sich leeren, sobald sie als Beziehung angelegt sind.
    @ViewBuilder private var legacySection: some View {
        let address = target.art != .objekt && !target.anschrift.isEmpty
        let person = target.art != .person && !(target.vorname.isEmpty && target.nachname.isEmpty)
        let plate = target.art == .person && !target.kennzeichen.isEmpty
        if address || person || plate {
            Section {
                if person {
                    LabeledContent("Person", value: [target.vorname, target.nachname].filter { !$0.isEmpty }.joined(separator: " "))
                }
                if address {
                    LabeledContent("Anschrift", value: target.anschrift)
                }
                if plate {
                    LabeledContent("Genutztes Fahrzeug", value: target.kennzeichen)
                }
                Button("Frühere Angaben entfernen", systemImage: "eraser", role: .destructive) {
                    if person { target.vorname = ""; target.nachname = "" }
                    if address { target.anschrift = "" }
                    if plate { target.kennzeichen = "" }
                }
            } header: {
                Text("Frühere Angaben")
            } footer: {
                Text("Bitte als eigenes Ziel anlegen und unter „Beziehungen“ verbinden, danach hier entfernen.")
            }
        }
    }

    private var notesPrompt: String {
        switch target.art {
        case .person: "Merkmale, Kleidung, Sachverhalt, Hinweise, Eigensicherung, Maßnahmen …"
        case .fahrzeug: "Besonderheiten, Sachverhalt, Hinweise, Maßnahmen …"
        case .objekt: "Zugänge, Etage, Klingelschild, Sachverhalt, Hinweise, Maßnahmen …"
        }
    }

    // MARK: Standort

    private var trackerName: String? {
        target.trackerId.flatMap { id in lage.trackers[id].map { "\($0.data.name) (\($0.data.providerTitle))" } }
    }

    @ViewBuilder private var locationSection: some View {
        Section {
            if let trackerName {
                LabeledContent {
                    Text("live")
                } label: {
                    Label("Tracker \(trackerName)", systemImage: "antenna.radiowaves.left.and.right")
                }
            }
            if let standort = target.standort {
                LabeledContent {
                    Text(Format.ago(standort.date))
                } label: {
                    Label("Von Hand gesetzt", systemImage: "mappin")
                }
                Map(initialPosition: .camera(MapCamera(centerCoordinate: standort.point.coordinate, distance: 700)), interactionModes: []) {
                    Marker("", systemImage: target.art.symbolName, coordinate: standort.point.coordinate)
                        .tint(Theme.target)
                }
                .id("\(standort.lat),\(standort.lon)")
                .frame(height: 130)
                .clipShape(.rect(cornerRadius: 12))
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
            }
            if trackerName == nil, target.standort == nil {
                Label("Kein Standort, das Ziel erscheint noch nicht auf der Karte.", systemImage: "mappin.slash")
                    .foregroundStyle(.secondary)
            }
            if let locationFailure {
                Label(locationFailure, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            Menu {
                Button("Auf der Karte oder per Adresse wählen …", systemImage: "map") { showsPicker = true }
                if !target.anschrift.trimmingCharacters(in: .whitespaces).isEmpty {
                    Button("Anschrift als Standort", systemImage: "house") { Task { await geocodeAddress() } }
                }
                if let mine = model.myPoint {
                    Button("Mein Standort", systemImage: "location.fill") {
                        target.standort = TimedPoint(mine)
                        target.quelle = .hand
                    }
                }
                if target.supportsDynamicSource {
                    // Dieselbe Tracker-Auswahl wie unter „Unterwegs“ und im Fahrzeug-Editor (mit letzter Position).
                    Button(trackerName.map { "GPS-Tracker: \($0) …" } ?? "GPS-Tracker wählen …", systemImage: "antenna.radiowaves.left.and.right") {
                        choosingTracker = true
                    }
                }
                if target.standort != nil {
                    Divider()
                    Button("Von Hand gesetzten Standort entfernen", systemImage: "trash", role: .destructive) { target.standort = nil }
                }
            } label: {
                HStack {
                    Label(target.standort == nil && target.trackerId == nil ? "Standort festlegen" : "Standort ändern", systemImage: "mappin.and.ellipse")
                    Spacer()
                    if isGeocoding { ProgressView() }
                }
            }
        } header: {
            Text("Standort")
        } footer: {
            Text("Mit Tracker erscheint das Ziel live auf der Karte; der von Hand gesetzte Standort tritt dann zurück. Tracker werden unter Mehr, Tracker verwaltet.")
        }
    }

    private func geocodeAddress() async {
        isGeocoding = true
        defer { isGeocoding = false }
        let placemarks = try? await CLGeocoder().geocodeAddressString(target.anschrift, in: nil, preferredLocale: Locale(identifier: "de_DE"))
        if let coordinate = placemarks?.first?.location?.coordinate {
            target.standort = TimedPoint(GeoPoint(coordinate))
            locationFailure = nil
        } else {
            locationFailure = "Die Anschrift wurde nicht gefunden."
        }
    }

    private func save() {
        var result = target
        result.birthDate = birthDate
        result.fahrzeugFotoBlob = nil
        result.fotoBlob = result.anhaenge.first(where: { $0.art == .bild })?.blobId
        if lage.put(result, id: context.id) {
            onSave?(context.id)
            dismiss()
        }
    }
}
