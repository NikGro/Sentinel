import SentinelKern
import SwiftUI

// Leisten und Knöpfe über der Lagekarte, in Aufbau, Größe und Wortlaut wie in der früheren iOS-App:
// Suche oben, Knopfspalte rechts, unten Fortbewegung, A-Position und Lageleiste.

/// Maße der Kartenbedienung (überall gleich).
enum Mass {
    static let knopf: CGFloat = 44
    static let rand: CGFloat = 22
    static let abstand: CGFloat = 8
}

extension Color {
    static let aPosition = Color.red
}

/// Runder Glasknopf der Karte; hervorgehoben in der Akzentfarbe.
struct Rundknopf: View {
    let titel: String
    let symbol: String
    var hervorgehoben = false
    let aktion: () -> Void

    var body: some View {
        Button(action: aktion) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(hervorgehoben ? .white : .primary)
                .frame(width: Mass.knopf, height: Mass.knopf)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(hervorgehoben ? .regular.tint(.accentColor).interactive() : .regular.interactive(), in: .circle)
        .accessibilityLabel(titel)
    }
}

/// Obere Leiste: „Suchen oder navigieren“ und daneben „Zu Objekten navigieren“.
struct Suchleiste: View {
    var titel = "Suchen oder navigieren"
    let suchen: () -> Void
    var objekte: (() -> Void)?

    var body: some View {
        HStack(spacing: Mass.abstand) {
            Button(action: suchen) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                    Text(titel).foregroundStyle(.secondary)
                    Spacer()
                }
                .font(.body)
                .padding(.horizontal, 18)
                .frame(height: Mass.knopf)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
            .accessibilityLabel(titel)
            if let objekte {
                Rundknopf(titel: Objektliste.shared.TITEL, symbol: "location.viewfinder", hervorgehoben: true, aktion: objekte)
            }
        }
    }
}

/// Standort und Kompass in einem Knopf: Pfeil in der Mitte (angeheftet gefüllt), darum die Kompassrose.
struct KompassKnopf: View {
    let angeheftet: Bool
    let richtung: Double
    let aktion: () -> Void

    var body: some View {
        Button(action: aktion) {
            ZStack {
                ForEach(0..<12, id: \.self) { i in
                    if i % 3 != 0 {
                        Capsule().fill(.secondary).frame(width: 1.2, height: 3).offset(y: -17)
                            .rotationEffect(.degrees(Double(i) * 30 - richtung))
                    }
                }
                ForEach(Array(["N", "O", "S", "W"].enumerated()), id: \.offset) { i, b in
                    let w = (Double(i) * 90 - richtung) * .pi / 180
                    Text(b)
                        .font(.system(size: 8, weight: .heavy, design: .rounded))
                        .foregroundStyle(b == "N" ? Color.red : Color.secondary)
                        .offset(x: sin(w) * 16, y: -cos(w) * 16)
                }
                Image(systemName: angeheftet ? "location.north.fill" : "location.north")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.primary)
            }
            .frame(width: Mass.knopf, height: Mass.knopf)
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("Auf eigenen Standort anheften")
    }
}

/// Kartenstil, 3D und Verkehrslage in einem Menü.
struct KartenstilKnopf: View {
    @Binding var ebenen: Kartenebenen

    var body: some View {
        Menu {
            Picker("Kartenstil", selection: Binding(get: { ebenen.grundkarte }, set: { ebenen = ebenen.mitGrundkarte(g: $0) })) {
                ForEach(Kartenebenen.companion.grundkarten.indices, id: \.self) { i in
                    let g = Kartenebenen.companion.grundkarten[i]
                    let schluessel = (g.first as String?) ?? ""
                    Label((g.second as String?) ?? "", systemImage: symbol(schluessel)).tag(schluessel)
                }
            }
            .pickerStyle(.inline)
            Section {
                Toggle("3D-Ansicht", systemImage: "view.3d", isOn: Binding(get: { ebenen.dreiD }, set: { ebenen = ebenen.mitDreiD(an: $0) }))
                Toggle("Verkehrslage", systemImage: "car.rear.road.lane", isOn: Binding(get: { ebenen.verkehr }, set: { ebenen = ebenen.mit(schluessel: "verkehr", an: $0) }))
            }
        } label: {
            Image(systemName: symbol(ebenen.grundkarte))
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.primary)
                .frame(width: Mass.knopf, height: Mass.knopf)
                .contentShape(.circle)
        }
        .menuOrder(.fixed)
        .tint(.primary)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("Kartenstil")
    }

    private func symbol(_ g: String) -> String {
        g == Kartenebenen.companion.SATELLIT ? "globe.europe.africa.fill" : (g == Kartenebenen.companion.HYBRID ? "map.fill" : "map")
    }
}

