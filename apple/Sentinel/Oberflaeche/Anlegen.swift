import SentinelKern
import SwiftUI

extension Color {
    /// Farbe aus „#RRGGBB“.
    init(hex: String) {
        let wert = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x0A84FF
        self.init(red: Double((wert >> 16) & 0xFF) / 255, green: Double((wert >> 8) & 0xFF) / 255, blue: Double(wert & 0xFF) / 255)
    }

    static let setzen = Color(hex: "#FFD60A")
    static let ziele = Color(hex: Farben.shared.ZIELE)
}

/// Plus-Menü: Ziele und Markierungen anlegen, gleiche Reihenfolge und Begriffe wie auf Android (aus dem Kern).
struct PlusMenue: View {
    var paket = false
    var orte = false
    var dauerhaftBearbeiten: (() -> Void)? = nil
    let waehlen: (Anlegbar) -> Void
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        // Kacheln nach Gruppen wie in der früheren App (Fahndung, ÖPNV, Ziele, Markierung, Auswertung).
        let gruppen = AnlegbarCompanion.shared.gruppen(paket: paket, orte: orte)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(gruppen.indices, id: \.self) { i in
                        abschnitt((gruppen[i].first as String?) ?? "", (gruppen[i].second as? [Anlegbar]) ?? [])
                    }
                }
                .padding(16)
            }
            .navigationTitle("Hinzufügen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { schliessen() } } }
        }
    }

    private func abschnitt(_ titel: String, _ eintraege: [Anlegbar]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(titel).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                ForEach(eintraege.indices, id: \.self) { i in
                    let e = eintraege[i]
                    Button { waehlen(e) } label: {
                        VStack(spacing: 8) {
                            Image(systemName: e.symbol.sf).font(.system(size: 24, weight: .semibold)).frame(height: 30)
                            Text(e.titel)
                                .font(.caption.weight(.semibold))
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: .infinity, minHeight: 86)
                        .overlay(alignment: .topTrailing) {
                            // Wie bisher: Ziele mit dynamischer Standortquelle (Person, Fahrzeug) tragen das Funksymbol.
                            if let z = e as? AnlegbarNeuesZiel, z.art != .objekt {
                                Image(systemName: "dot.radiowaves.left.and.right")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.secondary)
                                    .padding(8)
                                    .accessibilityLabel("mit dynamischem Standort")
                            }
                        }
                        .contentShape(.rect(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 18))
                    .accessibilityLabel(e.titel)
                    .accessibilityIdentifier("Anlegen \(e.titel)")
                }
            }
        }
    }
}

/// Gelbe Leiste oben im Platzierungsmodus: Hinweis, Zurücknehmen, Abbrechen, Fertig.
struct Platzierungsleiste: View {
    let p: Platzierung
    let zuruecknehmen: () -> Void
    let abbrechen: () -> Void
    let fertig: () -> Void

    var body: some View {
        // Wie die frühere App: Hinweis, „Übernehmen“ sobald ein Ort gesetzt ist, bei Linien und Flächen „Fertig“.
        Hinweisleiste(hinweis: p.hinweis, uebernehmen: !p.mehrpunkt && p.kannBestaetigen ? fertig : nil, abbrechen: abbrechen) {
            if p.mehrpunkt {
                Button("Letzten Punkt entfernen", systemImage: "arrow.uturn.backward", action: zuruecknehmen)
                    .labelStyle(.iconOnly)
                    .disabled(!p.kannZuruecknehmen)
                Button("Fertig", action: fertig)
                    .fontWeight(.semibold)
                    .disabled(!p.kannBestaetigen)
            }
        }
        .padding(.horizontal, Mass.rand)
        .accessibilityIdentifier("Platzierungsleiste")
    }
}

/// Gelbe Leiste eines Sonderbereichs (dauerhafte Orte, Paket) mit „Fertig“ (gleich wie Android).
struct Bereichsleiste: View {
    let text: String
    let hinweis: String?
    var paket = false
    let fertig: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: paket ? "shippingbox.fill" : "pin.fill")
                .font(.title3)
                .foregroundStyle(.purple)
            VStack(alignment: .leading, spacing: 2) {
                Text(text).font(.subheadline.weight(.semibold)).lineLimit(1)
                if let hinweis { Text(hinweis).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            Button("Fertig", action: fertig)
                .buttonStyle(.glassProminent)
                .fontWeight(.semibold)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassEffect(.regular.tint(.purple.opacity(0.2)), in: .rect(cornerRadius: 20))
        .accessibilityIdentifier("Bereichsleiste")
    }
}

