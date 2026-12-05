import SentinelKern
import PhotosUI
import SwiftUI

/// Kräfte-Tab: Kräfte, eigenes Fahrzeug, Fahrzeuge der Lage (gleich aufgebaut wie auf Android).
struct Kraefteliste: View {
    @Environment(AppModell.self) private var modell
    let aufKarte: (KartenObjekt) -> Void
    var hinfuehren: (KartenObjekt) -> Void = { _ in }
    @State private var suche = ""
    @State private var pfad = NavigationPath()
    @State private var bearbeitung: FahrzeugBearbeitung?

    var body: some View {
        let stand = modell.stand
        let kraefte = Kraeftesuche.shared.kraefte(stand: stand, suche: suche)
        let fahrzeuge = Kraeftesuche.shared.fahrzeuge(stand: stand, suche: suche)
        NavigationStack(path: $pfad) {
            List {
                Section {
                    if kraefte.isEmpty { Text(Kraefteansicht.shared.fahnderLeer(suche: suche)).foregroundStyle(.secondary) }
                    ForEach(kraefte, id: \.id) { f in
                        NavigationLink(value: f.id) {
                            KraftZeile(f: f)
                        }
                        .accessibilityIdentifier("Kraft \(f.data.spitzname)")
                    }
                } header: {
                    Text("Fahnder")
                } footer: {
                    Text("Jeder Fahnder legt sich beim ersten Start selbst an und schaltet unter Mehr den Ruhemodus.")
                }

                Section {
                    if fahrzeuge.isEmpty, let leer = Kraefteansicht.shared.fahrzeugeLeer(suche: suche) { Text(leer).foregroundStyle(.secondary) }
                    ForEach(fahrzeuge, id: \.id) { v in
                        HStack(spacing: 12) {
                            // Wie bisher: Zeile öffnet das Fahrzeug, rechts nur der Einsatzschalter (kein Pfeil).
                            Button { pfad.append(FahrzeugWahl(id: v.id)) } label: {
                                HStack {
                                    FahrzeugZeile(v: v)
                                    Spacer(minLength: 0)
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(.borderless)
                            .tint(.primary)
                            Toggle("Im Einsatz", isOn: Binding(get: { stand.imEinsatz(fahrzeug: v) }, set: { _ = modell.lage.fahrzeugImEinsatz(fahrzeugId: v.id, aktiv: $0) }))
                                .labelsHidden()
                                .accessibilityLabel("\(v.data.funkrufname) im Einsatz")
                        }
                        .accessibilityIdentifier("Fahrzeug \(v.data.funkrufname)")
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button("Löschen", systemImage: "trash", role: .destructive) { _ = modell.lage.loeschen(art: .fahrzeug, id: v.id) }
                        }
                    }
                } header: {
                    Text("Fahrzeuge")
                } footer: {
                    Text("Fahrzeuge bleiben dauerhaft angelegt; mit dem Schalter kommen sie in den heutigen Einsatz. Steigt der letzte Insasse aus, bleibt das Fahrzeug an Ort und Stelle.")
                }
            }
            .tabkopf(Tabkopf(titel: "Kräfte", suche: $suche, hinweis: "Spitzname, Funkrufname, Kennzeichen") {
                Button("Fahrzeug anlegen", systemImage: "plus") { bearbeitung = FahrzeugBearbeitung(id: Lage.companion.neueId(), neu: true) }
            })
            .navigationDestination(for: FahrzeugWahl.self) { w in
                FahrzeugDetail(id: w.id) { hinfuehren(KartenObjekt(art: .fahrzeug, id: w.id)) }
            }
            .sheet(item: $bearbeitung) { b in FahrzeugEditor(bearbeitung: b) }
            .navigationTitle("Kräfte")
            .navigationDestination(for: String.self) { id in
                Kraftansicht(id: id) { aufKarte(KartenObjekt(art: .kraft, id: id)) }
            }
        }
    }
}

/// Kraftansicht: Kurzinfo aus dem Kern, Anrufen, auf der Karte zeigen.
private struct Kraftansicht: View {
    @Environment(AppModell.self) private var modell
    let id: String
    let aufKarte: () -> Void