/// Das rote „A“ als Symbol.
struct ASymbol: View {
    var groesse: CGFloat = 24

    var body: some View {
        Text("A")
            .font(.system(size: groesse * 0.6, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: groesse, height: groesse)
            .background(Color.aPosition, in: .circle)
            .accessibilityHidden(true)
    }
}

/// A-Position übernehmen (erster Druck schärft, zweiter übernimmt) und abgeben.
struct AKnopf: View {
    @Environment(AppModell.self) private var modell
    @State private var scharf = false

    var body: some View {
        let haelt = modell.stand.haeltA
        Button {
            if haelt { _ = modell.lage.aFreigeben() } else if scharf { scharf = false; _ = modell.lage.aUebernehmen() } else { scharf = true }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "a.circle.fill").font(.system(size: 22, weight: .semibold))
                Text(haelt ? "abgeben" : (scharf ? "übernehmen?" : "übernehmen"))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(haelt ? Color.aPosition : .white)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: Mass.knopf)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(haelt ? .regular.interactive() : .regular.tint(scharf ? Color.aPosition : .accentColor).interactive(), in: .capsule)
        .sensoryFeedback(.warning, trigger: scharf) { _, an in an }
        .accessibilityLabel(haelt ? "A abgeben" : (scharf ? "A wirklich übernehmen?" : "A übernehmen"))
        .animation(.snappy, value: scharf)
        .onChange(of: haelt) { scharf = false }
        .task(id: scharf) {
            guard scharf else { return }
            try? await Task.sleep(for: .seconds(4))
            scharf = false
        }
    }
}

/// Fortbewegung auf der Karte: zu Fuß sofort, Fahrzeug und ÖPNV öffnen die Auswahl.
struct Fortbewegungswahl: View {
    @Environment(AppModell.self) private var modell
    let waehlen: (Fortbewegung) -> Void

    var body: some View {
        if let ich = modell.stand.ich {
            Picker("Fortbewegung", selection: Binding(get: { ich.data.fortbewegung }, set: { art in
                if art == .fuss { _ = modell.lage.fortbewegungSetzen(art: .fuss, fahrzeugId: nil, oepnv: nil) } else { waehlen(art) }
            })) {
                Image(systemName: "figure.walk").accessibilityLabel("Zu Fuß").tag(Fortbewegung.fuss)
                Image(systemName: "car.fill").accessibilityLabel("Fahrzeug").tag(Fortbewegung.fahrzeug)
                Image(systemName: "tram.fill").accessibilityLabel("ÖPNV").tag(Fortbewegung.oepnv)
            }
            .pickerStyle(.segmented)
            .controlSize(.extraLarge)
            .frame(maxWidth: .infinity)
            .frame(height: Mass.knopf)
            .sensoryFeedback(.selection, trigger: ich.data.fortbewegung)
            // Wie bisher: im Ruhemodus nicht wählbar.
            .disabled(!ich.data.aktiv)
        }
    }
}

/// Runder Knopf „Zur A“ neben dem A-Knopf, wenn jemand anderes die A hält.
struct ZurAKnopf: View {
    @Environment(AppModell.self) private var modell
    let aktion: () -> Void

    var body: some View {
        if let halter = modell.stand.aHalter, !modell.stand.haeltA {
            Button(action: aktion) {
                Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: Mass.knopf, height: Mass.knopf)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel("Zur A-Position von \(halter.data.spitzname) führen")
        }
    }
}

