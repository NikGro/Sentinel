import MapKit
import SentinelKern
import SwiftUI

/// Ziele-Tab: Suche, nach Gruppen geordnet, Antippen öffnet die Zielansicht. „Auswählen“ ordnet mehrere Ziele einer
/// Gruppe zu; Gruppen lassen sich anlegen, umbenennen, umfärben und löschen (gleich wie auf Android).
struct Zielliste: View {
    @Environment(AppModell.self) private var modell
    let aufKarte: (KartenObjekt) -> Void
    /// Neues Ziel: weiter auf der Karte (Ort antippen).
    var anlegen: (Anlegbar) -> Void = { _ in }
    var hinfuehren: (String) -> Void = { _ in }
    /// Zielperson auf der ÖPNV-Karte in ein Fahrzeug einsteigen lassen.
    var oepnvEinsteigen: (String) -> Void = { _ in }
    @State private var suche = ""
    @State private var auswahl = Set<String>()
    @State private var bearbeitungsmodus: EditMode = .inactive
    @State private var gruppe: GruppenBearbeitung?
    @State private var pfad = NavigationPath()

    var body: some View {
        let stand = modell.stand
        let abschnitte = Zielverzeichnis.shared.abschnitte(stand: stand, suche: suche)
        NavigationStack(path: $pfad) {
            List(selection: bearbeitungsmodus.isEditing ? $auswahl : nil) {
                ForEach(Array(abschnitte.enumerated()), id: \.offset) { _, a in
                    Section {
                        if a.ziele.isEmpty { Text(a.leer).foregroundStyle(.secondary) }
                        ForEach(a.ziele, id: \.id) { z in zeile(z.id) }
                    } header: {
                        HStack {
                            if let art = a.art {
                                Label(a.titel, systemImage: art == .person ? "person.fill" : (art == .fahrzeug ? "car.fill" : "house.fill"))
                            } else if let farbe = a.farbe {
                                Label { Text(a.titel) } icon: { Circle().fill(Color(hex: farbe)).frame(width: 10, height: 10) }
                            } else {
                                Text(a.titel)
                            }
                            Spacer()
                            if let gid = a.gruppeId, let g = stand.zielgruppen[gid] {
                                Button("Bearbeiten", systemImage: "pencil") { gruppe = GruppenBearbeitung(id: gid, gruppe: g.data) }
                                    .labelStyle(.iconOnly)
                            }
                        }
                    }
                }
            }
            .environment(\.editMode, $bearbeitungsmodus)
            // Wie bisher: Kopf mit Titel und Plus in einer Zeile, Suchfeld darunter; im Auswahlmodus die Navigationsleiste.
            .contentMargins(.top, bearbeitungsmodus.isEditing ? 0 : 20, for: .scrollContent)
            .toolbar(bearbeitungsmodus.isEditing ? .visible : .hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                if !bearbeitungsmodus.isEditing {
                    Tabkopf(titel: "Ziele", suche: $suche, hinweis: "Name, Kennzeichen, Anschrift") {
                        Menu {
                            ForEach(AnlegbarCompanion.shared.ziele.indices, id: \.self) { i in
                                let z = AnlegbarCompanion.shared.ziele[i]
                                Button(z.titel, systemImage: z.symbol.sf) { anlegen(z) }
                            }
                            Divider()
                            Button("Gruppe", systemImage: "folder.badge.plus") { neueGruppe() }
                        } label: {
                            Label("Ziel anlegen", systemImage: "plus")
                        }
                    }
                }
            }
            .overlay {
                if stand.ziele.isEmpty {
                    ContentUnavailableView("Noch keine Ziele", systemImage: "person.crop.rectangle.stack", description: Text("Über „+“ auf der Karte anlegen."))
                } else if abschnitte.isEmpty {
                    ContentUnavailableView.search(text: suche)
                }
            }
            .navigationTitle(bearbeitungsmodus.isEditing ? "\(auswahl.count) ausgewählt" : "Ziele")
            .toolbar {
                if bearbeitungsmodus.isEditing {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Fertig") { auswahl = []; bearbeitungsmodus = .inactive }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Menu("Zur Gruppe") {
                            ForEach(stand.zielgruppenSortiert, id: \.id) { g in
                                Button(g.data.name) { zuordnen(g.id) }
                            }
                            Button("Neue Gruppe …", systemImage: "plus") { neueGruppe() }
                            Button("Aus der Gruppe nehmen", systemImage: "minus.circle") { zuordnen(nil) }
                        }
                        .disabled(auswahl.isEmpty)
                    }
                }
            }
            .navigationDestination(for: String.self) { id in
                Zielansicht(id: id, aufKarte: { aufKarte(KartenObjekt(art: .ziel, id: id)) }, hinfuehren: { hinfuehren(id) }, oepnvEinsteigen: { oepnvEinsteigen(id) })
            }
            .sheet(item: $gruppe) { b in
                GruppeBearbeiten(bearbeitung: b) { neueId in
                    if b.id == nil, !auswahl.isEmpty { zuordnen(neueId) }
                }
            }
        }
    }

    private func neueGruppe() {
        gruppe = GruppenBearbeitung(id: nil, gruppe: Zielgruppen.shared.neu(name: "", farbe: Zielgruppen.shared.vorschlag(stand: modell.stand)))
    }

    private func zuordnen(_ gruppeId: String?) {
        for paar in Zielverzeichnis.shared.zuordnen(stand: modell.stand, ids: Array(auswahl), gruppeId: gruppeId) {
            if let id = paar.first as? String, let z = paar.second { _ = modell.lage.setzen(art: .ziel, id: id, daten: z) }
        }
        auswahl = []
        bearbeitungsmodus = .inactive
    }

    @ViewBuilder
    private func zeile(_ id: String) -> some View {
        let stand = modell.stand
        if let z = stand.ziele[id], let info = Kurzinfo.companion.fuer(stand: stand, objekt: KartenObjekt(art: .ziel, id: id), jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000), ich: nil) {
            let heute = Calendar.current.dateComponents([.year, .month, .day], from: .now)
            let unter = Zielverzeichnis.shared.unterzeile(z: z.data, jahr: Int32(heute.year ?? 2026), monat: Int32(heute.month ?? 1), tag: Int32(heute.day ?? 1))
            HStack(spacing: 12) {
                Group {
                    if let foto = Anhaenge.shared.titelfoto(z: z.data) {
                        ServerBild(blobId: foto)
                    } else {
                        Image(systemName: info.symbol.sf)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color(hex: info.farbe))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color(hex: info.farbe).opacity(0.18))
                    }
                }
                .frame(width: 40, height: 40)
                .clipShape(.rect(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.titel).font(.headline)
                    if !unter.isEmpty { Text(unter).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 0)
                // Wie bisher: Kartenschalter direkt in der Zeile, dahinter der Pfeil.
                if !bearbeitungsmodus.isEditing {
                    Toggle("Auf der Karte", isOn: Binding(get: { stand.zielEingeblendet(id: id) }, set: { _ = modell.lage.zielEinblenden(zielId: id, sichtbar: $0) }))
                        .labelsHidden()
                        .accessibilityLabel("\(info.titel) auf der Karte")
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .contentShape(.rect)
            .onTapGesture { if !bearbeitungsmodus.isEditing { pfad.append(id) } }
            // Langer Druck startet wie bisher die Auswahl (Gruppe zuordnen).
            .onLongPressGesture(minimumDuration: 0.3) {
                if !bearbeitungsmodus.isEditing { auswahl = [id]; bearbeitungsmodus = .active }
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: bearbeitungsmodus.isEditing) { _, an in an }
            .accessibilityAction(named: "Auswählen") { auswahl = [id]; bearbeitungsmodus = .active }
            .tag(id)
            .accessibilityIdentifier("Ziel \(info.titel)")
        }
    }
}

