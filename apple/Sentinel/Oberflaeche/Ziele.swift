import MapKit
import SentinelKern
import SwiftUI

/// Ziele-Tab wie bisher: Gruppen als je eine Zeile oben (öffnen eine eigene Seite), darunter Zielfahrzeuge,
/// Zielpersonen und Zielobjekte ohne Gruppe. Gedrückt halten startet die Auswahl (Optionen: alle auswählen, zur Gruppe
/// hinzufügen, aus der Gruppe entfernen), Wischen löscht ein Ziel.
struct Zielliste: View {
    @Environment(AppModell.self) private var modell
    let aufKarte: (KartenObjekt) -> Void
    /// Neues Ziel: weiter auf der Karte (Ort antippen).
    var anlegen: (Anlegbar) -> Void = { _ in }
    var hinfuehren: (String) -> Void = { _ in }
    /// Zielperson auf der ÖPNV-Karte in ein Fahrzeug einsteigen lassen.
    var oepnvEinsteigen: (String) -> Void = { _ in }
    @State private var suche = ""
    @State private var auswahl = Zielauswahl()
    @State private var gruppe: GruppenBearbeitung?
    @State private var neuesZiel: NeuesZielAuswahl?
    @State private var pfad = NavigationPath()

    var body: some View {
        let stand = modell.stand
        NavigationStack(path: $pfad) {
            List {
                if auswahl.aktiv {
                    AuswahlZeile(auswahl: auswahl, sichtbar: Zielverzeichnis.shared.sichtbare(stand: stand, gruppeId: nil), gruppe: $gruppe)
                }
                let gruppen = Zielverzeichnis.shared.gruppen(stand: stand, suche: suche)
                if !gruppen.isEmpty, !auswahl.aktiv {
                    Section {
                        ForEach(gruppen, id: \.id) { g in GruppenZeile(id: g.id) }
                    } header: {
                        Label("Gruppen", systemImage: "folder")
                    }
                }
                ZielAbschnitte(gruppeId: nil, suche: suche, auswahl: auswahl) { pfad.append($0) }
            }
            .navigationTitle("Ziele")
            // Erster Eintrag unterhalb des Verlaufs der Kopfzeile.
            .contentMargins(.top, 20, for: .scrollContent)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                Tabkopf(titel: "Ziele", suche: $suche, hinweis: "Name, Kennzeichen, Anschrift") {
                    Menu {
                        ForEach(Zielverzeichnis.shared.anlegenArten, id: \.self) { art in
                            Button(Zieleditor.shared.artTitel(art: art), systemImage: ZielAbschnitte.symbol(art)) {
                                neuesZiel = NeuesZielAuswahl(ziel: Zieleditor.shared.neu(art: art, gruppeId: nil))
                            }
                        }
                        Divider()
                        Button("Gruppe", systemImage: "folder.badge.plus") { gruppe = GruppenBearbeitung(id: nil, gruppe: Zielgruppe(name: "", symbol: "folder.fill", farbe: "#0A84FF")) }
                    } label: {
                        Label("Ziel anlegen", systemImage: "plus")
                    }
                }
            }
            .navigationDestination(for: String.self) { id in
                Zielansicht(id: id, aufKarte: { aufKarte(KartenObjekt(art: .ziel, id: id)) }, hinfuehren: { hinfuehren(id) }, oepnvEinsteigen: { oepnvEinsteigen(id) })
            }
            .navigationDestination(for: GruppenWeg.self) { w in
                GruppenSeite(gruppeId: w.id, auswahl: auswahl) { pfad.append($0) }
            }
            .sheet(item: $gruppe) { b in GruppeBearbeiten(bearbeitung: b) { auswahl.ende() } }
            .sheet(item: $neuesZiel) { n in
                NavigationStack { ZielEditor(id: n.zielId, neu: n.ziel) }
            }
        }
    }
}

struct GruppenWeg: Hashable { let id: String }

/// Auswahlmodus im Ziele-Tab.
@MainActor
@Observable
final class Zielauswahl {
    private(set) var aktiv = false
    private(set) var ids: Set<String> = []

    func beginnen(_ id: String) { aktiv = true; ids = [id] }
    func umschalten(_ id: String) { if ids.contains(id) { ids.remove(id) } else { ids.insert(id) } }
    func alle(_ liste: [String]) { ids = Set(liste) }
    func ende() { aktiv = false; ids = [] }
}

/// Abschnitte nach Art: ungruppierte Ziele (`gruppeId == nil`) oder die einer Gruppe.
private struct ZielAbschnitte: View {
    @Environment(AppModell.self) private var modell
    let gruppeId: String?
    let suche: String
    let auswahl: Zielauswahl
    let oeffnen: (String) -> Void