/// Lageleiste: Funkkanal, A mit Fortbewegung, Einsatzname, Verbindung und Zahl der verbundenen Kräfte.
struct Lageleiste: View {
    @Environment(AppModell.self) private var modell
    let aktion: () -> Void

    var body: some View {
        let stand = modell.stand
        let name = stand.aktuelleInstanz?.data.name ?? ""
        let verbunden = modell.verbindungszustand == .verbunden || modell.zugang?.server == Beispiellage.shared.SERVER
        let online = stand.aktiveKraefte.filter { stand.istOnline(fahnderId: $0.id) }.count
        Button(action: aktion) {
            HStack(spacing: 10) {
                Label(stand.einsatz.funkkanal ?? "–", systemImage: "antenna.radiowaves.left.and.right")
                    .font(.caption.weight(.semibold).monospacedDigit())
                Divider().frame(height: 16)
                HStack(spacing: 4) {
                    Text("A").font(.caption.weight(.heavy)).foregroundStyle(Color.aPosition)
                    Text(stand.aHalter.map { stand.beschriftung(f: $0.data) } ?? "frei").font(.caption.weight(.semibold)).lineLimit(1)
                    if let a = stand.aHalter {
                        Image(systemName: a.data.fortbewegung == .fahrzeug ? "car.fill" : (a.data.fortbewegung == .oepnv ? "tram.fill" : "figure.walk"))
                            .font(.caption.weight(.semibold)).foregroundStyle(Color.aPosition)
                    }
                }
                .layoutPriority(1)
                if !name.isEmpty {
                    Divider().frame(height: 16)
                    Text(name).font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    Circle().fill(verbunden ? .green : (modell.verbindungszustand == .verbinde ? .yellow : .red)).frame(width: 8, height: 8)
                    Text(verbunden ? "\(online)" : (modell.verbindungszustand == .verbinde ? "Verbindet" : "Getrennt"))
                        .font(.caption.weight(.semibold).monospacedDigit())
                    if verbunden { Image(systemName: "person.2.fill").font(.caption2) }
                }
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 18)
            .frame(height: Mass.knopf)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Funkkanal \(stand.einsatz.funkkanal ?? "nicht gesetzt"), A-Position \(stand.aHalter.map { "\(stand.beschriftung(f: $0.data)), \(stand.fortbewegungText(f: $0.data))" } ?? "frei")\(name.isEmpty ? "" : ", Einsatz \(name)"), \(verbunden ? "\(online) Kräfte verbunden" : (modell.verbindungszustand == .verbinde ? "Verbindet" : "Getrennt"))")
        .accessibilityHint("Öffnet die Lageübersicht")
    }
}

/// Hinweisleiste beim Setzen eines Orts: was zu tun ist, „Übernehmen“ und Abbrechen.
struct Hinweisleiste<Mehr: View>: View {
    let hinweis: String
    let uebernehmen: (() -> Void)?
    let abbrechen: () -> Void
    @ViewBuilder var mehr: () -> Mehr

    var body: some View {
        HStack(spacing: 12) {
            Label(hinweis, systemImage: "hand.tap.fill")
                .font(.footnote.weight(.semibold))
                .lineLimit(2)
            Spacer(minLength: 0)
            mehr()
            if let uebernehmen {
                Button("Übernehmen", action: uebernehmen)
                    .buttonStyle(.glassProminent)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            Button(action: abbrechen) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Abbrechen")
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .padding(.vertical, 2)
        .frame(minHeight: 48)
        .glassEffect(.regular.tint(.yellow.opacity(0.25)), in: .rect(cornerRadius: 16))
    }
}

/// „Zu Objekten navigieren“: A-Position (und Linie der A) zuerst, dann Kräfte, Ziele, Fahndungsräume und Marker.
struct ObjektlisteAnsicht: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let waehlen: (Naviziel) -> Void
    @State private var filter = ""

    var body: some View {
        let ich = modell.standort.aktuell.map { GeoPunkt(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }
        let abschnitte = Objektliste.shared.abschnitte(stand: modell.stand, jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000), ich: ich, filter: filter)
        NavigationStack {
            List {
                ForEach(abschnitte.indices, id: \.self) { i in
                    let a = abschnitte[i]
                    Section {
                        ForEach(a.eintraege.indices, id: \.self) { j in
                            let e = a.eintraege[j]
                            Button {
                                waehlen(e.ziel)
                                schliessen()
                            } label: { zeile(e, a: a.titel.isEmpty && j == 0) }
                                .tint(.primary)
                        }
                    } header: {
                        if !a.titel.isEmpty { Text(a.titel) }
                    } footer: {
                        if let f = a.fusszeile { Text(f) }
                    }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Objekt filtern", text: $filter).autocorrectionDisabled()
                }
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(.fill.tertiary, in: .rect(cornerRadius: 12))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .navigationTitle(Objektliste.shared.TITEL)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { schliessen() } } }
        }
    }