struct GruppenBearbeitung: Identifiable {
    let id: String?
    let gruppe: Zielgruppe
}

/// Gruppe anlegen bzw. bearbeiten: Name, Farbe, Löschen (die Ziele bleiben, ohne Gruppe).
private struct GruppeBearbeiten: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let bearbeitung: GruppenBearbeitung
    let angelegt: (String) -> Void
    @State private var name = ""
    @State private var farbe = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Section("Farbe") {
                    HStack(spacing: 10) {
                        ForEach(Zielgruppen.shared.farben, id: \.self) { f in
                            Button { farbe = f } label: {
                                Circle().fill(Color(hex: f)).frame(width: 30, height: 30)
                                    .overlay { if f == farbe { Circle().strokeBorder(.primary, lineWidth: 3) } }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(f == farbe ? "Farbe gewählt" : "Farbe")
                        }
                    }
                }
                if let id = bearbeitung.id {
                    Section {
                        Button("Gruppe löschen", systemImage: "trash", role: .destructive) {
                            for paar in Zielverzeichnis.shared.gruppeLoesen(stand: modell.stand, gruppeId: id) {
                                if let zid = paar.first as? String, let z = paar.second { _ = modell.lage.setzen(art: .ziel, id: zid, daten: z) }
                            }
                            _ = modell.lage.loeschen(art: .zielgruppe, id: id)
                            schliessen()
                        }
                    } footer: { Text("Die Ziele bleiben erhalten, ohne Gruppe.") }
                }
            }
            .navigationTitle(bearbeitung.id == nil ? "Neue Gruppe" : "Gruppe bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(bearbeitung.id == nil ? "Anlegen" : "Sichern") {
                        let id = bearbeitung.id ?? Lage.companion.neueId()
                        _ = modell.lage.setzen(art: .zielgruppe, id: id, daten: Zielgruppen.shared.aendern(g: bearbeitung.gruppe, name: name, farbe: farbe))
                        angelegt(id)
                        schliessen()
                    }
                    .disabled(!Zielgruppen.shared.gueltig(name: name))
                }
            }
            .onAppear { name = bearbeitung.gruppe.name; farbe = bearbeitung.gruppe.farbe }
        }
        .presentationDetents([.medium])
    }
}

