import SwiftUI

/// Kurzübersicht zu einem angetippten Kartenobjekt.
struct QuickLookSheet: View {
    let selection: MapSelection
    /// Standort eines Ziels auf der Karte neu setzen.
    let placeTarget: (String) -> Void
    /// Markierung per Tipp auf die Karte verschieben.
    let moveObject: (String) -> Void
    /// Angetippte Stelle eines Standortverlaufs (Werte dort).
    var trackPoint: TrackPoint?
    /// Niedrige und halbe Stufe (schwebende Glaskarte): Kopfzeile ohne eigenen Hintergrund, reines Glas. Erst ganz
    /// aufgezogen bekommt die Kopfzeile ihren Hintergrund.
    var isFloating = false

    @Environment(AppModel.self) private var model
    @Environment(LageStore.self) private var lage
    @Environment(\.dismiss) private var dismiss
    @State private var actions = QuickLookActions()

    var body: some View {
        NavigationStack {
            Group {
                switch selection {
                case .member(let id):
                    if let member = lage.members[id] { MemberQuickLook(member: member) } else { gone }
                case .vehicle(let id):
                    if lage.vehicles[id] != nil { VehicleDetail(vehicleId: id) } else { gone }
                case .target(let id):
                    if lage.targets[id] != nil { TargetDetail(targetId: id, placeOnMap: placeTarget) } else { gone }
                case .object(let id):
                    if let object = lage.mapObjects[id] { MapObjectInfo(id: id, object: object.data, startMoving: moveObject, trackPoint: trackPoint) } else { gone }
                }
            }
            .environment(\.quickLookActions, actions)
            // Kein großer Leerraum zwischen Kopfzeile und Inhalt.
            .contentMargins(.top, 6, for: .scrollContent)
            // Unterhalb der vollen Höhe reines Liquid Glass: auch die dunkle Kante des Systems (Scroll-Rand) weglassen;
            // sie erscheint erst, wenn das Fenster hochgezogen ist und Inhalt unter der Kopfzeile durchläuft.
            .scrollEdgeEffectHidden(isFloating, for: .top)
            // Variante 2: Kopfzeile mit kleinen runden Knöpfen statt Navigationsleiste; so bleibt die Karte in der
            // niedrigen Höhe fast frei und die wichtigsten Angaben stehen trotzdem oben.
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                QuickLookHeader(
                    symbol: header.symbol,
                    tint: header.tint,
                    title: header.title,
                    subtitle: header.subtitle,
                    navigate: navigation.map { target in { model.navigate(to: target); dismiss() } },
                    actions: actions,
                    showsBackground: !isFloating,
                    close: { dismiss() }
                )
            }
        }
        // Gelöscht (auch von anderen): die Ansicht schließt sich.
        .onChange(of: exists) { _, now in
            if !now { dismiss() }
        }
    }

    private var exists: Bool {
        switch selection {
        case .member(let id): lage.members[id] != nil
        case .vehicle(let id): lage.vehicles[id] != nil
        case .target(let id): lage.targets[id] != nil
        case .object(let id): lage.mapObjects[id] != nil
        }
    }

    private var header: (symbol: String, tint: Color, title: String, subtitle: String) {
        switch selection {
        case .member(let id):
            let member = lage.members[id]
            return ("person.fill", Theme.force, member?.data.spitzname ?? "Fahnder", id == lage.selfId ? "Eigener Standort" : "Fahnder")
        case .vehicle(let id):
            let vehicle = lage.vehicles[id]?.data
            return ("car.fill", Theme.force, vehicle?.funkrufname ?? "Fahrzeug", vehicle?.bezeichnung ?? "")
        case .target(let id):
            let target = lage.targets[id]?.data
            return (target?.art.symbolName ?? "person.fill", Theme.target, target?.displayName ?? "Ziel",
                    [target?.art.title, target?.secondaryName].compactMap { $0 }.joined(separator: " · "))
        case .object(let id):
            let object = lage.mapObjects[id]?.data
            let layer = object.flatMap { lage.layers[$0.layerId]?.data.name }
            return (object?.typ.symbolName ?? "mappin", object.map { Color(hex: $0.farbe) } ?? Theme.accent,
                    object.map { $0.titel.isEmpty ? $0.typ.title : $0.titel } ?? "Objekt",
                    [object?.typ.title, layer].compactMap { $0 }.joined(separator: " · "))
        }
    }

    /// Wohin der blaue Knopf führt; `nil` ohne Standort oder ohne einzelnen Zielort (ÖPNV-Strecke ohne Fahrzeug).
    private var navigation: NavigationTarget? {
        let target: NavigationTarget
        switch selection {
        case .member:
            // Fahnder: Hinführen und Anrufen stehen in der Ansicht selbst.
            return nil
        case .vehicle(let id): target = .vehicle(id)
        case .target(let id): target = .target(id)
        case .object(let id):
            guard let object = lage.mapObjects[id]?.data, object.typ != .oepnvlinie || object.hasRealVehicle else { return nil }
            target = .object(id)
        }
        return model.resolve(target) == nil ? nil : target
    }

    private var gone: some View {
        ContentUnavailableView("Nicht mehr vorhanden", systemImage: "questionmark.circle")
    }
}