    @ViewBuilder private func zeile(_ e: Objekteintrag, a: Bool) -> some View {
        HStack(spacing: 12) {
            if a {
                ASymbol(groesse: 44)
            } else if e.ziel is NavizielUeberschlagend {
                // Wie bisher: blauer Kreis mit Pfeil zur Linie
                Image(systemName: "arrow.right.to.line")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Color.accentColor, in: .circle)
            } else {
                Image(systemName: e.symbol.sf).foregroundStyle(.tint).frame(width: 28)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(e.titel).font(a || e.ziel is NavizielUeberschlagend ? .headline : .body)
                    if e.live, a { LiveKennzeichen() }
                }
                if !e.untertitel.isEmpty { Text(e.untertitel).font(.caption).foregroundStyle(.secondary) }
            }
            // Wie bisher: „live“ direkt hinter Titel und Untertitel (bei der A am Titel).
            if e.live, !a { LiveKennzeichen() }
            Spacer()
            if let m = e.meter { Text(Format.shared.entfernung(meter: m.doubleValue)).font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
        }
    }
}

/// „Fahrzeug wählen“: Fahrzeuge im Einsatz mit Besatzung oder ein anderes Fahrzeug.
struct FahrzeugWaehlen: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        let stand = modell.stand
        let ich = stand.ich?.data
        NavigationStack {
            List {
                Section("Fahrzeuge im Einsatz") {
                    let liste = Kraefteansicht.shared.waehlbareFahrzeuge(stand: stand)
                    if liste.isEmpty {
                        Text("Kein Fahrzeug aus der Liste aktiv. Fahrzeuge werden unter Kräfte angelegt und für den Einsatz eingeschaltet.").foregroundStyle(.secondary)
                    }
                    ForEach(liste, id: \.id) { v in
                        let besatzung = stand.insassen(fahrzeugId: v.id).map(\.data.spitzname)
                        zeile(v.data.funkrufname, besatzung.isEmpty ? "Frei" : "Besetzt: \(besatzung.joined(separator: ", "))",
                              gewaehlt: ich?.fortbewegung == .fahrzeug && ich?.fahrzeugId == v.id) { setzen(v.id) }
                    }
                }
                Section("Sonstiges") {
                    zeile("Anderes Fahrzeug", "Nicht in der Liste, z. B. Privat- oder Mietwagen",
                          gewaehlt: ich?.fortbewegung == .fahrzeug && ich?.fahrzeugId == nil) { setzen(nil) }
                }
            }
            .navigationTitle("Fahrzeug wählen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { schliessen() } } }
        }
    }

    private func setzen(_ id: String?) {
        _ = modell.lage.fortbewegungSetzen(art: .fahrzeug, fahrzeugId: id, oepnv: nil)
        schliessen()
    }

    private func zeile(_ titel: String, _ text: String, gewaehlt: Bool, aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(titel).font(.headline)
                    Text(text).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if gewaehlt { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
        }
        .tint(.primary)
    }
}