    var body: some View {
        let abschnitte = Zielverzeichnis.shared.artAbschnitte(stand: modell.stand, gruppeId: gruppeId, suche: suche)
        ForEach(abschnitte.indices, id: \.self) { i in
            let a = abschnitte[i]
            Section {
                if a.ziele.isEmpty { Text(a.leer).foregroundStyle(.secondary) }
                ForEach(a.ziele, id: \.id) { z in ZielAuswahlZeile(id: z.id, auswahl: auswahl, oeffnen: oeffnen) }
            } header: {
                Label(a.titel, systemImage: Self.symbol(a.art))
            }
        }
        if gruppeId != nil, abschnitte.isEmpty {
            Section { Text(Zielverzeichnis.shared.GRUPPE_LEER).foregroundStyle(.secondary) }
        }
    }

    static func symbol(_ art: Zielart?) -> String {
        switch art {
        case .person: "person.fill"
        case .fahrzeug: "car.fill"
        default: "house.fill"
        }
    }
}

/// Zeile eines Ziels: Tippen öffnet die Ansicht, gedrückt halten startet die Auswahl; im Auswahlmodus schaltet Tippen
/// das Häkchen. Kartenschalter und Pfeil rechts, Wischen löscht.
private struct ZielAuswahlZeile: View {
    @Environment(AppModell.self) private var modell
    let id: String
    let auswahl: Zielauswahl
    let oeffnen: (String) -> Void

