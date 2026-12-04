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

    var body: some View {
        let stand = modell.stand
        let abschnitte = Zielverzeichnis.shared.abschnitte(stand: stand, suche: suche)
        NavigationStack {
            List(selection: bearbeitungsmodus.isEditing ? $auswahl : nil) {
                ForEach(Array(abschnitte.enumerated()), id: \.offset) { _, a in
                    Section {
                        if a.ziele.isEmpty { Text(a.leer).foregroundStyle(.secondary) }
                        ForEach(a.ziele, id: \.id) { z in zeile(z.id) }
                    } header: {
                        HStack {
                            if let art = a.art {
                                Label(a.titel, systemImage: art == .person ? "person.fill" : (art == .fahrzeug ? "car.fill" : "house.fill"))
                                    .font(.title3.weight(.semibold)).foregroundStyle(.secondary).textCase(nil)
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
            .searchable(text: $suche, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name, Kennzeichen, Anschrift")
            .environment(\.editMode, $bearbeitungsmodus)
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
                } else {
                    ToolbarItem(placement: .primaryAction) {
                        Menu("Mehr", systemImage: "ellipsis") {
                            Button("Auswählen", systemImage: "checkmark.circle") { bearbeitungsmodus = .active }
                            Button("Neue Gruppe", systemImage: "folder.badge.plus") { neueGruppe() }
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Menu("Neues Ziel", systemImage: "plus") {
                            ForEach(AnlegbarCompanion.shared.ziele.indices, id: \.self) { i in
                                let z = AnlegbarCompanion.shared.ziele[i]
                                Button(z.titel, systemImage: z.symbol.sf) { anlegen(z) }
                            }
                        }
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
                NavigationLink(value: id) {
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
                    }
                }
                if !bearbeitungsmodus.isEditing {
                    Toggle("Auf der Karte", isOn: Binding(get: { stand.zielEingeblendet(id: id) }, set: { _ = modell.lage.zielEinblenden(zielId: id, sichtbar: $0) }))
                        .labelsHidden()
                }
            }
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

/// Zielansicht wie in der früheren App: „Hinführen“, Standortquelle, Unterwegs, Karte mit den Angaben, Notizen.
/// „Bearbeiten“ öffnet den Editor.
struct Zielansicht: View {
    @Environment(AppModell.self) private var modell
    let id: String
    let aufKarte: () -> Void
    var standortSetzen: (() -> Void)?
    var hinfuehren: (() -> Void)?
    var oepnvEinsteigen: (() -> Void)?
    @State private var bearbeiten = false

    private var jetzt: Int64 { Int64(Date.now.timeIntervalSince1970 * 1000) }
    private var heute: DateComponents { Calendar.current.dateComponents([.year, .month, .day], from: .now) }

    var body: some View {
        if let v = modell.stand.ziele[id] {
            List {
                kopf(v)
                unterwegs(v.data)
                karte(v.data)
                angaben(v.data)
                beziehungen()
                Section {
                    Toggle("Auf der Karte zeigen", isOn: Binding(get: { modell.stand.zielEingeblendet(id: id) }, set: { _ = modell.lage.zielEinblenden(zielId: id, sichtbar: $0) }))
                }
            }
            .navigationTitle(v.data.anzeigename)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .primaryAction) { Button("Bearbeiten") { bearbeiten = true } } }
            .sheet(isPresented: $bearbeiten) {
                NavigationStack { ZielEditor(id: id, aufKarte: aufKarte, standortSetzen: standortSetzen) }
            }
        } else {
            ContentUnavailableView("Ziel nicht mehr vorhanden", systemImage: "questionmark.circle")
        }
    }

    private func quelleTitel(_ q: Standortquelle) -> String {
        q.name == "Hand" ? "Von Hand" : (q.name == "APosition" ? "A-Position" : "Tracker")
    }

    private func quelleSetzen(_ z: Ziel, _ name: String) {
        guard let q = Zieleditor.shared.quellen(z: z).first(where: { $0.name == name }) else { return }
        _ = modell.lage.setzen(art: .ziel, id: id, daten: Zieleditor.shared.mitQuelle(z: z, quelle: q, trackerId: z.trackerId ?? modell.stand.tracker.keys.first))
    }

    /// „Hinführen“ und Standort mit Quelle.
    @ViewBuilder private func kopf(_ v: Versioniert<Ziel>) -> some View {
        let z = v.data
        let o = modell.stand.ortung(ziel: v, jetztMs: jetzt, tiefe: 0)
        if let hinfuehren, o != nil {
            Button(action: hinfuehren) {
                Label("Hinführen", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
            }
            .buttonStyle(.glassProminent)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
        let quellen = Zieleditor.shared.quellen(z: z)
        Section("Standort") {
            if quellen.count > 1 {
                Picker("Standort", selection: Binding(get: { z.gewaehlteQuelle.name }, set: { quelleSetzen(z, $0) })) {
                    ForEach(quellen, id: \.name) { q in Text(quelleTitel(q)).tag(q.name) }
                }
                .pickerStyle(.segmented)
            }
            HStack {
                let text: String = o.map { "\(Zieleditor.shared.quelleTitel(q: z.gewaehlteQuelle)), \(Format.shared.vor(ms: $0.zeitMs, jetztMs: jetzt))" } ?? "Keine Position"
                Text(text).font(.footnote).foregroundStyle(.secondary)
                Spacer()
                if o != nil { Button("Auf der Karte", action: aufKarte).font(.footnote).buttonStyle(.borderless) }
            }
            if let standortSetzen { Button("Standort ändern", systemImage: "mappin.and.ellipse", action: standortSetzen) }
        }
    }

    private func binden(_ schluessel: String) {
        let stand = modell.stand
        guard let b = Zieleditor.shared.bindungsziele(stand: stand, zielId: id).first(where: { $0.schluessel == schluessel }),
              let neu = Zieleditor.shared.binden(stand: stand, zielId: id, b: b, jetztMs: jetzt) else { return }
        _ = modell.lage.setzen(art: .ziel, id: id, daten: neu)
    }

    @ViewBuilder private func unterwegs(_ z: Ziel) -> some View {
        let bindungen = Zieleditor.shared.bindungsziele(stand: modell.stand, zielId: id)
        let oepnv: (() -> Void)? = z.art == .person ? oepnvEinsteigen : nil
        if bindungen.count > 1 || oepnv != nil {
            let auswahl = Binding<String>(get: { Zieleditor.shared.aktuelleBindung(stand: modell.stand, zielId: id)?.schluessel ?? "" }, set: { binden($0) })
            Section("Unterwegs") {
                if bindungen.count > 4 {
                    Picker("Unterwegs", selection: auswahl) {
                        ForEach(bindungen, id: \.schluessel) { b in Text(b.titel).tag(b.schluessel) }
                    }
                } else if bindungen.count > 1 {
                    Picker("Unterwegs", selection: auswahl) {
                        ForEach(bindungen, id: \.schluessel) { b in Text(b.titel).tag(b.schluessel) }
                    }
                    .pickerStyle(.segmented)
                }
                // Wie früher: Fahrt auf der ÖPNV-Karte wählen, das Fahrzeug kommt in die Lage.
                if let oepnv { Button("In Bus oder Bahn einsteigen lassen", systemImage: "tram.fill", action: oepnv) }
            }
        }
    }

    /// Bild, Name, Art und Kurzangaben wie die Karte der früheren App.
    private func karte(_ z: Ziel) -> some View {
        let symbol = z.art == .person ? "person.fill" : (z.art == .fahrzeug ? "car.side.fill" : "house.fill")
        let kurz = Zieleditor.shared.kurzangaben(z: z, jahr: Int32(heute.year ?? 2026), monat: Int32(heute.month ?? 1), tag: Int32(heute.day ?? 1))
        return Section {
            HStack(alignment: .top, spacing: 14) {
                Group {
                    if let foto = Anhaenge.shared.titelfoto(z: z) {
                        ServerBild(blobId: foto)
                    } else {
                        Image(systemName: symbol)
                            .font(.title)
                            .foregroundStyle(Color.ziele)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.ziele.opacity(0.18))
                    }
                }
                .frame(width: 96, height: 96)
                .clipShape(.rect(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 3) {
                    Text(z.anzeigename).font(.title3.weight(.semibold))
                    Text(Zieleditor.shared.artTitel(art: z.art)).font(.caption.weight(.semibold)).foregroundStyle(Color.ziele)
                    ForEach(kurz, id: \.self) { t in Text(t).font(.subheadline).foregroundStyle(.secondary) }
                }
            }
        }
    }

    @ViewBuilder private func angaben(_ z: Ziel) -> some View {
        let felder = Zieleditor.shared.felder(art: z.art)
        let einzeilig: [(String, String)] = felder
            .filter { !$0.mehrzeilig && !Zieleditor.shared.inKurzangaben(schluessel: $0.schluessel) }
            .map { ($0.titel, Zieleditor.shared.wert(z: z, schluessel: $0.schluessel)) }
            .filter { !$0.1.isEmpty }
        if !einzeilig.isEmpty {
            Section("Angaben") {
                ForEach(einzeilig, id: \.0) { a in LabeledContent(a.0, value: a.1) }
            }
        }
        ForEach(felder.filter { $0.mehrzeilig }, id: \.schluessel) { f in
            let t = Zieleditor.shared.wert(z: z, schluessel: f.schluessel)
            if !t.isEmpty { Section(f.titel) { Text(t) } }
        }
    }

    @ViewBuilder private func beziehungen() -> some View {
        let verbunden = modell.stand.verbundeneZiele(zielId: id)
        if !verbunden.isEmpty {
            Section("Beziehungen") {
                ForEach(verbunden, id: \.beziehung.id) { b in
                    NavigationLink(value: b.anderes.id) {
                        LabeledContent(b.anderes.data.anzeigename, value: b.beziehung.data.bezeichnung)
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

    var body: some View {
        let stand = modell.stand
        if let v = stand.ziele[id] {
            let aktuell = z ?? v.data
            let geaendert = z.map { !$0.isEqual(v.data) } ?? false
            let fehlt = Zieleditor.shared.fehlt(z: aktuell)
            let jetzt = Int64(Date.now.timeIntervalSince1970 * 1000)
            Form {
                if let foto = Anhaenge.shared.titelfoto(z: aktuell) {
                    Section { ServerBild(blobId: foto).frame(height: 220).listRowInsets(EdgeInsets()) }
                }
                if let fehlt { Section { Text(fehlt).foregroundStyle(.red) } }

                Section("Standort") {
                    let o = stand.ortung(ziel: v, jetztMs: jetzt, tiefe: 0)
                    Text(o.map { "Stand \(Format.shared.vor(ms: $0.zeitMs, jetztMs: jetzt))" } ?? "Keine Position").foregroundStyle(.secondary)
                    if o != nil { Button("Auf der Karte", systemImage: "map", action: aufKarte) }
                    if let standortSetzen { Button("Standort setzen", systemImage: "mappin.and.ellipse", action: standortSetzen) }
                    let quellen = Zieleditor.shared.quellen(z: aktuell)
                    if quellen.count > 1 {
                        Picker("Standortquelle", selection: Binding(get: { aktuell.gewaehlteQuelle.name }, set: { name in
                            guard let q = quellen.first(where: { $0.name == name }) else { return }
                            z = Zieleditor.shared.mitQuelle(z: aktuell, quelle: q, trackerId: aktuell.trackerId ?? stand.tracker.keys.first)
                        })) {
                            ForEach(quellen, id: \.name) { q in Text(Zieleditor.shared.quelleTitel(q: q)).tag(q.name) }
                        }
                        if aktuell.gewaehlteQuelle == .tracker {
                            let tracker = stand.tracker.values.sorted { $0.data.name < $1.data.name }
                            if tracker.isEmpty {
                                Text("Kein Tracker angelegt.").foregroundStyle(.secondary)
                            } else {
                                Picker("Tracker", selection: Binding(get: { aktuell.trackerId ?? "" }, set: { t in
                                    z = Zieleditor.shared.mitQuelle(z: aktuell, quelle: .tracker, trackerId: t)
                                })) {
                                    ForEach(tracker, id: \.id) { t in Text(t.data.name).tag(t.id) }
                                }
                            }
                        }
                    }
                }

                let bindungen = Zieleditor.shared.bindungsziele(stand: stand, zielId: id)
                if bindungen.count > 1 {
                    Section("Unterwegs") {
                        Picker("Wo ist die Person?", selection: Binding(
                            get: { Zieleditor.shared.aktuelleBindung(stand: stand, zielId: id)?.schluessel ?? "" },
                            set: { s in
                                guard let b = bindungen.first(where: { $0.schluessel == s }),
                                      let neu = Zieleditor.shared.binden(stand: stand, zielId: id, b: b, jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000)) else { return }
                                _ = modell.lage.setzen(art: .ziel, id: id, daten: neu)
                                if let z0 = z { z = Zieleditor.shared.ortUebernehmen(z: z0, von: neu) }
                            }
                        )) {
                            ForEach(bindungen, id: \.schluessel) { b in Text(b.titel).tag(b.schluessel) }
                        }
                    }
                }

                Section("Angaben") {
                    ForEach(Zieleditor.shared.felder(art: aktuell.art), id: \.schluessel) { f in
                        let bindung = Binding(
                            get: { Zieleditor.shared.wert(z: z ?? v.data, schluessel: f.schluessel) },
                            set: { z = Zieleditor.shared.setzen(z: z ?? v.data, schluessel: f.schluessel, wert: $0) }
                        )
                        if Zieleditor.shared.mitVorschlaegen(schluessel: f.schluessel) {
                            AnschriftFeld(titel: f.titel, text: bindung) { t in
                                z = Zieleditor.shared.anschriftUebernehmen(z: z ?? v.data, t: t, jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000))
                            }
                        } else if f.mehrzeilig {
                            TextField(f.titel, text: bindung, axis: .vertical).lineLimit(4...20)
                        } else {
                            TextField(f.titel, text: bindung, prompt: Text(f.hinweis.isEmpty ? f.titel : "\(f.titel) (\(f.hinweis))"))
                                .textInputAutocapitalization(f.grossbuchstaben ? .characters : .sentences)
                        }
                    }
                    if aktuell.art == .person {
                        let k = Calendar.current.dateComponents([.year, .month, .day], from: .now)
                        if let a = Zieleditor.shared.alter(geburtsdatum: aktuell.geburtsdatum, jahr: Int32(k.year!), monat: Int32(k.month!), tag: Int32(k.day!)) {
                            Text("\(a.intValue) Jahre").foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Fotos und Dateien") {
                    AnhaengeAbschnitt(ziel: aktuell) { aenderung in
                        if let jetzt = modell.stand.ziele[id]?.data { _ = modell.lage.setzen(art: .ziel, id: id, daten: aenderung(jetzt)) }
                        if let z0 = z { z = aenderung(z0) }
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
                    Toggle("Auf der Karte zeigen", isOn: Binding(get: { stand.zielEingeblendet(id: id) }, set: { _ = modell.lage.zielEinblenden(zielId: id, sichtbar: $0) }))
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

                if aktuell.art != .person {
                    Section(aktuell.art == .fahrzeug ? "Insassen" : "Im Gebäude") {
                        let insassen = Zielverzeichnis.shared.insassen(stand: stand, zielId: id)
                        if insassen.isEmpty { Text("Niemand bekannt.").foregroundStyle(.secondary) }
                        ForEach(insassen, id: \.id) { p in
                            NavigationLink(value: p.id) { Text(p.data.anzeigename) }
                        }
                    }
                }

                Section("Beziehungen") {
                    let verbunden = stand.verbundeneZiele(zielId: id)
                    if verbunden.isEmpty {
                        Text("Keine. Halter, Fahrer, Bewohner usw. als eigene Ziele anlegen und hier verbinden.").foregroundStyle(.secondary)
                    }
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
                        Button("Verbinden", systemImage: "link") { beziehungNeu = true }
                    }
                }

                Section {
                    Button("Ziel löschen", systemImage: "trash", role: .destructive) { loeschen = true }
                } footer: {
                    Text("Zuletzt geändert von \(stand.name(akteurId: v.updatedBy)), \(Format.shared.vor(ms: v.updatedAt, jetztMs: jetzt))")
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
                    .disabled(!geaendert || fehlt != nil)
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
            .sheet(isPresented: $beziehungNeu) {
                BeziehungAnlegen(id: id)
            }
        } else {
            ContentUnavailableView("Ziel nicht mehr vorhanden", systemImage: "questionmark.circle")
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
                        Text(t.titel).foregroundStyle(.primary)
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