/// „Kartenebenen“: was diese Karte zeigt (nur auf diesem Gerät). Kartenstil, 3D und Verkehr stehen im Kartenstil-Menü.
struct KartenebenenAnsicht: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    @Binding var ebenen: Kartenebenen
    @State private var leerenFragen = false

    private func schalter(_ schluessel: String) -> Binding<Bool> {
        Binding(get: { ebenen.an(schluessel: schluessel) }, set: { ebenen = ebenen.mit(schluessel: schluessel, an: $0) })
    }

    var body: some View {
        let stand = modell.stand
        let lageObjekte = Kartenebenen.companion.lageObjekte(stand: stand)
        NavigationStack {
            List {
                Section("Ziele") {
                    ForEach(Kartenebenen.companion.zielarten.indices, id: \.self) { i in
                        let eintrag = Kartenebenen.companion.zielarten[i]
                        if let art = eintrag.first {
                            Toggle(isOn: Binding(get: { ebenen.zielartAn(art: art) }, set: { ebenen = ebenen.mitZielart(art: art, an: $0) })) {
                                Label((eintrag.second as String?) ?? "", systemImage: art == .person ? "person.fill" : (art == .fahrzeug ? "car.fill" : "house.fill"))
                            }
                        }
                    }
                    ForEach(stand.zielgruppenSortiert, id: \.id) { g in
                        Toggle(isOn: Binding(get: { ebenen.gruppeAn(id: g.id) }, set: { ebenen = ebenen.mitGruppe(id: g.id, an: $0) })) {
                            Label { Text(g.data.name) } icon: { Circle().fill(Color(hex: g.data.farbe)).frame(width: 10, height: 10) }
                        }
                    }
                }
                // Wie bisher nur, wenn es einen Fahndungsraum gibt.
                if Kartenebenen.companion.hatFahndungsraum(stand: stand, jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000)) {
                    Section {
                        Toggle(isOn: schalter("wegZeitFuss")) { Label("Zu Fuß", systemImage: "figure.walk") }.tint(.green)
                        Toggle(isOn: schalter("wegZeitKfz")) { Label("Kfz", systemImage: "car.fill") }.tint(.red)
                        Toggle(isOn: schalter("wegZeitOepnv")) { Label("ÖPNV", systemImage: "tram.fill") }.tint(.blue)
                    } header: {
                        Text("Fahndungsraum")
                    } footer: {
                        Text("Wie weit die Zielperson seit der letzten Sichtung gekommen sein kann, je Fortbewegungsart.")
                    }
                }
                Section {
                    let liste = Kartenebenen.companion.ebenenliste(stand: stand)
                    ForEach(liste, id: \.id) { e in
                        Toggle(isOn: Binding(get: { ebenen.ebeneAn(id: e.id) }, set: { ebenen = ebenen.mitEbene(id: e.id, an: $0) })) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(e.name)
                                    Text(e.untertitel).font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: { Image(systemName: e.symbol) }
                        }
                    }
                    Toggle(isOn: schalter("oepnvLive")) { Label("ÖPNV live", systemImage: "tram.circle") }
                    Toggle(isOn: schalter("bestreifung")) { Label("Bestreifung", systemImage: "figure.walk.motion") }
                } header: {
                    Text("Ebenen")
                } footer: {
                    Text("Hier bestimmen Sie nur, was Ihre Karte anzeigt. Pakete laden und Argus-Prognosen importieren: Mehr, Ebenen und Pakete.")
                }
                Section {
                    Button("Lage-Ebene leeren", systemImage: "trash", role: .destructive) { leerenFragen = true }
                        .disabled(lageObjekte == 0)
                } footer: {
                    Text("Entfernt alle Markierungen der Ebene „Lage“ für alle. Dauerhafte Orte, Pakete und Ziele bleiben.")
                }
            }
            .alert("Lage-Ebene für alle leeren?", isPresented: $leerenFragen) {
                Button("Abbrechen", role: .cancel) {}
                Button("Leeren", role: .destructive) { _ = modell.lage.lageLeeren() }
            } message: {
                Text("\(lageObjekte) Markierungen werden gelöscht. Das lässt sich nicht rückgängig machen.")
            }
            .navigationTitle("Kartenebenen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { schliessen() } } }
        }
    }
}