/// Zielansicht im Aufbau der bisherigen App (auch als Inhalt der Kurzübersicht auf der Karte): Standortquelle als drei
/// Kacheln, Unterwegs als Symbolumschalter, Karte mit Bild und Kurzangaben, Beziehungen, Anschrift mit Straßenbild,
/// Kennzeichen, Notizen, Fotos und „Zuletzt geändert“. „Bearbeiten“ öffnet den Editor.
struct Zielansicht: View {
    @Environment(AppModell.self) private var modell
    let id: String
    let aufKarte: () -> Void
    var standortSetzen: (() -> Void)?
    var hinfuehren: (() -> Void)?
    var oepnvEinsteigen: (() -> Void)?
    /// In der Kurzübersicht: Hinführen und Bearbeiten stehen in deren Kopfzeile (Bearbeiten über `bearbeitenAnfrage`).
    var kurz = false
    var bearbeitenAnfrage = 0
    @State private var bearbeiten = false
    @State private var einsteigen: BindungsArt?
    @State private var standortWahl = false
    @State private var trackerWahl = false

    private var jetzt: Int64 { Int64(Date.now.timeIntervalSince1970 * 1000) }
    private var heute: DateComponents { Calendar.current.dateComponents([.year, .month, .day], from: .now) }

    var body: some View {
        if let v = modell.stand.ziele[id] {
            List {
                if !kurz { hinfuehrenKnopf(v) }
                standort(v)
                unterwegs(v.data)
                insassen(v.data)
                karte(v.data)
                beziehungen()
                angaben(v.data)
                if !Anhaenge.shared.bilder(z: v.data).isEmpty || !Anhaenge.shared.dateien(z: v.data).isEmpty {
                    Section("Fotos und Dateien") { AnhaengeAbschnitt(ziel: v.data, aendern: { _ in }, nurAnsehen: true) }
                }
                Section {
                    Toggle("Auf der Karte zeigen", isOn: Binding(get: { modell.stand.zielEingeblendet(id: id) }, set: { _ = modell.lage.zielEinblenden(zielId: id, sichtbar: $0) }))
                } footer: {
                    Text("Zuletzt geändert von \(modell.stand.name(akteurId: v.updatedBy)), \(Format.shared.vor(ms: v.updatedAt, jetztMs: jetzt))")
                }
            }
            // Hinführen, Standort und Unterwegs eng beieinander (wie bisher).
            .listSectionSpacing(.compact)
            .navigationTitle(v.data.anzeigename)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { if !kurz { ToolbarItem(placement: .primaryAction) { Button("Bearbeiten") { bearbeiten = true } } } }
            .onChange(of: bearbeitenAnfrage) { _, _ in bearbeiten = true }
            .sheet(isPresented: $bearbeiten) {
                NavigationStack { ZielEditor(id: id, aufKarte: aufKarte, standortSetzen: standortSetzen) }
            }
            .sheet(item: Binding(get: { einsteigen.map { EinsteigenWahl(art: $0) } }, set: { einsteigen = $0?.art })) { w in
                einsteigenListe(w.art)
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $standortWahl) {
                Standortwahl(titel: "Standort setzen", anfang: v.data.standort.map { GeoPunkt(lat: $0.lat, lon: $0.lon) } ?? modell.stand.ortung(ziel: v, jetztMs: jetzt, tiefe: 0)?.punkt, zielId: id) { p in
                    guard let z = modell.stand.ziele[id]?.data else { return }
                    _ = modell.lage.setzen(art: .ziel, id: id, daten: Zieleditor.shared.standortSetzen(z: z, p: p, jetztMs: jetzt))
                }
            }
            .sheet(isPresented: $trackerWahl) {
                Trackerwahl(gewaehlt: v.data.trackerId) { t in
                    guard let z = modell.stand.ziele[id]?.data else { return }
                    _ = modell.lage.setzen(art: .ziel, id: id, daten: Zieleditor.shared.mitTracker(z: z, trackerId: t))
                }
                .presentationDetents([.medium, .large])
            }
        } else {
            ContentUnavailableView("Ziel nicht mehr vorhanden", systemImage: "questionmark.circle")
        }
    }

    private struct EinsteigenWahl: Identifiable {
        let art: BindungsArt
        var id: String { art.name }
    }