    var body: some View {
        let ich = modell.standort.aktuell.map { GeoPunkt(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }
        if let info = Kurzinfo.companion.fuer(stand: modell.stand, objekt: KartenObjekt(art: .kraft, id: id), jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000), ich: ich) {
            // Gleicher Inhalt wie die Kurzübersicht auf der Karte (wie bisher).
            List {
                KurzInhalt(objekt: KartenObjekt(art: .kraft, id: id), info: info, knoepfe: info.aktionen.filter { $0.name == "Anrufen" }, fahrzeugLink: true) { _, i in
                    if let t = i.telefon, let url = URL(string: "tel:\(t.filter { !$0.isWhitespace })") { UIApplication.shared.open(url) }
                }
            }
            .listSectionSpacing(.compact)
            .navigationTitle(info.titel)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct FahrzeugWahl: Hashable { let id: String }

/// Zeile eines Fahnders wie bisher: Bild 44 (grün im Dienst und verbunden), Spitzname mit A-Kapsel und „Sie“, darunter
/// „Name, Dienststelle“ und die Fortbewegung bzw. „Ruhemodus“; im Ruhemodus blasser.
struct KraftZeile: View {
    @Environment(AppModell.self) private var modell
    let f: Versioniert<Fahnder>

    var body: some View {
        let stand = modell.stand
        HStack(spacing: 12) {
            Kraftbild(spitzname: f.data.spitzname, foto: f.data.fotoBlob, farbe: f.data.aktiv && stand.istOnline(fahnderId: f.id) ? .green : .gray)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(f.data.spitzname).font(.headline)
                    if stand.einsatz.a?.memberId == f.id {
                        Text("A")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .background(Color.aPosition, in: .capsule)
                    }
                    if f.id == stand.ichId { Text("Sie").font(.caption).foregroundStyle(.secondary) }
                }
                Text(Kraefteansicht.shared.nameZeile(f: f.data))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Label(Kraefteansicht.shared.unterwegsZeile(stand: stand, f: f.data), systemImage: Self.symbol(f.data))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .opacity(f.data.aktiv ? 1 : 0.6)
    }

    static func symbol(_ f: Fahnder) -> String {
        if !f.aktiv { return "moon.zzz.fill" }
        switch f.fortbewegung {
        case .fahrzeug: return "car.fill"
        case .oepnv: return "tram.fill"
        default: return "figure.walk"
        }
    }
}

/// Zeile eines Fahrzeugs wie bisher: Bild 44 (sonst Auto in der Kräftefarbe), Funkrufname, Besatzung; nicht im
/// Einsatz blasser.
struct FahrzeugZeile: View {
    @Environment(AppModell.self) private var modell
    let v: Versioniert<Fahrzeug>

    var body: some View {
        let stand = modell.stand
        let kraefte = Color(hex: Farben.shared.KRAEFTE)
        HStack(spacing: 12) {
            Group {
                if let foto = v.data.fotoBlob {
                    ServerBild(blobId: foto)
                } else {
                    Image(systemName: "car.fill").foregroundStyle(kraefte)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(kraefte.opacity(0.2))
                }
            }
            .frame(width: 44, height: 44)
            .clipShape(.rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(v.data.funkrufname).font(.headline).foregroundStyle(Color.primary)
                Text(Kraefteansicht.shared.fahrzeugStatus(stand: stand, v: v)).font(.caption).foregroundStyle(.secondary)
            }
        }
        .opacity(stand.imEinsatz(fahrzeug: v) ? 1 : 0.55)
    }
}

/// Fahrzeug bearbeiten oder neu anlegen (Blatt).
struct FahrzeugBearbeitung: Identifiable {
    let id: String
    let neu: Bool
}

/// Fahrzeug wie bisher: Hinführen, Bild, Einsatzschalter, Abschnitte „Fahrzeug“ und „Standort“ (aus dem Kern);
/// „Bearbeiten“ öffnet den Editor als Blatt.
struct FahrzeugDetail: View {
    @Environment(AppModell.self) private var modell
    let id: String
    let hinfuehren: () -> Void
    @State private var bearbeitung: FahrzeugBearbeitung?

    var body: some View {
        let stand = modell.stand
        let objekt = KartenObjekt(art: .fahrzeug, id: id)
        if let v = stand.fahrzeuge[id], let info = Kurzinfo.companion.fuer(stand: stand, objekt: objekt, jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000), ich: nil) {
            List {
                if stand.ortung(fahrzeug: v) != nil {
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
                KurzInhalt(objekt: objekt, info: info, knoepfe: [], aktion: { _, _ in })
            }
            .navigationTitle(v.data.funkrufname)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Bearbeiten") { bearbeitung = FahrzeugBearbeitung(id: id, neu: false) }
                }
            }
            .sheet(item: $bearbeitung) { b in FahrzeugEditor(bearbeitung: b) }
        } else {
            ContentUnavailableView("Fahrzeug wurde entfernt", systemImage: "car")
        }
    }
}

/// Fahrzeug anlegen bzw. bearbeiten wie bisher: Funkrufname, Kennzeichen, Beschreibung, Fahrzeugbild, Einsatz und
/// GPS-Tracker; Regeln (Format des Funkrufnamens, Sichern) aus dem Kern, gleich wie auf Android.
struct FahrzeugEditor: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let bearbeitung: FahrzeugBearbeitung
    @State private var funkrufname = ""
    @State private var kennzeichen = ""
    @State private var beschreibung = ""
    @State private var foto: String?
    @State private var trackerId: String?
    @State private var imEinsatz = true
    @State private var geladen = false
    @State private var loeschen = false