/// Offener Markierungseditor: Kennung, Ausgangsstand, neu angelegt oder bestehend.
struct Markierungsbearbeitung: Identifiable {
    let id: String
    let markierung: Markierung
    let neu: Bool
}

/// Editor einer Markierung (neu oder bestehend). Felder je nach Form, Prüfen und Bereinigen im Kern.
struct MarkierungsEditor: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let bearbeitung: Markierungsbearbeitung
    let verschieben: (String) -> Void

    @State private var titel = ""
    @State private var notiz = ""
    @State private var farbe = ""
    @State private var symbol = ""
    /// Radius als Text wie bisher („Radius in Metern“, „Meter“); Haltestellen zusätzlich mit Regler.
    @State private var radiusText = ""
    @State private var ebene = ""
    @State private var trackerId = ""
    @State private var ausloeser: Ausloeser = .verlassen
    @State private var ziele: Set<String> = []
    @State private var lebensdauer: Int = 0
    /// Fahndungsraum: Zeit der letzten Sichtung; beim neuen Raum optional die Haltestellen im Umkreis dazu.
    @State private var sichtung = Date.now
    @State private var haltestellen = false
    @State private var haltRadius = 500.0
    /// Felder ohne eigenes Eingabefeld (Anhänge, ÖPNV, zugeordnete Haltestelle) direkt an der Markierung.
    @State private var basis: Markierung?
    @State private var naheHalte: [NaherHalt] = []
    /// ÖPNV nach Fahrplan wie bisher: geladene Linie (Halte), Liniensuche nach „Andere Linie“.
    @State private var osmLinie: OsmLinie?
    @State private var linieWaehlen = false
    @State private var linienText = ""
    @State private var linienTreffer: [LinienTreffer] = []
    @State private var linienFehler: String?
    @State private var halteGeladen = false

    /// −1 = Ablauf unverändert lassen (nur bei bestehenden Markierungen).
    private static let unveraendert = -1
    private var ed: Markierungseditor { Markierungseditor.shared }
    private var jetztMs: Int64 { Int64(Date.now.timeIntervalSince1970 * 1000) }

    private var aktuell: Markierung {
        let m = basis ?? bearbeitung.markierung
        let radius: KotlinDouble? = ed.zeigtRadius(m: m) ? KotlinDouble(value: ed.radiusAusText(m: m, text: radiusText)) : m.radius
        let geaendert = ed.aendern(
            m: m, titel: titel, notiz: notiz, farbe: farbe, symbol: symbol, radius: radius,
            layerId: ebene, ausloeser: m.typ == .geofence ? ausloeser : m.ausloeser, ziele: Array(ziele).sorted()
        )
        let mitTracker = ed.mitTracker(m: geaendert, trackerId: trackerId)
        guard ed.zeigtSichtung(m: m) else { return mitTracker }
        return ed.mitSichtung(m: mitTracker, zeitMs: Int64(sichtung.timeIntervalSince1970 * 1000), jetztMs: jetztMs)
    }

    private func aendern(_ f: (Markierung) -> Markierung) { basis = f(basis ?? bearbeitung.markierung) }

    var body: some View {
        let m = aktuell
        let stand = modell.stand
        let fehlt = ed.fehlt(m: m)
        NavigationStack {
            Form {
                if ed.zeigtSichtung(m: m) { sichtungAbschnitte }
                if m.typ.istOepnv { oepnvAbschnitte(m) }
                if ed.zeigtHaltZuordnung(m: m) { haltZuordnung(m) }

                Section {
                    TextField(m.typ == .text ? "Text" : "Bezeichnung", text: $titel).leerbar($titel)
                    TextField("Notiz", text: $notiz, axis: .vertical).lineLimit(1...5).leerbar($notiz)
                }

                if ed.zeigtAnhaenge(m: m) {
                    AnhangListe(
                        anhaenge: m.anhaenge,
                        hinzufuegen: { a in aendern { ed.mitAnhaengen(m: $0, anhaenge: Anhaenge.shared.mit(liste: $0.anhaenge, a: a)) } },
                        ersetzen: { id, a in aendern { ed.mitAnhaengen(m: $0, anhaenge: Anhaenge.shared.ersetzen(liste: $0.anhaenge, blobId: id, a: a)) } },
                        entfernen: { id in aendern { ed.mitAnhaengen(m: $0, anhaenge: Anhaenge.shared.ohne(liste: $0.anhaenge, blobId: id)) } }
                    )
                }

                if ed.zeigtStandortspur(m: m) {
                    // Einstellung der Standortspur: Farbe nach Alter oder nach Häufigkeit (über alle Fahnder).
                    let haeufigkeit = symbol == Markierung.companion.STANDORTSPUR_HAEUFIGKEIT
                    Section {
                        Picker("Farbe nach", selection: Binding(
                            get: { haeufigkeit },
                            set: { symbol = $0 ? Markierung.companion.STANDORTSPUR_HAEUFIGKEIT : Markierung.companion.STANDORTSPUR }
                        )) {
                            Text("Alter").tag(false)
                            Text("Häufigkeit").tag(true)
                        }
                        .pickerStyle(.segmented)
                    } header: {
                        Text("Standortspur")
                    } footer: {
                        Text(ed.standortspurHinweis(haeufigkeit: haeufigkeit))
                    }
                }

                if ed.zeigtFarbe(m: m) {
                    Section("Farbe") {
                        HStack(spacing: 0) {
                            ForEach(Farben.shared.palette.indices, id: \.self) { i in
                                let eintrag = Farben.shared.palette[i]
                                let hex = (eintrag.second as String?) ?? "#FF9F0A"
                                let gewaehlt = farbe.uppercased() == hex.uppercased()
                                Button { farbe = hex } label: {
                                    Circle().fill(Color(hex: hex)).frame(width: 30, height: 30)
                                        .overlay { if gewaehlt { Circle().stroke(.primary, lineWidth: 3).padding(-4) } }
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel((eintrag.first as String?) ?? hex)
                                .accessibilityAddTraits(gewaehlt ? .isSelected : [])
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                if ed.zeigtSymbol(m: m) {
                    Section("Symbol") {
                        let gewaehltes = Symbol.companion.vonGespeichert(wert: symbol, ersatz: .nadel)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 12) {
                            ForEach(Symbol.companion.marker, id: \.self) { s in
                                Button { symbol = s.schluessel } label: {
                                    Image(systemName: s.sf)
                                        .font(.system(size: 16, weight: .semibold))
                                        .frame(width: 34, height: 34)
                                        .background(s == gewaehltes ? Color(hex: farbe).opacity(0.35) : Color.secondary.opacity(0.12), in: .circle)
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(s == gewaehltes ? .isSelected : [])
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                if m.typ == .haltestellen {
                    Section("Umkreis") {
                        HStack(spacing: 12) {
                            Slider(value: Binding(
                                get: { ed.haltestellenRegler(text: radiusText) },
                                set: { radiusText = ed.haltestellenText(regler: $0) }
                            ), in: 100...3000)
                            TextField("Meter", text: $radiusText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 64)
                                .leerbar($radiusText)
                            Text("m").foregroundStyle(.secondary)
                        }
                    }
                }

                if ed.zeigtZiele(m: m) { geofenceAbschnitte(m, stand) }

                if m.typ == .kreis {
                    Section("Radius in Metern") {
                        TextField("Radius", text: $radiusText).keyboardType(.numberPad).leerbar($radiusText)
                    }
                }

                Section {
                    Picker("Ebene", selection: $ebene) {
                        ForEach(ed.ebenen(stand: stand, b: modell.bereich), id: \.id) { e in
                            Label(e.name, systemImage: e.symbol).tag(e.id)
                        }
                    }
                } footer: {
                    Text(Markierungseditor.shared.EBENE_HINWEIS)
                }

                if ed.zeigtLebensdauer(m: m) {
                    Section {
                        Picker("Lebensdauer", systemImage: "timer", selection: $lebensdauer) {
                            if !bearbeitung.neu, let ablauf = bearbeitung.markierung.ablauf {
                                Text("Bis \(Date(timeIntervalSince1970: Double(ablauf.int64Value) / 1000).formatted(date: .abbreviated, time: .shortened))")
                                    .tag(Self.unveraendert)
                            }
                            ForEach(ed.lebensdauern, id: \.sekunden) { l in
                                Text(l.titel).tag(Int(l.sekunden))
                            }
                        }
                    } footer: {
                        Text(lebensdauer == 0 ? "Bleibt, bis sie jemand löscht." : "Löscht sich danach von selbst, damit die Karte übersichtlich bleibt.")
                    }
                }

                if !bearbeitung.neu {
                    Section {
                        if !m.typ.istOepnv {
                            Button("Auf der Karte verschieben", systemImage: "arrow.up.and.down.and.arrow.left.and.right") {
                                schliessen()
                                verschieben(bearbeitung.id)
                            }
                        }
                        Button("Löschen", systemImage: "trash", role: .destructive) {
                            _ = modell.lage.loeschen(art: .markierung, id: bearbeitung.id)
                            schliessen()
                        }
                    } footer: {
                        if let v = stand.markierungen[bearbeitung.id] {
                            let wann = Date(timeIntervalSince1970: Double(v.updatedAt) / 1000).formatted(.relative(presentation: .named))
                            Text("Zuletzt geändert von \(stand.name(akteurId: v.updatedBy)), \(wann)")
                        }
                    }
                }
            }
            .navigationTitle(bearbeitung.neu ? "Neu: \(Formen.shared.titel(f: m.typ))" : Formen.shared.titel(f: m.typ))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        let dauer: KotlinInt? = lebensdauer == Self.unveraendert ? nil : KotlinInt(int: Int32(lebensdauer))
                        let fertig = ed.sichern(m: m, lebensdauerSekunden: dauer, jetztMs: jetztMs)
                        _ = modell.lage.markierungSichern(m: fertig, id: bearbeitung.id)
                        if bearbeitung.neu && haltestellen && ed.zeigtSichtung(m: fertig) {
                            _ = modell.lage.markierungSichern(m: ed.haltestellenZu(raum: fertig, radius: haltRadius), id: Lage.companion.neueId())
                        }
                        schliessen()
                    }
                    .disabled(fehlt != nil)
                    .accessibilityIdentifier("Sichern")
                }
            }
        }
        .onAppear {
            let m = bearbeitung.markierung
            basis = m
            titel = m.titel
            notiz = m.notiz
            farbe = m.farbe
            symbol = m.symbol
            radiusText = ed.radiusText(m: m)
            ebene = m.layerId
            trackerId = m.trackerId ?? ""
            if let z = m.zeit { sichtung = Date(timeIntervalSince1970: Double(z.int64Value) / 1000) }
            ausloeser = m.ausloeser ?? .verlassen
            ziele = Set(m.ziele)
            lebensdauer = bearbeitung.neu || m.ablauf == nil ? 0 : Self.unveraendert
        }
    }

    // MARK: Fahndungsraum

    @ViewBuilder private var sichtungAbschnitte: some View {
        Section {
            DatePicker("Datum und Uhrzeit", selection: $sichtung, in: ...Date.now, displayedComponents: [.date, .hourAndMinute])
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(ed.sichtungMinuten.map { $0.intValue }, id: \.self) { minuten in
                    // Einmalige Aktion: setzt die Zeit, bleibt aber nicht ausgewählt.
                    Button { sichtung = Date.now.addingTimeInterval(TimeInterval(-minuten * 60)) } label: {
                        Text(ed.sichtungTitel(minuten: Int32(minuten)))
                            .font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .tint(.accentColor)
                    .accessibilityLabel(minuten == 0 ? "Jetzt" : "vor \(minuten) Minuten")
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("Letzte Sichtung")
        } footer: {
            Text("Knöpfe: Minuten vor jetzt. Ab diesem Zeitpunkt wächst der Raum, in dem sich die Zielperson zu Fuß, mit dem ÖPNV oder dem Fahrzeug befinden kann.")
        }
        if bearbeitung.neu {
            Section {
                Toggle("Haltestellen im Umkreis", systemImage: "bus.fill", isOn: $haltestellen)
                if haltestellen {
                    Picker("Umkreis", selection: $haltRadius) {
                        ForEach(ed.haltestellenRadien.map { $0.doubleValue }, id: \.self) { meter in
                            Text(Format.shared.entfernung(meter: meter)).tag(meter)
                        }
                    }
                }
            } footer: {
                Text("Zeigt zusätzlich alle Bus- und Bahnhaltestellen rund um den Ort der letzten Sichtung.")
            }
        }
    }

    // MARK: Geofence

    @ViewBuilder private func geofenceAbschnitte(_ m: Markierung, _ stand: LageStand) -> some View {
        Section {
            Picker("Alarm beim", selection: $ausloeser) {
                Text("Verlassen").tag(Ausloeser.verlassen)
                Text("Betreten").tag(Ausloeser.betreten)
            }
            .pickerStyle(.segmented)
            if m.radius != nil {
                HStack {
                    Text("Radius")
                    Spacer()
                    TextField("Meter", text: $radiusText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 80)
                        .leerbar($radiusText)
                    Text("m").foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Alarm")
        } footer: {
            Text(ausloeser == .betreten
                 ? "Betritt eines der Ziele den Bereich, bekommen alle in der Instanz einen Alarm."
                 : "Verlässt eines der Ziele den Bereich, bekommen alle in der Instanz einen Alarm.")
        }
        Section {
            if stand.zieleSortiert.isEmpty {
                Text("Noch keine Ziele angelegt.").foregroundStyle(.secondary)
            }
            ForEach(stand.zieleSortiert, id: \.id) { z in
                Button {
                    if ziele.contains(z.id) { ziele.remove(z.id) } else { ziele.insert(z.id) }
                } label: {
                    HStack {
                        Label(z.data.anzeigename, systemImage: Self.zielSymbol(z.data.art)).foregroundStyle(.primary)
                        Spacer()
                        if ziele.contains(z.id) { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                    }
                }
                .accessibilityAddTraits(ziele.contains(z.id) ? .isSelected : [])
            }
        } header: {
            Text("Überwachte Ziele")
        } footer: {
            Text("Ausgewertet auf dem Server, der Alarm erreicht alle Verbundenen in der Instanz.")
        }
    }

    private static func zielSymbol(_ art: Zielart) -> String {
        switch art {
        case .person: "person.fill"
        case .fahrzeug: "car.fill"
        default: "house.fill"
        }
    }

    // MARK: ÖPNV

    @ViewBuilder private func oepnvAbschnitte(_ m: Markierung) -> some View {
        if ed.istEchteFahrt(m: m) {
            // Aus der ÖPNV-Karte übernommen: Halte und Zeiten kommen aus dem Fahrplan, nichts von Hand einzustellen.
            Section {
                if let l = m.linie {
                    HStack(spacing: 10) {
                        Linienschild(name: l.ref, mode: l.typ, eigene: l.farbe, groesse: 15)
                        Text("Richtung \(l.richtung)")
                    }
                }
                if let erster = m.haltNamen.first, let letzter = m.haltNamen.last {
                    LabeledContent("Strecke", value: "\(erster) → \(letzter)")
                }
            } header: {
                Text("Echte Fahrt")
            } footer: {
                Text("Zeiten und Verspätungen führt der Server laufend nach (Transitous).")
            }
            if m.typ.name == "OepnvLinie" {
                Section {
                    Teilwahl(teile: Binding(
                        get: { Set(ed.oepnvTeile(m: m)) },
                        set: { neu in aendern { ed.mitOepnvTeilen(m: $0, teile: Array(neu)) } }
                    ), minimum: 1)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets())
                } header: {
                    Text("Auf der Karte zeigen")
                }
            }
        } else if linieWaehlen || m.linie == nil {
            linienSuche(m)
        } else {
            if let l = m.linie {
                Section("Linie") {
                    HStack(spacing: 12) {
                        Linienschild(name: l.ref, mode: l.typ, eigene: l.farbe, groesse: 15)
                            .frame(minWidth: 52, alignment: .leading)
                        Text("Richtung \(l.richtung)").lineLimit(2)
                        Spacer()
                        Button("Andere Linie") {
                            linieWaehlen = true
                            osmLinie = nil
                            linienTreffer = []
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                    }
                }
                .task(id: l.id) {
                    if osmLinie?.id != l.id, let api = modell.api { osmLinie = try? await Streckeneditor.shared.linie(api: api, id: l.id) }
                }
            }
            if m.typ.name == "OepnvFahrzeug", let linie = osmLinie { halteAuswahl(m, linie) }
            if m.typ.name == "OepnvLinie", let erster = m.haltNamen.first, let letzter = m.haltNamen.last {
                Section("Strecke") {
                    LabeledContent("Ganze Linie", value: "\(erster) → \(letzter)")
                    LabeledContent("Halte", value: "\(m.haltNamen.count)")
                }
            }
            oepnvZeiten(m)
        }
    }

    /// Liniensuche wie bisher: Linien in der Nähe bzw. per Nummer, jede Fahrtrichtung ein Eintrag.
    @ViewBuilder private func linienSuche(_ m: Markierung) -> some View {
        Section {
            TextField("Liniennummer suchen, z. B. 369, U3, S1", text: $linienText)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.characters)
                .leerbar($linienText)
            ForEach(linienTreffer, id: \.id) { t in
                Button { Task { await linieWaehlen(t) } } label: {
                    HStack(spacing: 12) {
                        Linienschild(name: t.ref, mode: t.typ, eigene: t.farbe, groesse: 15)
                            .frame(minWidth: 52, alignment: .leading)
                        Text("Richtung \(t.richtung)").lineLimit(2)
                        Spacer()
                        if let meter = t.meter?.doubleValue {
                            Text(Format.shared.entfernung(meter: meter)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
                .tint(.primary)
            }
        } header: {
            Text(linienText.isEmpty ? "Linien in der Nähe" : "Linien")
        } footer: {
            Text("Jede Fahrtrichtung ist ein eigener Eintrag.")
        }
        .task(id: linienText) {
            try? await Task.sleep(for: .milliseconds(250))
            guard let api = modell.api, !Task.isCancelled else { return }
            linienTreffer = (try? await Streckeneditor.shared.suchen(api: api, text: linienText, nahe: bearbeitung.markierung.punkte.first)) ?? []
            linienFehler = linienTreffer.isEmpty && !linienText.isEmpty ? "Keine passende Linie gefunden." : nil
        }
        if let linienFehler {
            Section { Label(linienFehler, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
        }
    }

    private func linieWaehlen(_ t: LinienTreffer) async {
        guard let api = modell.api else { return }
        guard let linie = try? await Streckeneditor.shared.linie(api: api, id: t.id) else {
            linienFehler = "Linie konnte nicht geladen werden."
            return
        }
        osmLinie = linie
        aendern { Streckeneditor.shared.mitLinie(m: $0, linie: linie, neu: true) }
        if titel.isEmpty { titel = basis?.titel ?? "" }
        farbe = basis?.farbe ?? farbe
        linieWaehlen = false
        linienFehler = nil
    }

    /// Fahrzeug: Halt antippen, an dem es abfährt; es fährt bis zur Endhaltestelle.
    @ViewBuilder private func halteAuswahl(_ m: Markierung, _ linie: OsmLinie) -> some View {
        let start = Int(Streckeneditor.shared.startIndex(m: m, linie: linie))
        let ende = Int(Streckeneditor.shared.endIndex(m: m, linie: linie))
        Section {
            ForEach(linie.halte.indices, id: \.self) { i in
                let h = linie.halte[i]
                let drin = i >= start && i <= ende
                Button {
                    aendern { Streckeneditor.shared.mitStarthalt(m: $0, linie: linie, i: Int32(i)) }
                } label: {
                    HStack(spacing: 10) {
                        Circle().fill(drin ? Color(hex: m.farbe) : Color.secondary.opacity(0.25)).frame(width: 10, height: 10)
                        Text(h.name.isEmpty ? "Halt \(i + 1)" : h.name).foregroundStyle(drin ? .primary : .secondary)
                        Spacer()
                        if i == start { Text("Start").font(.caption.weight(.bold)).foregroundStyle(.tint) }
                        if i == ende { Text("Ende").font(.caption.weight(.bold)).foregroundStyle(.tint) }
                    }
                }
                .tint(.primary)
            }
        } header: {
            Text("Halte (\(m.punkte.count) gewählt)")
        } footer: {
            Text("Halt antippen, an dem das Fahrzeug abfährt; es fährt bis zur Endhaltestelle.")
        }
    }

    private func abfahrt(_ m: Markierung) -> Binding<Date> {
        Binding(
            get: { m.zeit.map { Date(timeIntervalSince1970: Double($0.int64Value) / 1000) } ?? .now },
            set: { neu in aendern { ed.mitAbfahrt(m: $0, ms: Int64(neu.timeIntervalSince1970 * 1000)) } }
        )
    }

    @ViewBuilder private func oepnvZeiten(_ m: Markierung) -> some View {
        if m.typ.name == "OepnvFahrzeug" {
            Section {
                HStack {
                    DatePicker("Abfahrt am Start", selection: abfahrt(m), displayedComponents: [.hourAndMinute])
                    Button("Jetzt") { abfahrt(m).wrappedValue = .now }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                }
                if let an = ed.ankunftMs(m: m) {
                    LabeledContent("Ankunft Endhalt", value: Date(timeIntervalSince1970: Double(an.int64Value) / 1000).formatted(date: .omitted, time: .shortened))
                }
            } footer: {
                Text("Die Position wird nach typischem Tempo geschätzt (keine Echtzeitdaten). Das Fahrzeug löscht sich nach der Ankunft selbst.")
            }
        } else {
            Section {
                Toggle("Fahrzeuge im Takt einblenden", isOn: Binding(
                    get: { m.takt != nil },
                    set: { an in aendern { ed.mitTakt(m: $0, minuten: an ? KotlinInt(int: 10) : nil, jetztMs: jetztMs) } }
                ))
                if let takt = m.takt?.intValue {
                    Stepper("Alle \(takt) Minuten", value: Binding(
                        get: { takt },
                        set: { neu in aendern { ed.mitTakt(m: $0, minuten: KotlinInt(int: Int32(neu)), jetztMs: jetztMs) } }
                    ), in: 2...60)
                    DatePicker("Eine Abfahrt am Start", selection: abfahrt(m), displayedComponents: [.hourAndMinute])
                }
            } footer: {
                Text("Eingeblendete Fahrzeuge sind nach Takt und typischem Tempo geschätzt (keine Echtzeitdaten). Antippen legt eines als ÖPNV-Fahrzeug an.")
            }
        }
    }

    // MARK: Haltestelle zuordnen

    private func haltZuordnung(_ m: Markierung) -> some View {
        Section {
            if !halteGeladen {
                ProgressView()
            } else if naheHalte.isEmpty {
                Text("Keine bekannte Haltestelle in der Nähe.").foregroundStyle(.secondary)
            }
            ForEach(naheHalte.prefix(8).indices, id: \.self) { i in
                let h = naheHalte[i]
                Button {
                    titel = h.name
                    aendern { ed.mitHalt(m: $0, h: h) }
                } label: {
                    HStack(spacing: 10) {
                        Haltzeichen(groesse: 18)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(h.name)
                            HStack(spacing: 3) {
                                ForEach(h.linien.prefix(8).indices, id: \.self) { j in
                                    Linienschild(name: h.linien[j].ref, mode: h.linien[j].typ, eigene: h.linien[j].farbe)
                                }
                            }
                        }
                        Spacer()
                        Text(Format.shared.entfernung(meter: h.meter)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        if titel == h.name { Image(systemName: "checkmark").foregroundStyle(.tint) }
                    }
                }
                .tint(.primary)
            }
        } header: {
            Text("Echte Haltestelle zuordnen")
        } footer: {
            Text("Übernimmt Name, genaue Lage und Linien der gewählten Haltestelle.")
        }
        .task {
            guard let api = modell.api, let p = bearbeitung.markierung.punkte.first else { halteGeladen = true; return }
            naheHalte = (try? await NaherHalt.companion.laden(api: api, punkt: p, radius: 400)) ?? []
            halteGeladen = true
        }
    }
}

/// Neues Ziel nach dem Platzieren: die Felder, die es auf der Karte benennen.
struct NeuesZielAuswahl: Identifiable {
    let id = UUID()
    let ziel: Ziel
    /// Kennung des neuen Ziels, schon beim Öffnen des Editors vergeben.
    let zielId = Lage.companion.neueId()
}