    var body: some View {
        let stand = modell.stand
        let gewaehlt = auswahl.ids.contains(id)
        if let z = stand.ziele[id] {
            HStack(spacing: 12) {
                if auswahl.aktiv {
                    Image(systemName: gewaehlt ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(gewaehlt ? Color.accentColor : Color.secondary)
                }
                ZielZeile(ziel: z.data)
                Spacer(minLength: 0)
                if !auswahl.aktiv {
                    Toggle("Auf der Karte", isOn: Binding(get: { stand.zielEingeblendet(id: id) }, set: { _ = modell.lage.zielEinblenden(zielId: id, sichtbar: $0) }))
                        .labelsHidden()
                        .accessibilityLabel("\(z.data.anzeigename) auf der Karte")
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .contentShape(.rect)
            .onTapGesture { if auswahl.aktiv { auswahl.umschalten(id) } else { oeffnen(id) } }
            .onLongPressGesture(minimumDuration: 0.3) { if auswahl.aktiv { auswahl.umschalten(id) } else { auswahl.beginnen(id) } }
            .sensoryFeedback(.impact(weight: .medium), trigger: auswahl.aktiv) { _, an in an }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                if !auswahl.aktiv {
                    Button("Löschen", systemImage: "trash", role: .destructive) { _ = modell.lage.loeschen(art: .ziel, id: id) }
                }
            }
            .accessibilityAddTraits(auswahl.aktiv ? (gewaehlt ? [.isButton, .isSelected] : .isButton) : .isButton)
            .accessibilityAction(named: "Auswählen") { auswahl.beginnen(id) }
            .accessibilityIdentifier("Ziel \(z.data.anzeigename)")
        }
    }
}

/// Ziel in Listen wie bisher: Bild (oder Symbol auf Zielfarbe) 44, Name, Alter, zweite Zeile (Kennzeichen bzw. Fahrzeug).
struct ZielZeile: View {
    let ziel: Ziel

    var body: some View {
        let heute = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        let alter = Zieleditor.shared.alter(geburtsdatum: ziel.geburtsdatum, jahr: Int32(heute.year ?? 2026), monat: Int32(heute.month ?? 1), tag: Int32(heute.day ?? 1))
        let ziele = Color(hex: Farben.shared.ZIELE)
        HStack(spacing: 12) {
            Group {
                if let foto = Anhaenge.shared.titelfoto(z: ziel) {
                    ServerBild(blobId: foto)
                } else {
                    ZStack {
                        ziele.opacity(0.2)
                        Image(systemName: ZielAbschnitte.symbol(ziel.art)).foregroundStyle(ziele)
                    }
                }
            }
            .frame(width: 44, height: 44)
            .clipShape(.rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 3) {
                Text(ziel.anzeigename).font(.headline)
                if let alter, ziel.art == .person { Text("\(alter.intValue) Jahre").font(.subheadline).foregroundStyle(.secondary) }
                if let zweite = ziel.zweiteZeile {
                    Text(zweite)
                        .font(ziel.art == .fahrzeug ? .subheadline : .caption.monospaced().weight(.semibold))
                        .foregroundStyle(ziel.art == .fahrzeug ? Color.secondary : Color.primary)
                        .lineLimit(1)
                }
            }
        }
    }
}

/// Zeile einer Gruppe: Symbol in ihrer Farbe, Name, Anzahl, Kartenschalter; Antippen öffnet die Gruppe.
private struct GruppenZeile: View {
    @Environment(AppModell.self) private var modell
    let id: String

    var body: some View {
        let stand = modell.stand
        if let g = stand.zielgruppen[id] {
            let an = stand.gruppeEingeblendet(id: id)
            HStack(spacing: 12) {
                NavigationLink(value: GruppenWeg(id: id)) {
                    HStack(spacing: 12) {
                        Image(systemName: g.data.symbol)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Color(hex: g.data.farbe), in: .rect(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(g.data.name).font(.headline)
                            Text(Zielverzeichnis.shared.anzahlText(stand: stand, gruppeId: id)).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                Toggle("Gruppe auf der Karte", isOn: Binding(get: { an }, set: { _ = modell.lage.gruppeEinblenden(gruppeId: id, sichtbar: $0) }))
                    .labelsHidden()
                    .accessibilityLabel("Gruppe \(g.data.name) auf der Karte")
            }
            .opacity(an ? 1 : 0.6)
        }
    }
}

/// Eigene Seite einer Gruppe: Kartenschalter, Ziele nach Art; Plus legt ein Ziel an, „…“ bearbeitet oder löst auf.
private struct GruppenSeite: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var zurueck
    let gruppeId: String
    let auswahl: Zielauswahl
    let oeffnen: (String) -> Void
    @State private var gruppe: GruppenBearbeitung?
    @State private var neuesZiel: NeuesZielAuswahl?
    @State private var aufloesen = false

    var body: some View {
        let stand = modell.stand
        if let g = stand.zielgruppen[gruppeId] {
            List {
                if auswahl.aktiv {
                    AuswahlZeile(auswahl: auswahl, sichtbar: Zielverzeichnis.shared.sichtbare(stand: stand, gruppeId: gruppeId), gruppe: $gruppe)
                }
                Section {
                    Toggle(isOn: Binding(get: { stand.gruppeEingeblendet(id: gruppeId) }, set: { _ = modell.lage.gruppeEinblenden(gruppeId: gruppeId, sichtbar: $0) })) {
                        Label("Gruppe auf der Karte", systemImage: "map")
                    }
                } footer: {
                    Text(Zielverzeichnis.shared.GRUPPE_KARTE)
                }
                ZielAbschnitte(gruppeId: gruppeId, suche: "", auswahl: auswahl, oeffnen: oeffnen)
            }
            .navigationTitle(g.data.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        ForEach(Zielverzeichnis.shared.anlegenArten, id: \.self) { art in
                            Button(Zieleditor.shared.artTitel(art: art), systemImage: ZielAbschnitte.symbol(art)) {
                                neuesZiel = NeuesZielAuswahl(ziel: Zieleditor.shared.neu(art: art, gruppeId: gruppeId))
                            }
                        }
                    } label: {
                        Label("Ziel anlegen", systemImage: "plus")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Gruppe bearbeiten", systemImage: "pencil") { gruppe = GruppenBearbeitung(id: gruppeId, gruppe: g.data) }
                        Button("Gruppe auflösen", systemImage: "folder.badge.minus", role: .destructive) { aufloesen = true }
                    } label: {
                        Label("Gruppe", systemImage: "ellipsis")
                    }
                }
            }
            .sheet(item: $gruppe) { b in GruppeBearbeiten(bearbeitung: b) { auswahl.ende() } }
            .sheet(item: $neuesZiel) { n in
                NavigationStack { ZielEditor(id: n.zielId, neu: n.ziel) }
            }
            .alert("Gruppe „\(g.data.name)“ auflösen?", isPresented: $aufloesen) {
                Button("Abbrechen", role: .cancel) {}
                Button("Auflösen", role: .destructive) {
                    for paar in Zielverzeichnis.shared.gruppeLoesen(stand: modell.stand, gruppeId: gruppeId) {
                        if let zid = paar.first as? String, let z = paar.second { _ = modell.lage.setzen(art: .ziel, id: zid, daten: z) }
                    }
                    _ = modell.lage.loeschen(art: .zielgruppe, id: gruppeId)
                    zurueck()
                }
            } message: {
                Text(Zielverzeichnis.shared.AUFLOESEN_TEXT)
            }
            .onDisappear { auswahl.ende() }
        } else {
            ContentUnavailableView("Gruppe wurde aufgelöst", systemImage: "folder")
        }
    }
}

/// Oben in der Liste: Anzahl ausgewählter Ziele, daneben „Optionen“ und „Fertig“ als blaue Kapseln.
private struct AuswahlZeile: View {
    @Environment(AppModell.self) private var modell
    let auswahl: Zielauswahl
    let sichtbar: [String]
    @Binding var gruppe: GruppenBearbeitung?

    var body: some View {
        let stand = modell.stand
        HStack(spacing: 10) {
            Text(Zielverzeichnis.shared.auswahlText(n: Int32(auswahl.ids.count))).font(.subheadline.weight(.semibold))
            Spacer()
            Menu {
                Button("Alle auswählen", systemImage: "checkmark.circle") { auswahl.alle(sichtbar) }
                Menu {
                    ForEach(stand.zielgruppenSortiert, id: \.id) { g in
                        Button(g.data.name, systemImage: g.data.symbol) { zuordnen(g.id) }
                    }
                    Button("Neue Gruppe …", systemImage: "folder.badge.plus") {
                        gruppe = GruppenBearbeitung(id: nil, gruppe: Zielgruppe(name: "", symbol: "folder.fill", farbe: "#0A84FF"), zuordnen: Array(auswahl.ids))
                    }
                } label: {
                    Label("Zur Gruppe hinzufügen", systemImage: "folder.badge.plus")
                }
                .disabled(auswahl.ids.isEmpty)
                if auswahl.ids.contains(where: { stand.ziele[$0]?.data.gruppeId != nil }) {
                    Button("Aus Gruppe entfernen", systemImage: "folder.badge.minus") { zuordnen(nil) }
                }
                Divider()
                Button("Fertig", systemImage: "checkmark") { auswahl.ende() }
            } label: {
                Kapsel(titel: "Optionen")
            }
            .buttonStyle(.plain)
            Button { auswahl.ende() } label: { Kapsel(titel: "Fertig") }
                .buttonStyle(.plain)
        }
    }

    private func zuordnen(_ gruppeId: String?) {
        for paar in Zielverzeichnis.shared.zuordnen(stand: modell.stand, ids: Array(auswahl.ids), gruppeId: gruppeId) {
            if let id = paar.first as? String, let z = paar.second { _ = modell.lage.setzen(art: .ziel, id: id, daten: z) }
        }
        auswahl.ende()
    }

    private struct Kapsel: View {
        let titel: String
        var body: some View {
            Text(titel)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 32)
                .background(Color.accentColor, in: .capsule)
                .contentShape(.capsule)
        }
    }
}

struct GruppenBearbeitung: Identifiable {
    let id: String?
    let gruppe: Zielgruppe
    /// Neue Gruppe: diese Ziele gleich hineinnehmen.
    var zuordnen: [String] = []
}

/// Gruppe anlegen oder bearbeiten wie bisher: Name, Farbe und Symbol.
private struct GruppeBearbeiten: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let bearbeitung: GruppenBearbeitung
    let gesichert: () -> Void
    @State private var name = ""
    @State private var farbe = ""
    @State private var symbol = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name, z. B. Verfahren Nord", text: $name)
                }
                Section("Farbe") {
                    HStack(spacing: 0) {
                        ForEach(Farben.shared.palette.indices, id: \.self) { i in
                            let e = Farben.shared.palette[i]
                            let hex = (e.second as String?) ?? "#0A84FF"
                            Button { farbe = hex } label: {
                                Circle().fill(Color(hex: hex)).frame(width: 30, height: 30)
                                    .overlay { if farbe.uppercased() == hex.uppercased() { Circle().stroke(.primary, lineWidth: 3).padding(-4) } }
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel((e.first as String?) ?? hex)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section("Symbol") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 12) {
                        ForEach(Zielgruppen.shared.symbole, id: \.self) { s in
                            Button { symbol = s } label: {
                                Image(systemName: s)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(symbol == s ? .white : .primary)
                                    .frame(width: 36, height: 36)
                                    .background(symbol == s ? Color(hex: farbe) : Color.secondary.opacity(0.14), in: .rect(cornerRadius: 9))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle(bearbeitung.id == nil ? "Neue Gruppe" : "Gruppe bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        let id = bearbeitung.id ?? Lage.companion.neueId()
                        guard modell.lage.setzen(art: .zielgruppe, id: id, daten: Zielgruppen.shared.mit(g: bearbeitung.gruppe, name: name, farbe: farbe, symbol: symbol)) else { return }
                        // Der Server verarbeitet der Reihe nach: Die Gruppe besteht, wenn die Zuordnung ankommt.
                        for paar in Zielverzeichnis.shared.zuordnen(stand: modell.stand, ids: bearbeitung.zuordnen, gruppeId: id) {
                            if let zid = paar.first as? String, let z = paar.second { _ = modell.lage.setzen(art: .ziel, id: zid, daten: z) }
                        }
                        if !bearbeitung.zuordnen.isEmpty { gesichert() }
                        schliessen()
                    }
                    .disabled(!Zielgruppen.shared.gueltig(name: name))
                }
            }
            .onAppear { name = bearbeitung.gruppe.name; farbe = bearbeitung.gruppe.farbe; symbol = bearbeitung.gruppe.symbol }
        }
        .presentationDetents([.medium, .large])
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
                ohneStandort(v)
                beziehungen()
                angaben(v.data)
                if !Anhaenge.shared.bilder(z: v.data).isEmpty || !Anhaenge.shared.dateien(z: v.data).isEmpty {
                    AnhaengeAbschnitt(ziel: v.data, aendern: { _ in }, nurAnsehen: true)
                }
                Section {
                    Text("Zuletzt geändert von \(modell.stand.name(akteurId: v.updatedBy)), \(Format.shared.vor(ms: v.updatedAt, jetztMs: jetzt))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
        }
    }

    /// Zielobjekt ohne Ort: Hinweis wie bisher unter der Karte (der Ort kommt über die Anschrift).
    @ViewBuilder private func ohneStandort(_ v: Versioniert<Ziel>) -> some View {
        if v.data.art == .objekt, modell.stand.ortung(ziel: v, jetztMs: jetzt, tiefe: 0) == nil {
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

    /// Einsteigen wie bisher: Zielfahrzeuge bzw. Zielobjekte nach Entfernung, beim Fahrzeug unter „Sonstiges“ auch
    /// „Anderes Fahrzeug“; Haken an der aktuellen Wahl.
    private func einsteigenListe(_ art: BindungsArt) -> some View {
        let z = modell.stand.ziele[id]?.data
        let mein = modell.standort.aktuell.map { GeoPunkt(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }
        let kandidaten = Zieleditor.shared.einstiegsKandidaten(stand: modell.stand, zielId: id, art: art, nahe: mein, jetztMs: jetzt)
        let gewaehlt = z?.bindung?.art == art ? z?.bindung?.zielId : nil
        let anderes = z?.bindung?.art == .fahrzeug && z?.bindung?.zielId == nil
        return NavigationStack {
            List {
                Section {
                    if kandidaten.isEmpty {
                        Text(Zieleditor.shared.einstiegLeer(art: art)).foregroundStyle(.secondary)
                    }
                    ForEach(kandidaten, id: \.id) { k in
                        einstiegZeile(k.titel, untertitel: k.untertitel, meter: k.meter?.doubleValue, gewaehlt: gewaehlt == k.id) {
                            einsteigenIn(art, zielId: k.id)
                        }
                    }
                } header: {
                    Text(Zieleditor.shared.einstiegListe(art: art))
                }
                if art == .fahrzeug {
                    Section {
                        einstiegZeile("Anderes Fahrzeug", untertitel: "Nicht als Zielfahrzeug angelegt", meter: nil, gewaehlt: anderes) {
                            einsteigenIn(art, zielId: nil)
                        }
                    } header: {
                        Text("Sonstiges")
                    }
                }
            }
            .navigationTitle(Zieleditor.shared.einstiegTitel(art: art))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { einsteigen = nil } } }
        }
    }

    private func einsteigenIn(_ art: BindungsArt, zielId: String?) {
        if let z = modell.stand.ziele[id]?.data {
            _ = modell.lage.setzen(art: .ziel, id: id, daten: Zieleditor.shared.einsteigen(z: z, art: art, zielId: zielId))
        }
        einsteigen = nil
    }

    /// Zeile wie in der Fahrzeugwahl der Kräfte: Name groß, darunter Zusatz, rechts Entfernung und Haken.
    private func einstiegZeile(_ titel: String, untertitel: String, meter: Double?, gewaehlt: Bool, aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(titel).font(.headline).lineLimit(1)
                    Text(untertitel).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if let meter {
                    Text(Format.shared.entfernung(meter: meter)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                if gewaehlt {
                    Image(systemName: "checkmark").foregroundStyle(.tint)
                }
            }
        }
        .tint(.primary)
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
                        BeziehungsZeile(beziehung: b.beziehung.data, anderes: b.anderes.data)
                    } else {
                        NavigationLink(value: b.anderes.id) {
                            BeziehungsZeile(beziehung: b.beziehung.data, anderes: b.anderes.data)
                        }
                    }
                }
            }
        }
    }
}