/// Schnellübersicht eines Fahnders mit Anruf- und Navigationsknopf.
struct MemberQuickLook: View {
    let member: Versioned<Member>

    @Environment(AppModel.self) private var model
    @Environment(LageStore.self) private var lage
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    private var position: Position? { lage.positions[member.id] }

    var body: some View {
        List {
            // Hinführen und Anrufen ganz oben, getrennt vom Rest.
            if member.id != lage.selfId, position != nil || PhoneNumber.callURL(member.data.telefon) != nil {
                Section {
                HStack(spacing: 12) {
                        if let url = PhoneNumber.callURL(member.data.telefon), member.id != lage.selfId {
                            Button { openURL(url) } label: {
                                Label("Anrufen", systemImage: "phone.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glass)
                            .tint(.green)
                        }
                        if position != nil, member.id != lage.selfId {
                            Button {
                                model.navigate(to: .member(member.id))
                                dismiss()
                            } label: {
                                Label("Hinführen", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                                    // Weiß auf Blau: In Listen färbt sonst die Tönung das Symbol blau auf blauem Grund.
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glassProminent)
                        }
                    }
                    .controlSize(.large)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }
            }
            Section {
                HStack(spacing: 16) {
                    Avatar(blobId: member.data.fotoBlob, fallbackText: member.data.spitzname, size: 72, tint: lage.isOnline(member.id) && member.data.aktiv ? .green : .gray)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(member.data.spitzname)
                            .font(.title2.weight(.bold))
                        Text(member.data.name)
                        Text(member.data.dienststelle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .listRowBackground(Color.clear)

            }

            Section("Status") {
                LabeledContent("Dienst", value: member.data.aktiv ? (lage.isOnline(member.id) ? "Verbunden" : "Nicht verbunden") : "Ruhemodus")
                LabeledContent("Unterwegs", value: lage.mobilityDescription(of: member.data))
                if let position {
                    LabeledContent("Position", value: Format.ago(position.date))
                    if let speed = position.spd, speed > 1 {
                        LabeledContent("Geschwindigkeit", value: "\((speed * 3.6).roundedInt ?? 0) km/h")
                    }
                } else {
                    LabeledContent("Position", value: "unbekannt")
                }
                if lage.operation.a?.memberId == member.id {
                    Label { Text("Hält die A-Position") } icon: { ASymbol(size: 22) }
                        .foregroundStyle(Theme.aPosition)
                    if member.id == lage.selfId {
                        Button("A abgeben", role: .destructive) {
                            lage.releaseA()
                            dismiss()
                        }
                    }
                }
                if !member.data.telefon.isEmpty {
                    LabeledContent("Handynummer", value: member.data.telefon)
                }
            }

            if let vehicle = lage.vehicle(of: member.data) {
                Section("Fahrzeug") {
                    NavigationLink {
                        VehicleDetail(vehicleId: vehicle.id)
                    } label: {
                        VehicleRow(vehicle: vehicle)
                    }
                }
            }
        }
        .navigationTitle(member.data.spitzname)
    }
}

/// Ansicht einer Markierung, Form oder Prognosezelle. Bearbeiten (mit Verschieben und Löschen) über den Knopf oben rechts.
struct MapObjectInfo: View {
    /// Restzeit als „m:ss“ bzw. „h:mm:ss“.
    static func countdown(until date: Date, now: Date) -> String {
        let seconds = max(Int(date.timeIntervalSince(now)), 0)
        let h = seconds / 3600, m = seconds / 60 % 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    let id: String
    let object: MapObject
    /// Startet das Verschieben per Tipp auf die Karte.
    let startMoving: (String) -> Void
    /// Standortverlauf: angetippte Stelle der Spur.
    var trackPoint: TrackPoint?

    @Environment(AppModel.self) private var model
    @Environment(LageStore.self) private var lage
    @Environment(LocalSettings.self) private var settings

    /// Eingeschaltete Weg-Zeit-Flächen dieses Geräts.
    private var reachModes: Binding<Set<ReachMode>> {
        Binding(
            get: { Set(ReachMode.allCases.filter(settings.isReachEnabled)) },
            set: { chosen in settings.disabledReachModes = Set(ReachMode.allCases.filter { !chosen.contains($0) }.map(\.rawValue)) }
        )
    }
    @Environment(\.dismiss) private var dismiss
    @State private var editing: EditorContext?

    private var isCell: Bool { object.wert != nil }
    private var title: String {
        // ÖPNV: Das Liniensymbol steht daneben, im Titel nur noch die Richtung (sofern nicht umbenannt).
        if let line = object.linie, object.typ.isTransit, object.titel.isEmpty || object.titel == "\(line.ref) → \(line.richtung)" {
            return line.richtung
        }
        return object.titel.isEmpty ? (isCell ? cellKind : object.typ.title) : object.titel
    }
    /// Kachel einer Lagevoraussicht oder Zelle eines älteren Argus-Imports.
    private var cellKind: String { object.vorlageId == nil ? "Prognosezelle" : "Lagevoraussicht" }
    /// Lagevoraussicht, zu der diese Kachel gehört (oder die Lagevoraussicht selbst).
    private var forecast: (id: String, object: MapObject)? {
        if object.typ == .lagevoraussicht { return (id, object) }
        guard let parentId = object.vorlageId, let parent = lage.mapObjects[parentId] else { return nil }
        return (parentId, parent.data)
    }
    private var layer: Versioned<Layer>? { lage.layers[object.layerId] }
    private var editable: Bool { !isCell && layer?.data.art != "argus" && settings.canEdit(layerId: object.layerId) }
    /// Kachel einer Lagevoraussicht, die man über die Lagevoraussicht bearbeiten darf.
    private var tileForecastEditable: Bool {
        guard object.typ != .lagevoraussicht, let forecast else { return false }
        return settings.canEdit(layerId: forecast.object.layerId)
    }

    var body: some View {
        List {
            // Standortverlauf: zuerst die Werte an der angetippten Stelle.
            if let trackPoint {
                TrackPointSection(point: trackPoint)
            }
            // Navigieren gehört in die Übersicht; eine ÖPNV-Strecke ohne Fahrzeug ist kein einzelner Zielort.
            if object.typ != .oepnvlinie || object.hasRealVehicle {
                NavigateHereSection {
                    model.navigate(to: .object(id))
                    dismiss()
                }
            }
            Section {
                HStack(spacing: 14) {
                    symbol
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.title3.weight(.bold))
                        Text([object.titel.isEmpty ? nil : (isCell ? cellKind : object.typ.title), layer?.data.name].compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .listRowBackground(Color.clear)
            }

            if object.typ == .fahndungsraum || object.radius != nil || object.trackerId != nil || (object.expiry != nil && !object.typ.isTransit) {
                Section {
                    if object.typ == .fahndungsraum, let since = object.since {
                        LabeledContent("Letzte Sichtung", value: "\(Format.time(since)), \(Format.ago(since))")
                        // Neue Sichtung direkt aus der Ansicht, ohne Bearbeiten.
                        if editable {
                            HStack {
                                Button("Jetzt", systemImage: "clock.arrow.circlepath") { updateSighting(here: false) }
                                if model.myPoint != nil {
                                    Button("Hier und jetzt", systemImage: "location.fill") { updateSighting(here: true) }
                                }
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                        }
                    }
                    if let radius = object.radius, object.typ == .kreis || object.typ == .haltestellen {
                        LabeledContent("Umkreis", value: Format.distance(radius))
                    }
                    if let trackerId = object.trackerId {
                        LabeledContent("Standort", value: "Tracker \(lage.trackers[trackerId]?.data.name ?? "unbekannt")")
                    }
                    if let expiry = object.expiry, !object.typ.isTransit {
                        LabeledContent("Löscht sich", value: Format.expiry(expiry))
                    }
                }
            }

            // Weg-Zeit-Flächen wählen wie bei ÖPNV-Strecke und Standortverlauf: Gewähltes als Pille mit „x“, Weiteres
            // über „+“. Gilt nur für dieses Gerät.
            if object.typ == .fahndungsraum {
                Section {
                    PillPicker(items: ReachMode.allCases, selection: reachModes, title: \.title, symbol: \.symbolName)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets())
                } header: {
                    Text("Auf der Karte zeigen")
                } footer: {
                    Text("Wie weit die Zielperson seit der letzten Sichtung gekommen sein kann, je Fortbewegungsart.")
                }
            }

            if object.typ == .geofence {
                Section("Alarm") {
                    LabeledContent("Auslöser", value: object.alarmsOnEntry ? "Betreten" : "Verlassen")
                    if let radius = object.radius { LabeledContent("Radius", value: Format.distance(radius)) }
                    ForEach(object.ziele ?? [], id: \.self) { id in
                        Label(lage.targets[id]?.data.displayName ?? "Gelöschtes Ziel", systemImage: lage.targets[id]?.data.art.symbolName ?? "questionmark")
                    }
                }
            }
            if object.typ == .verlauf, let interval = object.historyInterval {
                Section {
                    LabeledContent("Von", value: Format.dateTime(interval.lowerBound))
                    LabeledContent("Bis", value: object.zeitBis == nil ? "jetzt (läuft mit)" : Format.dateTime(interval.upperBound))
                    ForEach(object.historySubjects) { subject in
                        Text(model.title(of: subject))
                    }
                    Button("Im Verlauf öffnen", systemImage: "point.bottomleft.forward.to.point.topright.scurvepath") {
                        model.openHistory(of: object)
                        dismiss()
                    }
                } header: {
                    Text("Standortverlauf")
                }
            }
            if object.typ.isTransit, let line = object.linie {
                Section {
                    if let names = object.haltNamen, let first = names.first, let last = names.last {
                        LabeledContent("Abschnitt", value: "\(first) → \(last) (\(names.count) Halte)")
                    }
                    if object.typ == .oepnvfahrzeug || object.hasRealVehicle, let departure = object.since {
                        let state = object.fahrt.flatMap { TransitSimulation.state(object.punkte, path: object.weg ?? [], times: $0.zeiten) }
                            ?? TransitSimulation.state(object.punkte, typ: line.typ, path: object.weg ?? [], departure: departure)
                        if let state, let name = object.haltNamen?[safe: state.nextIndex] {
                            LabeledContent(state.atStop ? "Hält in" : "Nächster Halt", value: name)
                        } else {
                            LabeledContent("Status", value: Date.now < departure ? "Abfahrt \(Format.time(departure))" : "Angekommen")
                        }
                        if let end = TransitSimulation.endTime(of: object) {
                            LabeledContent("Ankunft Endhalt", value: Format.time(end))
                        }
                        // Wie verlässlich die Position ist: Echtzeit, Fahrplan oder im Takt bzw. nach Tempo geschätzt.
                        if let fahrt = object.fahrt {
                            if fahrt.reliability() == .realtime {
                                Label("Position nach Echtzeit", systemImage: "dot.radiowaves.left.and.right")
                                    .font(.caption)
                                    .foregroundStyle(.green)
                            } else {
                                Label("Position nach Fahrplan, keine Echtzeit", systemImage: "calendar")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Label("Position geschätzt (typisches Tempo)", systemImage: "questionmark.circle")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                    if object.typ == .oepnvlinie, let takt = object.takt {
                        LabeledContent("Fahrzeuge im Takt", value: "alle \(takt) Min.")
                    }
                    // Wie lange das Fahrzeug noch da ist (verschwindet fünf Minuten nach der Ankunft).
                    if let expiry = object.expiry {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            LabeledContent("Verschwindet in", value: Self.countdown(until: expiry, now: context.date))
                                .monospacedDigit()
                        }
                    }

                } header: {
                    Text("Fahrt")
                } footer: {
                    Text(object.fahrt == nil ? "Positionen nach typischem Tempo geschätzt, keine Echtzeitdaten." : "Daten: Transitous (DELFI u. a.), Echtzeit wo verfügbar.")
                }
            }

            if let forecast, let v = forecast.object.voraussicht {
                Section {
                    if object.typ != .lagevoraussicht {
                        LabeledContent("Lagevoraussicht", value: forecast.object.titel.isEmpty ? "Lagevoraussicht" : forecast.object.titel)
                    }
                    LabeledContent("Projekt", value: v.projekt)
                    Text(v.settingsText)
                    if v.isComputing || v.failed, let meldung = v.meldung, !meldung.isEmpty {
                        Label(meldung, systemImage: v.failed ? "exclamationmark.triangle.fill" : "hourglass")
                            .foregroundStyle(v.failed ? Color.red : Color.secondary)
                    } else if let summary = v.zusammenfassung, !summary.isEmpty {
                        Text(summary).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Argus Predict")
                }
            }

            if let wert = object.wert {
                Section {
                    LabeledContent("Prognosefaktor", value: wert.formatted(.number.precision(.fractionLength(1)).locale(Format.locale)))
                } footer: {
                    Text("Wie viel wahrscheinlicher hier ein Ereignis ist als im Durchschnitt des Gebiets.")
                }
            }
            if !object.notiz.isEmpty {
                Section(isCell ? "Details" : "Notiz") {
                    Text(object.notiz)
                        .textSelection(.enabled)
                }
            }
            if let attachments = object.anhaenge, !attachments.isEmpty {
                AttachmentsSection(attachments: .constant(attachments), editable: false)
            }

            Section {
                if !editable, !isCell, layer?.data.art != "argus" {
                    Label(settings.permanentLayerUnlocked ? "Hier sind nur dauerhafte Orte bearbeitbar." : "Dauerhafte Orte sind gesperrt. Zum Bearbeiten unter Mehr, Instanzen „Dauerhafte Orte bearbeiten“ öffnen.", systemImage: "lock.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if let current = lage.mapObjects[id] {
                    Text("Zuletzt geändert von \(lage.name(of: current.updatedBy)), \(Format.ago(current.updatedDate))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(title)
        // Kacheln sind nicht einzeln änderbar: Der Stift öffnet die ganze Lagevoraussicht.
        .editAction(enabled: editable || tileForecastEditable) {
            if let forecast, object.typ != .lagevoraussicht {
                editing = EditorContext(id: forecast.id, object: forecast.object, isNew: false)
            } else {
                editing = EditorContext(id: id, object: object, isNew: false)
            }
        }
        .sheet(item: $editing) { context in
            MapObjectEditor(context: context, startMoving: startMoving)
                .presentationDetents([.medium, .large])
        }
    }

    private func updateSighting(here: Bool) {
        guard var room = lage.mapObjects[id]?.data else { return }
        room.zeit = (Date.now.timeIntervalSince1970 * 1000).rounded()
        if here, let point = model.myPoint { room.punkte = [point] }
        lage.saveMapObject(room, id: id)
    }

    @ViewBuilder private var symbol: some View {
        let color = Color(hex: object.farbe)
        if object.typ.isTransit, let badge = object.transitBadge {
            LineBadge(line: badge, size: 20)
                .frame(minWidth: 44, minHeight: 44)
        } else if object.typ == .marker || object.typ == .text || object.typ == .haltestellen {
            Image(systemName: object.typ == .marker ? (object.symbol.isEmpty ? "mappin" : object.symbol) : object.typ.symbolName)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(color, in: .circle)
        } else {
            RoundedRectangle(cornerRadius: 6)
                .fill(color.opacity(0.6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(color, lineWidth: 2))
                .frame(width: 44, height: 44)
        }
    }
}

/// Angetippte Stelle einer Spur: Spur, Punkt und Anteil bis zum nächsten Punkt, mit dem Namen der Spur.
struct TrackPoint {
    let spur: Spur
    let index: Int
    let fraction: Double
    let title: String
}

/// Werte an der angetippten Stelle eines Standortverlaufs.
struct TrackPointSection: View {
    let point: TrackPoint

    var body: some View {
        let sample = point.spur.sample(index: point.index, fraction: point.fraction)
        let punkt = sample.punkt
        Section {
            LabeledContent("Zeit", value: (sample.between ? "etwa " : "") + Format.dateTime(punkt.date))
            if let speed = sample.speed {
                LabeledContent("Geschwindigkeit", value: "\((speed.value * 3.6).roundedInt ?? 0) km/h" + (speed.estimated ? " (geschätzt)" : ""))
            }
            LabeledContent("Quelle", value: [punkt.quelle.title, punkt.info, sample.between ? "zwischen zwei Punkten" : nil].compactMap { $0 }.joined(separator: " · "))
        } header: {
            Label(point.title, systemImage: punkt.quelle.symbol)
        }
    }
}