    var body: some View {
        let stand = modell.stand
        let entwurf = entwurf(stand)
        NavigationStack {
            Form {
                Section {
                    TextField("Funkrufname, z. B. P 35/24", text: $funkrufname)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .leerbar($funkrufname)
                    TextField("Kennzeichen", text: $kennzeichen)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .leerbar($kennzeichen)
                    TextField("Beschreibung, z. B. Golf grau, Dachbox", text: $beschreibung, axis: .vertical)
                        .lineLimit(1...4)
                        .leerbar($beschreibung)
                    Fotofeld(titel: "Fahrzeugbild", blobId: $foto)
                } footer: {
                    if let h = Fahrzeugeditor.shared.formatHinweis(v: entwurf) { Text(h) }
                }
                Section {
                    Toggle("Im heutigen Einsatz", isOn: $imEinsatz)
                    Picker("GPS-Tracker", selection: $trackerId) {
                        Text("Keiner").tag(String?.none)
                        ForEach(stand.tracker.values.sorted { $0.data.name < $1.data.name }, id: \.id) { t in
                            Text(Trackeranzeige.shared.titel(t: t.data)).tag(String?.some(t.id))
                        }
                    }
                } footer: {
                    Text("Mit Tracker meldet das Fahrzeug seinen Standort selbst, auch wenn niemand eingetragen ist.")
                }
                if !bearbeitung.neu {
                    Section {
                        Button("Fahrzeug löschen", systemImage: "trash", role: .destructive) { loeschen = true }
                    }
                }
            }
            .navigationTitle(bearbeitung.neu ? "Neues Fahrzeug" : "Fahrzeug bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { sichern(entwurf, stand) }
                        .disabled(Fahrzeugeditor.shared.fehlt(v: entwurf) != nil)
                        .accessibilityIdentifier("Sichern")
                }
            }
            .alert("Fahrzeug für alle löschen?", isPresented: $loeschen) {
                Button("Abbrechen", role: .cancel) {}
                Button("Löschen", role: .destructive) {
                    _ = modell.lage.loeschen(art: .fahrzeug, id: bearbeitung.id)
                    schliessen()
                }
            }
            .onAppear {
                guard !geladen else { return }
                geladen = true
                if let v = stand.fahrzeuge[bearbeitung.id] {
                    funkrufname = v.data.funkrufname
                    kennzeichen = v.data.kennzeichen
                    beschreibung = Fahrzeugeditor.shared.beschreibung(v: v.data)
                    foto = v.data.fotoBlob
                    trackerId = v.data.trackerId
                    imEinsatz = stand.imEinsatz(fahrzeug: v)
                }
            }
        }
    }

    private func entwurf(_ stand: LageStand) -> Fahrzeug {
        var v = stand.fahrzeuge[bearbeitung.id]?.data ?? Fahrzeugeditor.shared.neu()
        v = Fahrzeugeditor.shared.mitFunkrufname(v: v, text: funkrufname)
        v = Fahrzeugeditor.shared.mitKennzeichen(v: v, text: kennzeichen)
        v = Fahrzeugeditor.shared.mitBeschreibung(v: v, text: beschreibung)
        v = Fahrzeugeditor.shared.mitFoto(v: v, blobId: foto)
        return Fahrzeugeditor.shared.mitTracker(v: v, trackerId: trackerId)
    }

    private func sichern(_ v: Fahrzeug, _ stand: LageStand) {
        guard modell.lage.setzen(art: .fahrzeug, id: bearbeitung.id, daten: Fahrzeugeditor.shared.fertig(v: v)) else { return }
        let vorher = stand.fahrzeuge[bearbeitung.id].map { stand.imEinsatz(fahrzeug: $0) } ?? false
        if imEinsatz != vorher || bearbeitung.neu { _ = modell.lage.fahrzeugImEinsatz(fahrzeugId: bearbeitung.id, aktiv: imEinsatz) }
        schliessen()
    }
}