/// Zeile einer Beziehung wie bisher: Symbol in Zielfarbe, Name fett, darunter „Halter · Zielfahrzeug“; beendete blass
/// und durchgestrichen.
struct BeziehungsZeile: View {
    let beziehung: Beziehung
    let anderes: Ziel

    var body: some View {
        let beendet = Beziehungen.shared.beendet(b: beziehung)
        HStack(spacing: 12) {
            Image(systemName: ZielAbschnitte.symbol(anderes.art))
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.ziele)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(anderes.anzeigename)
                    .font(.body.weight(.semibold))
                    .strikethrough(beendet)
                Text(Beziehungen.shared.details(b: beziehung, anderes: anderes))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .opacity(beendet ? 0.6 : 1)
    }
}

/// Ziel bearbeiten (aus „Bearbeiten“ der Zielansicht): alle Angaben, Standortquelle, Gruppe, Beziehungen.
/// Felder und Regeln kommen aus dem Kern (gleich wie auf Android). Änderungen gelten erst mit „Sichern“; Unterwegs,
/// Sichtbarkeit und Beziehungen wirken sofort.
struct ZielEditor: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let id: String
    /// Neues Ziel (wie bisher derselbe Editor, Titel „Neu: …“); `nil` beim Bearbeiten.
    var neu: Ziel? = nil
    /// Nach dem Sichern eines neuen Ziels, mit seiner Kennung (z. B. um es gleich zu verbinden).
    var angelegt: ((String) -> Void)? = nil
    var aufKarte: () -> Void = {}
    var standortSetzen: (() -> Void)?

    @State private var z: Ziel?
    @State private var loeschen = false
    @State private var beziehung: BeziehungKontext?
    @State private var standortWahl = false
    @State private var sucheAnschrift = false
    @State private var ortFehler: String?

    var body: some View {
        let stand = modell.stand
        let istNeu = neu != nil
        if let basis = stand.ziele[id]?.data ?? neu {
            let aktuell = z ?? basis
            let fehlt = Zieleditor.shared.fehlt(z: aktuell)
            let jetzt = Int64(Date.now.timeIntervalSince1970 * 1000)
            // Aufbau wie in der bisherigen App: Angaben nach Art, frühere Angaben, Gruppe, Beziehungen, Fotos, Notizen,
            // Standort. „Unterwegs“ steht in der Zielansicht, der Kartenschalter in der Liste.
            Form {
                let felder = Zieleditor.shared.felder(art: aktuell.art)
                Section(Zieleditor.shared.artTitel(art: aktuell.art).replacingOccurrences(of: "Ziel", with: "").capitalized) {
                    ForEach(felder.filter { $0.schluessel != "hinweise" }, id: \.schluessel) { f in
                        feld(f, basis: basis, aktuell: aktuell)
                    }
                }

                let frueher = Zieleditor.shared.fruehereAngaben(z: aktuell)
                if !frueher.isEmpty {
                    Section {
                        ForEach(frueher.indices, id: \.self) { i in
                            LabeledContent((frueher[i].first as String?) ?? "", value: (frueher[i].second as String?) ?? "")
                        }
                        Button("Frühere Angaben entfernen", systemImage: "eraser", role: .destructive) {
                            z = Zieleditor.shared.ohneFruehereAngaben(z: aktuell)
                        }
                    } header: {
                        Text("Frühere Angaben")
                    } footer: {
                        Text(Zieleditor.shared.FRUEHERE_HINWEIS)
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

                if istNeu {
                    Section("Beziehungen") {
                        Text(Zieleditor.shared.BEZIEHUNGEN_NACH_SICHERN).foregroundStyle(.secondary)
                    }
                } else {
                Section {
                    let verbunden = stand.verbundeneZiele(zielId: id)
                    if verbunden.isEmpty { Text(Beziehungen.shared.KEINE).foregroundStyle(.secondary) }
                    ForEach(verbunden, id: \.beziehung.id) { b in
                        Button {
                            beziehung = BeziehungKontext(id: b.beziehung.id, beziehung: b.beziehung.data, neu: false)
                        } label: {
                            HStack {
                                BeziehungsZeile(beziehung: b.beziehung.data, anderes: b.anderes.data)
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    Button("Beziehung hinzufügen", systemImage: "link.badge.plus") {
                        beziehung = BeziehungKontext(id: Lage.companion.neueId(), beziehung: Beziehungen.shared.leer(von: id), neu: true)
                    }
                } header: {
                    Text("Beziehungen")
                } footer: {
                    Text(Beziehungen.shared.HINWEIS)
                }
                }

                AnhaengeAbschnitt(ziel: aktuell) { aenderung in
                    if istNeu {
                        z = aenderung(z ?? basis)
                    } else {
                        if let jetzt = modell.stand.ziele[id]?.data { _ = modell.lage.setzen(art: .ziel, id: id, daten: aenderung(jetzt)) }
                        if let z0 = z { z = aenderung(z0) }
                    }
                }

                if let notiz = felder.first(where: { $0.schluessel == "hinweise" }) {
                    Section("Notizen") {
                        TextField(notizHinweis(aktuell.art), text: Binding(
                            get: { Zieleditor.shared.wert(z: z ?? basis, schluessel: notiz.schluessel) },
                            set: { z = Zieleditor.shared.setzen(z: z ?? basis, schluessel: notiz.schluessel, wert: $0) }
                        ), axis: .vertical)
                        .lineLimit(4...20)
                    }
                }

                standortAbschnitt(stand: stand, aktuell: aktuell, jetzt: jetzt)

                if !istNeu {
                    Section {
                        Button("Ziel löschen", systemImage: "trash", role: .destructive) { loeschen = true }
                    }
                }
            }
            .navigationTitle(Zieleditor.shared.editorTitel(art: basis.art, neu: istNeu))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        if istNeu {
                            _ = modell.lage.setzen(art: .ziel, id: id, daten: Zieleditor.shared.fertig(z: aktuell))
                            angelegt?(id)
                        } else if let z {
                            _ = modell.lage.setzen(art: .ziel, id: id, daten: Zieleditor.shared.fertig(z: z))
                        }
                        schliessen()
                    }
                    .disabled(fehlt != nil || (istNeu && Zieleditor.shared.leer(z: aktuell)))
                    .accessibilityIdentifier("Sichern")
                }
            }
            .alert("Ziel für alle löschen?", isPresented: $loeschen) {
                Button("Abbrechen", role: .cancel) {}
                Button("Löschen", role: .destructive) {
                    _ = modell.lage.loeschen(art: .ziel, id: id)
                    schliessen()
                }
            }
            .sheet(isPresented: $standortWahl) {
                Standortwahl(titel: "Standort wählen", anfang: aktuell.standort.map { GeoPunkt(lat: $0.lat, lon: $0.lon) }, zielId: id) { p in
                    z = Zieleditor.shared.standortSetzen(z: z ?? basis, p: p, jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000))
                }
            }
            .sheet(item: $beziehung) { k in
                BeziehungEditor(eigenesId: id, kontext: k)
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
    @ViewBuilder private func feld(_ f: Zielfeld, basis: Ziel, aktuell: Ziel) -> some View {
        let bindung = Binding(
            get: { Zieleditor.shared.wert(z: z ?? basis, schluessel: f.schluessel) },
            set: { z = Zieleditor.shared.setzen(z: z ?? basis, schluessel: f.schluessel, wert: $0) }
        )
        if Zieleditor.shared.mitVorschlaegen(schluessel: f.schluessel) {
            AnschriftFeld(titel: f.titel, text: bindung) { t in
                z = Zieleditor.shared.anschriftUebernehmen(z: z ?? basis, t: t, jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000))
            }
        } else if f.schluessel == "geburtsdatum" {
            HStack {
                TextField(f.titel, text: bindung, prompt: Text("\(f.titel) (\(f.hinweis))")).keyboardType(.numbersAndPunctuation)
                let k = Calendar.current.dateComponents([.year, .month, .day], from: .now)
                if let a = Zieleditor.shared.alter(geburtsdatum: aktuell.geburtsdatum, jahr: Int32(k.year!), monat: Int32(k.month!), tag: Int32(k.day!)) {
                    Text("\(a.intValue) Jahre").foregroundStyle(.secondary)
                } else if Zieleditor.shared.datumUngueltig(z: aktuell) {
                    Text("Datum prüfen").foregroundStyle(.red)
                }
            }
        } else {
            TextField(f.titel, text: bindung, prompt: Text(f.hinweis.isEmpty ? f.titel : "\(f.titel), \(f.hinweis)"))
                .textInputAutocapitalization(f.grossbuchstaben ? .characters : .sentences)
                .autocorrectionDisabled(f.grossbuchstaben)
        }
    }

    /// Standort wie bisher: was gilt (Tracker, von Hand gesetzt) mit kleiner Karte, darunter „Standort ändern“ mit
    /// Karte/Adresse, Anschrift, eigenem Standort, GPS-Tracker und Entfernen.
    @ViewBuilder private func standortAbschnitt(stand: LageStand, aktuell: Ziel, jetzt: Int64) -> some View {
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

struct BeziehungKontext: Identifiable {
    let id: String
    let beziehung: Beziehung
    let neu: Bool
}

/// Beziehung anlegen oder bearbeiten wie bisher: anderes Ziel wählen (vorhanden, über die Suche, oder neu anlegen),
/// dann nur die Art der Beziehung als Freitext; bestehende lassen sich löschen.
private struct BeziehungEditor: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let eigenesId: String
    let kontext: BeziehungKontext
    @State private var b: Beziehung
    @State private var anderesId: String
    @State private var suche = ""
    @State private var anlegen: NeuesZielAuswahl?
    @State private var loeschen = false

    init(eigenesId: String, kontext: BeziehungKontext) {
        self.eigenesId = eigenesId
        self.kontext = kontext
        _b = State(initialValue: kontext.beziehung)
        _anderesId = State(initialValue: kontext.beziehung.nach.isEmpty ? "" : kontext.beziehung.andere(als: eigenesId))
    }

    var body: some View {
        let stand = modell.stand
        let anderes = anderesId.isEmpty ? nil : stand.ziele[anderesId]
        NavigationStack {
            Form {
                if let anderes {
                    Section("Verbunden mit") {
                        HStack {
                            Label(anderes.data.anzeigename, systemImage: ZielAbschnitte.symbol(anderes.data.art))
                            Spacer()
                            if kontext.neu {
                                Button("Ändern") { anderesId = "" }
                                    .font(.subheadline)
                            }
                        }
                    }
                    Section {
                        TextField(Beziehungen.shared.ART_PLATZHALTER, text: Binding(get: { b.bezeichnung }, set: { b = Beziehungen.shared.mitBezeichnung(b: b, text: $0) }), axis: .vertical)
                            .lineLimit(1...3)
                    } header: {
                        Text("Art der Beziehung")
                    }
                } else {
                    Section {
                        TextField(Beziehungen.shared.SUCHE, text: $suche)
                            .autocorrectionDisabled()
                    }
                    Section("Neu anlegen und verbinden") {
                        ForEach(Beziehungen.shared.neuArten, id: \.self) { art in
                            Button("Neu: \(Zieleditor.shared.artTitel(art: art))", systemImage: ZielAbschnitte.symbol(art)) {
                                anlegen = NeuesZielAuswahl(ziel: Beziehungen.shared.neuesZiel(art: art))
                            }
                        }
                    }
                    ForEach(Beziehungen.shared.auswahl(stand: stand, eigenesId: eigenesId, suche: suche), id: \.titel) { a in
                        Section(a.titel) {
                            ForEach(a.ziele, id: \.id) { z in
                                Button {
                                    anderesId = z.id
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(z.data.anzeigename).foregroundStyle(.primary)
                                        if let zweite = z.data.zweiteZeile {
                                            Text(zweite).font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                if !kontext.neu {
                    Section {
                        Button("Beziehung löschen", systemImage: "trash", role: .destructive) { loeschen = true }
                    }
                }
            }
            .navigationTitle(kontext.neu ? "Neue Beziehung" : "Beziehung")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        let fertig = Beziehungen.shared.sichern(b: b, eigenesId: eigenesId, anderesId: anderesId, neu: kontext.neu, ich: stand.ichId)
                        _ = modell.lage.setzen(art: .beziehung, id: kontext.id, daten: fertig)
                        schliessen()
                    }
                    .disabled(anderes == nil)
                }
            }
            .alert("Beziehung löschen?", isPresented: $loeschen) {
                Button("Abbrechen", role: .cancel) {}
                Button("Löschen", role: .destructive) {
                    _ = modell.lage.loeschen(art: .beziehung, id: kontext.id)
                    schliessen()
                }
            }
            .sheet(item: $anlegen) { n in
                NavigationStack { ZielEditor(id: n.zielId, neu: n.ziel, angelegt: { neueId in anderesId = neueId }) }
            }
        }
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
    @FocusState private var fokus: Bool

    /// Wie bisher: bis zu drei Zeilen, Löschknopf beim Tippen, Vorschläge nur solange das Feld aktiv ist (Titel und
    /// Ort darunter, ohne Symbol), in der Nähe des eigenen Standorts gesucht.
    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            TextField(titel, text: Binding(get: { text }, set: { tippt = true; text = $0 }), axis: .vertical)
                .lineLimit(1...3)
                .textContentType(.fullStreetAddress)
                .focused($fokus)
            if fokus, !text.isEmpty {
                Button {
                    text = ""
                    vorschlaege = []
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary).frame(width: 28, height: 22).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Feld leeren")
            }
        }
        .onChange(of: fokus) { _, jetzt in if !jetzt { vorschlaege = []; tippt = false } }
        .task(id: tippt ? text : "") {
            guard tippt, text.trimmingCharacters(in: .whitespaces).count >= 3, let api = modell.api else { vorschlaege = []; return }
            try? await Task.sleep(for: .milliseconds(300))
            if Task.isCancelled { return }
            let nahe = modell.standort.aktuell.map { GeoPunkt(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }
            vorschlaege = Array(((try? await api.suche(text: text, nahe: nahe)) ?? []).prefix(5))
        }
        if fokus {
            ForEach(vorschlaege, id: \.id) { t in
                Button {
                    tippt = false
                    vorschlaege = []
                    fokus = false
                    waehlen(t)
                } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.titel).foregroundStyle(Color.primary)
                        if !t.untertitel.isEmpty { Text(t.untertitel).font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
        }
    }
}