    @ViewBuilder private func hinfuehrenKnopf(_ v: Versioniert<Ziel>) -> some View {
        if let hinfuehren, modell.stand.ortung(ziel: v, jetztMs: jetzt, tiefe: 0) != nil {
            Section {
                Button(action: hinfuehren) {
                    Label("Hinführen", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                }
                .buttonStyle(.glassProminent)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }
    }

    private static func quelleKachel(_ q: Standortquelle) -> (titel: String, symbol: String) {
        switch q.name {
        case "APosition": ("A-Position", "a.circle.fill")
        case "Tracker": ("Tracker", "dot.radiowaves.left.and.right")
        default: ("Von Hand", "hand.tap.fill")
        }
    }

    /// Standortquelle wie bisher: drei Kacheln (Von Hand, A-Position, Tracker), darunter, was gerade gilt. Erneutes
    /// Antippen von „Von Hand“ setzt den Ort neu. Eingestiegen kommt der Standort vom Fahrzeug bzw. Gebäude.
    @ViewBuilder private func standort(_ v: Versioniert<Ziel>) -> some View {
        let z = v.data
        let gebunden = z.bindung.map { $0.art != .fuss && $0.zielId != nil } ?? false
        let quellen = Zieleditor.shared.quellen(z: z)
        let o = modell.stand.ortung(ziel: v, jetztMs: jetzt, tiefe: 0)
        if quellen.count > 1, !gebunden {
            Section("Standort") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(quellen, id: \.name) { q in
                            let k = Self.quelleKachel(q)
                            let aktiv = z.gewaehlteQuelle == q
                            Button { kachelTippen(z, q) } label: {
                                VStack(spacing: 3) {
                                    Image(systemName: k.symbol).font(.body.weight(.semibold))
                                    Text(k.titel).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                                }
                                .foregroundStyle(aktiv ? Color.white : Color.primary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(aktiv ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.secondary.opacity(0.14)), in: .rect(cornerRadius: 12))
                                .contentShape(.rect(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(k.titel)
                            .accessibilityValue(aktiv ? "aktiv" : "")
                            .sensoryFeedback(.selection, trigger: aktiv)
                        }
                    }
                    Text(Zieleditor.shared.quelleText(stand: modell.stand, z: z, jetztMs: jetzt))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .padding(.vertical, 2)
            }
        } else if z.art == .objekt, o == nil {
            Section("Standort") {
                Text("Noch kein Standort. Unter Bearbeiten die Anschrift wählen.").foregroundStyle(.secondary)
            }
        }
    }

    /// Kacheln wie bisher: „Von Hand“ öffnet immer die Standortwahl, „Tracker“ schaltet auf den verbundenen Tracker
    /// oder öffnet die Trackerwahl, „A-Position“ gilt sofort.
    private func kachelTippen(_ z: Ziel, _ q: Standortquelle) {
        switch q.name {
        case "Hand": standortWahl = true
        case "Tracker":
            if let neu = Zieleditor.shared.trackerKachel(z: z) { _ = modell.lage.setzen(art: .ziel, id: id, daten: neu) } else { trackerWahl = true }
        default: quelleSetzen(z, q.name)
        }
    }

    private func quelleSetzen(_ z: Ziel, _ name: String) {
        guard let q = Zieleditor.shared.quellen(z: z).first(where: { $0.name == name }) else { return }
        _ = modell.lage.setzen(art: .ziel, id: id, daten: Zieleditor.shared.mitQuelle(z: z, quelle: q, trackerId: z.trackerId ?? modell.stand.tracker.keys.first))
    }

    private func binden(_ b: Bindungsziel) {
        guard let neu = Zieleditor.shared.binden(stand: modell.stand, zielId: id, b: b, jetztMs: jetzt) else { return }
        _ = modell.lage.setzen(art: .ziel, id: id, daten: neu)
    }

    private static let unterwegsArten: [(art: BindungsArt, titel: String, symbol: String)] = [
        (.fuss, "Zu Fuß", "figure.walk"), (.fahrzeug, "Fahrzeug", "car.fill"), (.oepnv, "ÖPNV", "tram.fill"), (.objekt, "Gebäude", "building.2.fill"),
    ]

    /// Unterwegs wie bisher: vier Symbole. Zu Fuß setzt sofort, Fahrzeug und Gebäude fragen wohin, ÖPNV öffnet die ÖPNV-Karte.
    @ViewBuilder private func unterwegs(_ z: Ziel) -> some View {
        if z.art == .person {
            let aktuell = z.bindung?.art ?? .fuss
            Section {
                Picker("Unterwegs", selection: Binding(get: { aktuell }, set: { art in
                    switch art {
                    case .fuss:
                        if let b = Zieleditor.shared.bindungsziele(stand: modell.stand, zielId: id).first(where: { $0.art == .fuss }) { binden(b) }
                    case .oepnv: oepnvEinsteigen?()
                    default: einsteigen = art
                    }
                })) {
                    ForEach(Self.unterwegsArten, id: \.titel) { u in
                        Image(systemName: u.symbol).accessibilityLabel(u.titel).tag(u.art)
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.large)
                .padding(.vertical, 4)
            } header: {
                Text("Unterwegs")
            } footer: {
                if let h = Zieleditor.shared.unterwegsHinweis(stand: modell.stand, z: z) { Text(h) }
            }
        }
    }

    /// Auswahl, in welches Zielfahrzeug bzw. Gebäude die Person geht.
    private func einsteigenListe(_ art: BindungsArt) -> some View {
        let kandidaten = Zieleditor.shared.bindungsziele(stand: modell.stand, zielId: id).filter { $0.art == art }
        return NavigationStack {
            List {
                if kandidaten.isEmpty {
                    Text(art == .objekt ? "Kein Zielobjekt in der Lage." : "Kein Zielfahrzeug in der Lage.").foregroundStyle(.secondary)
                }
                ForEach(kandidaten, id: \.schluessel) { b in
                    Button(b.titel) { binden(b); einsteigen = nil }
                }
            }
            .navigationTitle(art == .objekt ? "Gebäude wählen" : "Fahrzeug wählen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { einsteigen = nil } } }
        }
    }

    /// Beim Zielfahrzeug bzw. Zielobjekt: wer darin ist (wie bisher, mit Aussteigen).
    @ViewBuilder private func insassen(_ z: Ziel) -> some View {
        let drin = modell.stand.mitfahrer(id: id)
        if z.art != .person, !drin.isEmpty {
            Section(z.art == .objekt ? "Im Gebäude" : "Insassen") {
                ForEach(drin, id: \.id) { p in
                    HStack {
                        Label(p.data.anzeigename, systemImage: "figure.walk")
                        Spacer()
                        Button("Aussteigen", systemImage: "figure.walk.departure") {
                            if let b = Zieleditor.shared.bindungsziele(stand: modell.stand, zielId: p.id).first(where: { $0.art == .fuss }),
                               let neu = Zieleditor.shared.binden(stand: modell.stand, zielId: p.id, b: b, jetztMs: jetzt) {
                                _ = modell.lage.setzen(art: .ziel, id: p.id, daten: neu)
                            }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.circle)
                        .tint(.red)
                        .accessibilityLabel(z.art == .objekt ? "\(p.data.anzeigename) verlässt das Gebäude" : "\(p.data.anzeigename) aussteigen lassen")
                    }
                }
            }
        }
    }

    /// Bild (120 pt), Name, Art und Kurzangaben wie die Karte der bisherigen App.
    private func karte(_ z: Ziel) -> some View {
        let symbol = z.art == .person ? "person.fill" : (z.art == .fahrzeug ? "car.fill" : "house.fill")
        let zeilen = Zieleditor.shared.kurzangaben(z: z, jahr: Int32(heute.year ?? 2026), monat: Int32(heute.month ?? 1), tag: Int32(heute.day ?? 1))
            .filter { $0 != z.anschrift && $0 != z.kennzeichen }
        return Section {
            HStack(alignment: .top, spacing: 16) {
                Group {
                    if let foto = Anhaenge.shared.titelfoto(z: z) {
                        ServerBild(blobId: foto)
                    } else {
                        Image(systemName: symbol)
                            .font(.largeTitle)
                            .foregroundStyle(Color.ziele)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.ziele.opacity(0.2))
                    }
                }
                .frame(width: 120, height: 120)
                .clipShape(.rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 6) {
                    Text(z.anzeigename).font(.title3.weight(.bold))
                    if z.art == .fahrzeug, let zweite = z.zweiteZeile { Text(zweite).font(.subheadline) }
                    Text(Zieleditor.shared.artTitel(art: z.art)).font(.caption.weight(.semibold)).foregroundStyle(Color.ziele)
                    ForEach(zeilen.indices, id: \.self) { i in
                        Text(zeilen[i]).font(.subheadline).foregroundStyle(i == 0 ? .primary : .secondary)
                    }
                }
            }
            .listRowBackground(Color.clear)
        }
    }

    /// Anschrift (beim Zielobjekt mit Straßenbild), frühere Anschrift, Kennzeichen und Notizen wie bisher.
    @ViewBuilder private func angaben(_ z: Ziel) -> some View {
        let o = modell.stand.ziele[id].flatMap { modell.stand.ortung(ziel: $0, jetztMs: jetzt, tiefe: 0) }
        if z.art == .objekt {
            Section("Anschrift") {
                if !z.anschrift.isEmpty { Text(z.anschrift).textSelection(.enabled) }
                if let p = o?.punkt { StrassenbildVorschau(ort: p) }
            }
        } else if !z.anschrift.isEmpty {
            Section("Frühere Angabe") {
                LabeledContent("Anschrift", value: z.anschrift).textSelection(.enabled)
            }
        }
        if !z.kennzeichen.isEmpty {
            Section {
                LabeledContent(z.art == .person ? "Früher: genutztes Fahrzeug" : "Kennzeichen") {
                    Text(z.kennzeichen).font(.body.monospaced().weight(.semibold))
                }
            }
        }
        if !z.freitext.isEmpty {
            Section("Notizen") { Text(z.freitext).textSelection(.enabled) }
        }
    }

    @ViewBuilder private func beziehungen() -> some View {
        let verbunden = modell.stand.verbundeneZiele(zielId: id)
        if !verbunden.isEmpty {
            Section("Beziehungen") {
                ForEach(verbunden, id: \.beziehung.id) { b in
                    if kurz {
                        LabeledContent(b.anderes.data.anzeigename, value: b.beziehung.data.bezeichnung)
                    } else {
                        NavigationLink(value: b.anderes.id) {
                            LabeledContent(b.anderes.data.anzeigename, value: b.beziehung.data.bezeichnung)
                        }
                    }
                }
            }
        }
    }
}

/// Ziel bearbeiten (aus „Bearbeiten“ der Zielansicht): alle Angaben, Standortquelle, Gruppe, Beziehungen.
/// Felder und Regeln kommen aus dem Kern (gleich wie auf Android). Änderungen gelten erst mit „Sichern“; Unterwegs,
/// Sichtbarkeit und Beziehungen wirken sofort.
private struct ZielEditor: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let id: String
    let aufKarte: () -> Void
    var standortSetzen: (() -> Void)?

    @State private var z: Ziel?
    @State private var loeschen = false
    @State private var beziehungNeu = false
    @State private var standortWahl = false
    @State private var sucheAnschrift = false
    @State private var ortFehler: String?

    var body: some View {
        let stand = modell.stand
        if let v = stand.ziele[id] {
            let aktuell = z ?? v.data
            let fehlt = Zieleditor.shared.fehlt(z: aktuell)
            let jetzt = Int64(Date.now.timeIntervalSince1970 * 1000)
            // Aufbau wie in der bisherigen App: Angaben nach Art, frühere Angaben, Gruppe, Beziehungen, Fotos, Notizen,
            // Standort. „Unterwegs“ steht in der Zielansicht, der Kartenschalter in der Liste.
            Form {
                if let fehlt { Section { Text(fehlt).foregroundStyle(.red) } }

                let felder = Zieleditor.shared.felder(art: aktuell.art)
                let frueher = aktuell.art == .person && !aktuell.anschrift.isEmpty
                Section(Zieleditor.shared.artTitel(art: aktuell.art).replacingOccurrences(of: "Ziel", with: "").capitalized) {
                    ForEach(felder.filter { f in
                        if f.schluessel == "hinweise" { return false }
                        // Person wie bisher: Anschrift unter „Frühere Angaben“; Bezeichnung nur, wenn kein Name bekannt ist.
                        if aktuell.art == .person && f.schluessel == "anschrift" { return false }
                        if aktuell.art == .person && f.schluessel == "bezeichnung" && aktuell.bezeichnung.isEmpty && !(aktuell.vorname.isEmpty && aktuell.nachname.isEmpty) { return false }
                        return true
                    }, id: \.schluessel) { f in
                        feld(f, v: v, aktuell: aktuell)
                    }
                }

                if frueher {
                    Section {
                        LabeledContent("Anschrift", value: aktuell.anschrift)
                        Button("Frühere Angaben entfernen", systemImage: "eraser", role: .destructive) {
                            z = Zieleditor.shared.setzen(z: aktuell, schluessel: "anschrift", wert: "")
                        }
                    } header: {
                        Text("Frühere Angaben")
                    } footer: {
                        Text("Bitte als eigenes Ziel anlegen und unter „Beziehungen“ verbinden, danach hier entfernen.")
                    }
                }

                if !stand.zielgruppen.isEmpty {
                    Section {
                        Picker("Gruppe", selection: Binding(get: { aktuell.gruppeId ?? "" }, set: { g in
                            z = Zieleditor.shared.mitGruppe(z: aktuell, gruppeId: g.isEmpty ? nil : g)
                        })) {
                            Text("Keine").tag("")
                            ForEach(stand.zielgruppenSortiert, id: \.id) { g in Text(g.data.name).tag(g.id) }
                        }
                    }
                }

                Section {
                    let verbunden = stand.verbundeneZiele(zielId: id)
                    if verbunden.isEmpty { Text("Nicht zugeordnet").foregroundStyle(.secondary) }
                    ForEach(verbunden, id: \.beziehung.id) { b in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(b.anderes.data.anzeigename)
                                Text([b.beziehung.data.bezeichnung, Beziehungen.shared.statusTitel(s: b.beziehung.data.status)].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Lösen") { _ = modell.lage.loeschen(art: .beziehung, id: b.beziehung.id) }
                                .buttonStyle(.borderless)
                        }
                    }
                    if !Beziehungen.shared.kandidaten(stand: stand, zielId: id).isEmpty {
                        Button("Beziehung hinzufügen", systemImage: "link.badge.plus") { beziehungNeu = true }
                    }
                } header: {
                    Text("Beziehungen")
                } footer: {
                    Text("Personen, Fahrzeuge und Objekte werden als eigene Ziele angelegt und hier verbunden.")
                }

                Section("Fotos und Dateien") {
                    AnhaengeAbschnitt(ziel: aktuell) { aenderung in
                        if let jetzt = modell.stand.ziele[id]?.data { _ = modell.lage.setzen(art: .ziel, id: id, daten: aenderung(jetzt)) }
                        if let z0 = z { z = aenderung(z0) }
                    }
                }

                if let notiz = felder.first(where: { $0.schluessel == "hinweise" }) {
                    Section("Notizen") {
                        TextField(notizHinweis(aktuell.art), text: Binding(
                            get: { Zieleditor.shared.wert(z: z ?? v.data, schluessel: notiz.schluessel) },
                            set: { z = Zieleditor.shared.setzen(z: z ?? v.data, schluessel: notiz.schluessel, wert: $0) }
                        ), axis: .vertical)
                        .lineLimit(4...20)
                    }
                }

                standortAbschnitt(stand: stand, v: v, aktuell: aktuell, jetzt: jetzt)

                if aktuell.art != .person {
                    Section(aktuell.art == .fahrzeug ? "Insassen" : "Im Gebäude") {
                        let insassen = Zielverzeichnis.shared.insassen(stand: stand, zielId: id)
                        if insassen.isEmpty { Text("Niemand bekannt.").foregroundStyle(.secondary) }
                        ForEach(insassen, id: \.id) { p in
                            NavigationLink(value: p.id) { Text(p.data.anzeigename) }
                        }
                    }
                }

                Section {
                    Toggle(isOn: Binding(get: { v.data.aufzeichnung }, set: { an in
                        _ = modell.lage.setzen(art: .ziel, id: id, daten: Zieleditor.shared.mitAufzeichnung(z: v.data, an: an))
                        if let z0 = z { z = Zieleditor.shared.mitAufzeichnung(z: z0, an: an) }
                    })) {
                        Text("Standort aufzeichnen")
                        Text("Für den Verlauf")
                    }
                }

                Section {
                    Button("Ziel löschen", systemImage: "trash", role: .destructive) { loeschen = true }
                }
            }
            .navigationTitle("\(Zieleditor.shared.artTitel(art: v.data.art)) bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        if let z { _ = modell.lage.setzen(art: .ziel, id: id, daten: Zieleditor.shared.fertig(z: z)) }
                        schliessen()
                    }
                    .disabled(fehlt != nil)
                    .accessibilityIdentifier("Sichern")
                }
            }
            .confirmationDialog("Ziel löschen?", isPresented: $loeschen, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    _ = modell.lage.loeschen(art: .ziel, id: id)
                    schliessen()
                }
            } message: {
                Text("„\(v.data.anzeigename)“ wird für alle entfernt.")
            }
            .sheet(isPresented: $standortWahl) {
                Standortwahl(titel: "Standort wählen", anfang: aktuell.standort.map { GeoPunkt(lat: $0.lat, lon: $0.lon) }, zielId: id) { p in
                    z = Zieleditor.shared.standortSetzen(z: z ?? v.data, p: p, jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000))
                }
            }
            .sheet(isPresented: $beziehungNeu) {
                BeziehungAnlegen(id: id)
            }
        } else {
            ContentUnavailableView("Ziel nicht mehr vorhanden", systemImage: "questionmark.circle")
        }
    }

    private func notizHinweis(_ art: Zielart) -> String {
        switch art {
        case .person: "Merkmale, Kleidung, Sachverhalt, Hinweise, Eigensicherung, Maßnahmen …"
        case .fahrzeug: "Besonderheiten, Sachverhalt, Hinweise, Maßnahmen …"
        default: "Zugänge, Etage, Klingelschild, Sachverhalt, Hinweise, Maßnahmen …"
        }
    }

    /// Eingabefeld einer Angabe; beim Geburtsdatum steht das Alter rechts daneben (wie bisher).
    @ViewBuilder private func feld(_ f: Zielfeld, v: Versioniert<Ziel>, aktuell: Ziel) -> some View {
        let bindung = Binding(
            get: { Zieleditor.shared.wert(z: z ?? v.data, schluessel: f.schluessel) },
            set: { z = Zieleditor.shared.setzen(z: z ?? v.data, schluessel: f.schluessel, wert: $0) }
        )
        if Zieleditor.shared.mitVorschlaegen(schluessel: f.schluessel) {
            AnschriftFeld(titel: f.titel, text: bindung) { t in
                z = Zieleditor.shared.anschriftUebernehmen(z: z ?? v.data, t: t, jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000))
            }
        } else if f.schluessel == "geburtsdatum" {
            HStack {
                TextField(f.titel, text: bindung, prompt: Text("\(f.titel) (\(f.hinweis))")).keyboardType(.numbersAndPunctuation)
                let k = Calendar.current.dateComponents([.year, .month, .day], from: .now)
                if let a = Zieleditor.shared.alter(geburtsdatum: aktuell.geburtsdatum, jahr: Int32(k.year!), monat: Int32(k.month!), tag: Int32(k.day!)) {
                    Text("\(a.intValue) Jahre").foregroundStyle(.secondary)
                }
            }
        } else {
            TextField(f.titel, text: bindung, prompt: Text(f.hinweis.isEmpty ? f.titel : "\(f.titel), \(f.hinweis)"))
                .textInputAutocapitalization(f.grossbuchstaben ? .characters : .sentences)
        }
    }

    /// Standort wie bisher: was gilt (Tracker, von Hand gesetzt) mit kleiner Karte, darunter „Standort ändern“ mit
    /// Karte/Adresse, Anschrift, eigenem Standort, GPS-Tracker und Entfernen.
    @ViewBuilder private func standortAbschnitt(stand: LageStand, v: Versioniert<Ziel>, aktuell: Ziel, jetzt: Int64) -> some View {
        Section {
            let tracker = aktuell.trackerId.flatMap { stand.tracker[$0]?.data }
            if let tracker {
                LabeledContent { Text("live") } label: { Label("Tracker \(Trackeranzeige.shared.titel(t: tracker))", systemImage: "antenna.radiowaves.left.and.right") }
            }
            if let s = aktuell.standort {
                LabeledContent { Text(Format.shared.vor(ms: s.ts, jetztMs: jetzt)) } label: { Label("Von Hand gesetzt", systemImage: "mappin") }
                let c = CLLocationCoordinate2D(latitude: s.lat, longitude: s.lon)
                Map(initialPosition: .camera(MapCamera(centerCoordinate: c, distance: 700)), interactionModes: []) {
                    Marker("", systemImage: aktuell.art == .person ? "person.fill" : (aktuell.art == .fahrzeug ? "car.fill" : "house.fill"), coordinate: c)
                        .tint(Color(hex: Farben.shared.ZIELE))
                }
                .id("\(s.lat),\(s.lon)")
                .frame(height: 130)
                .clipShape(.rect(cornerRadius: 12))
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                .onTapGesture(perform: aufKarte)
            }
            if tracker == nil, aktuell.standort == nil {
                Label("Kein Standort, das Ziel erscheint noch nicht auf der Karte.", systemImage: "mappin.slash").foregroundStyle(.secondary)
            }
            if let ortFehler {
                Label(ortFehler, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
            Menu {
                Button("Auf der Karte oder per Adresse wählen …", systemImage: "map") { standortWahl = true }
                if !aktuell.anschrift.trimmingCharacters(in: .whitespaces).isEmpty {
                    Button("Anschrift als Standort", systemImage: "house") { Task { await anschriftAlsStandort(aktuell, jetzt: jetzt) } }
                }
                if let mein = modell.standort.aktuell {
                    Button("Mein Standort", systemImage: "location.fill") {
                        z = Zieleditor.shared.standortSetzen(z: aktuell, p: GeoPunkt(lat: mein.coordinate.latitude, lon: mein.coordinate.longitude), jetztMs: jetzt)
                    }
                }
                if Zieleditor.shared.quellen(z: aktuell).count > 1 {
                    Picker(selection: Binding(get: { aktuell.trackerId }, set: { t in z = Zieleditor.shared.mitTracker(z: aktuell, trackerId: t) })) {
                        Text("Kein Tracker").tag(String?.none)
                        ForEach(stand.tracker.values.sorted { $0.data.name < $1.data.name }, id: \.id) { t in
                            Text(Trackeranzeige.shared.titel(t: t.data)).tag(String?.some(t.id))
                        }
                    } label: { Label("GPS-Tracker", systemImage: "antenna.radiowaves.left.and.right") }
                    .pickerStyle(.menu)
                }
                if aktuell.standort != nil {
                    Divider()
                    Button("Von Hand gesetzten Standort entfernen", systemImage: "trash", role: .destructive) { z = Zieleditor.shared.ohneStandort(z: aktuell) }
                }
            } label: {
                HStack {
                    Label(aktuell.standort == nil && aktuell.trackerId == nil ? "Standort festlegen" : "Standort ändern", systemImage: "mappin.and.ellipse")
                    Spacer()
                    if sucheAnschrift { ProgressView() }
                }
            }
        } header: {
            Text("Standort")
        } footer: {
            Text("Mit Tracker erscheint das Ziel live auf der Karte; der von Hand gesetzte Standort tritt dann zurück. Tracker werden unter Mehr, Tracker verwaltet.")
        }
    }

    /// „Anschrift als Standort“: die Anschrift über die Ortssuche auflösen und den ersten Treffer setzen.
    private func anschriftAlsStandort(_ aktuell: Ziel, jetzt: Int64) async {
        guard let api = modell.api else { return }
        sucheAnschrift = true
        defer { sucheAnschrift = false }
        let nahe = modell.standort.aktuell.map { GeoPunkt(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }
        if let t = (try? await api.suche(text: aktuell.anschrift, nahe: nahe))?.first {
            ortFehler = nil
            z = Zieleditor.shared.standortSetzen(z: z ?? aktuell, p: t.punkt, jetztMs: jetzt)
        } else {
            ortFehler = "Anschrift nicht gefunden."
        }
    }

}

private struct BeziehungAnlegen: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let id: String
    @State private var anderes = ""
    @State private var bezeichnung = ""

    var body: some View {
        let stand = modell.stand
        let kandidaten = Beziehungen.shared.kandidaten(stand: stand, zielId: id)
        NavigationStack {
            Form {
                Picker("Mit", selection: $anderes) {
                    ForEach(kandidaten, id: \.id) { k in Text(k.data.anzeigename).tag(k.id) }
                }
                Section {
                    TextField("Beziehung, z. B. Halter, Fahrer, Bewohner", text: $bezeichnung)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(Beziehungen.shared.vorschlaege, id: \.self) { v in
                                Button(v) { bezeichnung = v }.buttonStyle(.bordered).buttonBorderShape(.capsule)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Verbinden")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Verbinden") {
                        _ = modell.lage.setzen(art: .beziehung, id: Lage.companion.neueId(), daten: Beziehungen.shared.neu(von: id, nach: anderes, bezeichnung: bezeichnung, ich: stand.ichId))
                        schliessen()
                    }
                    .disabled(anderes.isEmpty)
                }
            }
            .onAppear { anderes = kandidaten.first?.id ?? "" }
        }
        .presentationDetents([.medium])
    }
}

/// Anschrift mit Vorschlägen aus der Ortssuche; ein Vorschlag übernimmt die Anschrift und setzt den Standort.
private struct AnschriftFeld: View {
    @Environment(AppModell.self) private var modell
    let titel: String
    @Binding var text: String
    let waehlen: (Suchtreffer) -> Void
    @State private var tippt = false
    @State private var vorschlaege: [Suchtreffer] = []

    var body: some View {
        TextField(titel, text: Binding(get: { text }, set: { tippt = true; text = $0 }))
        ForEach(vorschlaege, id: \.id) { t in
            Button {
                tippt = false
                vorschlaege = []
                waehlen(t)
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.titel).foregroundStyle(Color.primary)
                        if !t.untertitel.isEmpty { Text(t.untertitel).font(.caption).foregroundStyle(.secondary) }
                    }
                } icon: { Image(systemName: "mappin.and.ellipse") }
            }
        }
        .task(id: tippt ? text : "") {
            guard tippt, text.trimmingCharacters(in: .whitespaces).count >= 3, let api = modell.api else { vorschlaege = []; return }
            try? await Task.sleep(for: .milliseconds(300))
            if Task.isCancelled { return }
            vorschlaege = Array(((try? await api.suche(text: text, nahe: nil)) ?? []).prefix(5))
        }
    }
}
