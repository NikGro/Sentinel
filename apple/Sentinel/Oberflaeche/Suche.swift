import SentinelKern
import SwiftUI

/// Was die Suche zurückgibt: ein Ort (Anschrift, Kreuzung, Einrichtung) oder ein Objekt der Lage.
enum Suchergebnis {
    case ort(Suchtreffer)
    case objekt(KartenObjekt, GeoPunkt?)
    /// ÖPNV live: alle Fahrzeuge einer Linie im Ausschnitt.
    case linie(String)
    /// ÖPNV live: Haltestelle.
    case halt(HaltTreffer)
    /// Objekt der Lage: wie bisher direkt hinführen (bewegt es sich, folgt die Route).
    case navi(Naviziel)
}

/// Suche wie bisher („Adresse“): eigenes Suchfeld mit Mikrofon, darunter passende Objekte der Lage („In der Lage“,
/// tippen führt hin), dann Anschriften, Örtlichkeiten und Haltestellen. Mit ÖPNV live zusätzlich Linien im Ausschnitt.
struct Suche: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    /// ÖPNV live an: Linien im Ausschnitt mit suchen.
    var live: OepnvLive? = nil
    let waehlen: (Suchergebnis) -> Void
    @State private var text = ""
    @State private var halte: [HaltTreffer] = []
    @State private var orte: [Suchtreffer] = []
    @State private var sucht = false
    @State private var fehler: String?
    @FocusState private var fokus: Bool

    @State private var sprache = Spracheingabe()

    private var ich: GeoPunkt? { modell.standort.aktuell.map { GeoPunkt(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) } }

    var body: some View {
        NavigationStack {
            List { inhalt }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Adresse, Ort oder Kreuzung (A / B)", text: $text)
                        .focused($fokus)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                        // Wie bisher: direkt nur bei genau einem Treffer, sonst bewusst aus der Liste wählen.
                        .onSubmit { if orte.count == 1, let t = orte.first { waehlen(.ort(t)); schliessen() } }
                    if !text.isEmpty, !sprache.hoert {
                        Button("Leeren", systemImage: "xmark.circle.fill") { text = "" }
                            .labelStyle(.iconOnly)
                            .foregroundStyle(.secondary)
                    }
                    // Ziel sprechen, z. B. „Fahr zum Hauptbahnhof“.
                    if sprache.verfuegbar {
                        Button(sprache.hoert ? "Spracheingabe beenden" : "Ziel sprechen", systemImage: sprache.hoert ? "stop.circle.fill" : "mic.fill") {
                            fokus = false
                            sprache.umschalten { text = $0 }
                        }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(sprache.hoert ? Color.red : Color.accentColor)
                        .symbolEffect(.pulse, isActive: sprache.hoert)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(.fill.tertiary, in: .rect(cornerRadius: 12))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .navigationTitle("Adresse")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen") { sprache.stoppen(); schliessen() } }
            }
            .onAppear { fokus = true }
            .onDisappear { sprache.stoppen() }
            .onChange(of: sprache.hoert) { vorher, jetzt in
                // Gesprochenes Ziel wie bisher: Objekt der Lage (A-Position, Kraft, Fahrzeug, Ziel) direkt ansteuern,
                // sonst nur die Adresse suchen.
                guard vorher, !jetzt, !text.isEmpty else { return }
                if let ziel = Sprachziel.shared.objekt(text: text, stand: modell.stand) {
                    waehlen(.navi(ziel))
                    schliessen()
                } else {
                    text = Sprachziel.shared.bereinigt(text: text)
                }
            }
            .task(id: text) {
                // Haltestellen, kurz verzögert während des Tippens; nicht bei Kreuzungen („A / B“).
                halte = []
                guard text.count >= 3, !text.contains("/"), !text.contains("&"), let api = modell.api else { return }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                halte = (try? await OepnvLive.companion.haltestellen(api: api, text: text, nahe: ich)) ?? []
            }
            .task(id: text) {
                orte = []
                fehler = nil
                guard text.trimmingCharacters(in: .whitespaces).count >= 2, let api = modell.api else { return }
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled else { return }
                sucht = true
                defer { sucht = false }
                do { orte = try await api.suche(text: text, nahe: ich) } catch { fehler = error.localizedDescription }
            }
        }
    }

    @ViewBuilder private var inhalt: some View {
        let filter = text.trimmingCharacters(in: .whitespaces)
        // Zuerst Passendes aus der Lage (Kräfte, Ziele, Markierungen), nächstgelegene zuerst, höchstens acht.
        if filter.count >= 2 {
            let eintraege = Objektliste.shared.abschnitte(stand: modell.stand, jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000), ich: ich, filter: filter)
                .filter { !$0.titel.isEmpty }
                .flatMap(\.eintraege)
                .sorted { ($0.meter?.doubleValue ?? .greatestFiniteMagnitude) < ($1.meter?.doubleValue ?? .greatestFiniteMagnitude) }
                .prefix(8)
            if !eintraege.isEmpty {
                Section("In der Lage") {
                    ForEach(Array(eintraege.enumerated()), id: \.offset) { _, e in
                        Button {
                            waehlen(.navi(e.ziel))
                            schliessen()
                        } label: {
                            zeile(e.titel, e.untertitel, symbol: e.symbol.sf, meter: e.meter?.doubleValue, live: e.live)
                        }
                        .tint(.primary)
                    }
                }
            }
        }
        if let f = fehler ?? sprache.fehler {
            Label(f, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
        }
        if sucht {
            HStack {
                ProgressView()
                Text("Suche …")
            }
        }
        let linien = live?.linienTreffer(text: text) ?? []
        if !linien.isEmpty {
            Section("Linien") {
                ForEach(linien, id: \.name) { l in
                    Button {
                        waehlen(.linie(l.name))
                        schliessen()
                    } label: {
                        HStack(spacing: 12) {
                            Linienschild(name: l.name, mode: l.typ, eigene: l.farbe).frame(minWidth: 28)
                            Text("Alle Fahrzeuge der Linie \(l.name)")
                        }
                    }
                    .tint(.primary)
                }
            }
        }
        let anschriften = orte.filter { ["adresse", "strasse", "kreuzung"].contains($0.art) }
        let oertlichkeiten = orte.filter { !["adresse", "strasse", "kreuzung"].contains($0.art) }
        if !anschriften.isEmpty {
            Section("Anschriften") {
                ForEach(anschriften, id: \.id) { t in
                    Button {
                        waehlen(.ort(t))
                        schliessen()
                    } label: {
                        zeile(t.titel, t.untertitel, symbol: t.art == "kreuzung" ? "arrow.triangle.merge" : "magnifyingglass", meter: nil)
                    }
                    .tint(.primary)
                }
            }
        }
        if !oertlichkeiten.isEmpty {
            Section("Örtlichkeiten") {
                ForEach(oertlichkeiten, id: \.id) { t in
                    Button {
                        waehlen(.ort(t))
                        schliessen()
                    } label: {
                        zeile(t.titel, t.untertitel, symbol: "building.2", meter: nil)
                    }
                    .tint(.primary)
                }
            }
        }
        if !halte.isEmpty {
            Section("Haltestellen") {
                ForEach(Array(halte.enumerated()), id: \.offset) { _, h in
                    Button {
                        waehlen(.halt(h))
                        schliessen()
                    } label: {
                        HStack(spacing: 12) {
                            Haltzeichen(groesse: 20).frame(minWidth: 28)
                            Text(h.name)
                            Spacer()
                            if let m = ich.map({ $0.distanz(zu: h.punkt) }) {
                                Text(Format.shared.entfernung(meter: m)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .tint(.primary)
                }
            }
        }
        if text.isEmpty {
            Section {
                Text("Straßen, Hausnummern (vorn oder hinten), Kreuzungen wie „Heegbarg Ecke Wentzelplatz“ oder „Mönckebergstraße / Steinstraße“, Örtlichkeiten und Haltestellen. Kleine Tippfehler in Straßennamen werden verziehen.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Zeile wie bisher: Symbol in Akzentfarbe (28 breit), Titel, Untertitel klein, rechts die Entfernung.
    private func zeile(_ titel: String, _ untertitel: String, symbol: String, meter: Double?, live: Bool = false) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(.tint).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(titel)
                if !untertitel.isEmpty { Text(untertitel).font(.caption).foregroundStyle(.secondary) }
            }
            if live { LiveKennzeichen() }
            Spacer()
            if let meter { Text(Format.shared.entfernung(meter: meter)).font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
        }
    }
}
