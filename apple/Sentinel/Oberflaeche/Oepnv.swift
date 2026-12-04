import SentinelKern
import SwiftUI

private func uhrzeit(_ ms: Int64) -> String {
    Date(timeIntervalSince1970: Double(ms) / 1000).formatted(date: .omitted, time: .shortened)
}

/// Liniennummer im Schild (Farbe nach Art bzw. Linie, wie auf der Karte).
struct Linienschild: View {
    let name: String
    let mode: String
    var eigene: String?

    var body: some View {
        let hex = Linienart.shared.farbe(typ: Linienart.shared.typ(mode: mode), ref: name, eigene: eigene)
        Text(name)
            .font(.caption.weight(.bold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(hex == "#FFDD00" ? .black : .white)
            .background(Color(hex: hex), in: .rect(cornerRadius: 6))
    }
}

/// Fahrtverlauf eines ÖPNV-Fahrzeugs und Übernehmen in die Lage (gleich aufgebaut wie auf Android). Von der
/// ÖPNV-Karte aus bestimmt der Zweck die Aktion (übernehmen, selbst einsteigen, Zielperson einsteigen lassen);
/// ohne Zweck (Details auf der Lagekarte) gibt es alle drei.
struct FahrtAnsicht: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let tripId: String
    var zweck: (any OepnvZweck)? = nil
    var fertig: () -> Void = {}
    @State private var fahrt: Fahrt?
    @State private var laedt = true
    /// Teile, die auf die Lagekarte kommen (wie früher: Fahrzeug, Strecke, Haltestellen).
    @State private var teile: Set<String> = ["fahrzeug"]

    private var jetzt: Int64 { Int64(Date.now.timeIntervalSince1970 * 1000) }

    private func erledigt() {
        schliessen()
        fertig()
    }

    private func uebernehmen(_ f: Fahrt) {
        if let m = OepnvLive.companion.alsStrecke(f: f, fahrzeug: teile.contains("fahrzeug"), strecke: teile.contains("strecke"), halte: teile.contains("halte"), jetztMs: jetzt) {
            _ = modell.lage.markierungSichern(m: m, id: Lage.companion.neueId())
        }
        erledigt()
    }

    private func selbstEinsteigen(_ f: Fahrt) {
        if teile.contains("strecke") || teile.contains("halte") {
            if let m = OepnvLive.companion.alsStrecke(f: f, fahrzeug: true, strecke: teile.contains("strecke"), halte: teile.contains("halte"), jetztMs: jetzt) {
                _ = modell.lage.markierungSichern(m: m, id: Lage.companion.neueId())
            }
        }
        _ = modell.lage.fortbewegungSetzen(art: .oepnv, fahrzeugId: nil, oepnv: Einsteigen.shared.eigeneFahrt(f: f))
        erledigt()
    }

    private func zielEinsteigen(_ f: Fahrt, _ zielId: String) {
        _ = Einsteigen.shared.zielEinsteigen(lage: modell.lage, stand: modell.stand, f: f, zielId: zielId,
                                             strecke: teile.contains("strecke"), halte: teile.contains("halte"), jetztMs: jetzt)
        erledigt()
    }

    /// Pillen wie in der früheren App (mehrere wählbar).
    private var teilwahl: some View {
        HStack(spacing: 8) {
            ForEach(OepnvZweckCompanion.shared.teile, id: \.self) { t in
                let k = (t.first as? String) ?? ""
                let an = teile.contains(k)
                Button {
                    if an { teile.remove(k) } else { teile.insert(k) }
                } label: {
                    Text((t.second as? String) ?? "").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .padding(.vertical, 8)
                .foregroundStyle(an ? Color.white : Color.primary)
                .background(an ? Color.accentColor : Color.secondary.opacity(0.15), in: .capsule)
                .accessibilityAddTraits(an ? .isSelected : [])
            }
        }
    }

    private func hauptknopf(_ titel: String, _ symbol: String, _ aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            Label(titel, systemImage: symbol).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
    }

    @ViewBuilder private func aktionen(_ f: Fahrt) -> some View {
        teilwahl
        if zweck is OepnvZweckEinsteigen {
            hauptknopf("Einsteigen", "tram.fill") { selbstEinsteigen(f) }
        } else if let z = zweck as? OepnvZweckZielperson {
            hauptknopf("Einsteigen lassen", "tram.fill") { zielEinsteigen(f, z.zielId) }
        } else {
            hauptknopf("Übernehmen", "checkmark") { uebernehmen(f) }
                .disabled(teile.isEmpty)
            if zweck == nil {
                // Von den Details aus: auch einsteigen (selbst oder Zielperson)
                Button("Selbst einsteigen", systemImage: "figure.walk.arrival") { selbstEinsteigen(f) }
                let personen = Einsteigen.shared.personen(stand: modell.stand)
                if !personen.isEmpty {
                    Menu {
                        ForEach(personen, id: \.id) { z in
                            Button(z.data.anzeigename) { zielEinsteigen(f, z.id) }
                        }
                    } label: { Label("Zielperson einsteigen lassen", systemImage: "person.fill.badge.plus") }
                }
            }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if laedt {
                    ProgressView()
                } else if let f = fahrt {
                    List {
                        Section {
                            HStack(spacing: 10) {
                                Linienschild(name: f.name, mode: f.mode, eigene: f.color)
                                Text(f.headsign.isEmpty ? Linienart.shared.titel(typ: Linienart.shared.typ(mode: f.mode), ref: f.name) : f.headsign).font(.headline)
                            }
                            Text(f.realTime ? "Mit Echtzeit" : "Nach Fahrplan").foregroundStyle(.secondary)
                        }
                        Section {
                            aktionen(f)
                        }
                        Section("Halte") {
                            let jetzt = Int64(Date.now.timeIntervalSince1970 * 1000)
                            ForEach(f.stops.indices, id: \.self) { i in
                                let h = f.stops[i]
                                let zeit = h.dep?.int64Value ?? h.arr?.int64Value
                                let vorbei = zeit.map { $0 < jetzt } ?? false
                                HStack(spacing: 12) {
                                    Text(zeit.map(uhrzeit) ?? "–").monospacedDigit().frame(width: 52, alignment: .leading)
                                    Text(h.name)
                                }
                                .foregroundStyle(vorbei ? .secondary : .primary)
                            }
                        }
                    }
                } else {
                    ContentUnavailableView("Fahrt nicht verfügbar", systemImage: "tram", description: Text("Die Fahrt konnte nicht geladen werden."))
                }
            }
            .navigationTitle("Fahrt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { schliessen() } } }
        }
        .task(id: tripId) {
            if let api = modell.api { fahrt = try? await OepnvLive.companion.fahrt(api: api, tripId: tripId) }
            laedt = false
        }
    }
}

/// Abfahrten einer Haltestelle; Antippen zeigt den Fahrtverlauf. Die Haltestelle selbst lässt sich übernehmen.
struct AbfahrtenAnsicht: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let halt: LiveHalt
    var fertig: () -> Void = {}
    let fahrtWaehlen: (String) -> Void
    @State private var abfahrten: [Abfahrt]?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("Haltestelle übernehmen", systemImage: "plus") {
                        _ = modell.lage.markierungSichern(m: OepnvLive.companion.alsHaltestelle(h: halt), id: Lage.companion.neueId())
                        schliessen()
                        fertig()
                    }
                }
                Section("Abfahrten") {
                    if let liste = abfahrten {
                        if liste.isEmpty { Text("Keine Abfahrten in nächster Zeit.").foregroundStyle(.secondary) }
                        ForEach(liste.indices, id: \.self) { i in
                            let a = liste[i]
                            let minuten = max(0, (a.time - Int64(Date.now.timeIntervalSince1970 * 1000)) / 60_000)
                            Button { fahrtWaehlen(a.tripId) } label: {
                                HStack(spacing: 10) {
                                    Linienschild(name: a.name, mode: a.mode, eigene: a.color)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(a.headsign).foregroundStyle(Color.primary)
                                        Text("\(uhrzeit(a.time)) · \(Linienart.shared.verspaetung(delaySekunden: KotlinInt(int: Int32((a.time - a.scheduled) / 1000)), echtzeit: a.realTime))")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(minuten == 0 ? "jetzt" : "\(minuten) Min.").font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                                }
                            }
                        }
                    } else {
                        ProgressView()
                    }
                }
            }
            .navigationTitle(halt.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { schliessen() } } }
        }
        .task(id: halt.stopId) {
            if let api = modell.api { abfahrten = (try? await OepnvLive.companion.abfahrten(api: api, stopId: halt.stopId)) ?? [] }
        }
    }
}
