import SentinelKern
import SwiftUI

private func uhrzeit(_ ms: Int64) -> String {
    Date(timeIntervalSince1970: Double(ms) / 1000).formatted(date: .omitted, time: .shortened)
}

/// Liniennummer im Schild wie bisher (LineBadge): S-Bahn rund, sonst eckig wie auf den HVV-Plänen; Farbe nach Linie
/// bzw. Verkehrsmittel, helle Farben mit schwarzer Schrift. `groesse` ist die Schriftgröße (9 klein, 15 in Listen).
struct Linienschild: View {
    let name: String
    let mode: String
    var eigene: String?
    var groesse: CGFloat = 9

    var body: some View {
        let typ = Linienart.shared.typ(mode: mode)
        let hex = Linienart.shared.farbe(typ: typ, ref: name, eigene: eigene)
        let s = groesse / 9
        let form = RoundedRectangle(cornerRadius: (Linienart.shared.art(typ: typ, ref: name) == "s" ? 7 : 1.5) * s)
        Text(name)
            .font(.system(size: groesse, weight: .heavy))
            .foregroundStyle(Linienart.shared.hell(hex: hex) ? Color.black : Color.white)
            .lineLimit(1)
            .padding(.horizontal, 4 * s)
            .frame(minWidth: 18 * s, minHeight: 14 * s)
            .background(Color(hex: hex), in: form)
            .accessibilityLabel(Linienart.shared.titel(typ: typ, ref: name))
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

    private var aktion: Fahrtaktionen { Fahrtaktionen(modell: modell, teile: teile) }
    private func uebernehmen(_ f: Fahrt) { aktion.uebernehmen(f); erledigt() }
    private func selbstEinsteigen(_ f: Fahrt) { aktion.selbstEinsteigen(f); erledigt() }
    private func zielEinsteigen(_ f: Fahrt, _ zielId: String) { aktion.zielEinsteigen(f, zielId); erledigt() }

    private var teilwahl: some View { Teilwahl(teile: $teile) }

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
            hauptknopf("Einsteigen", "tram.fill") { zielEinsteigen(f, z.zielId) }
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
                                Linienschild(name: f.name, mode: f.mode, eigene: f.color, groesse: 15)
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

/// Übernehmen bzw. Einsteigen mit einer Fahrt (gleich für Fahrtansicht und Karte der ÖPNV-Karte).
@MainActor
struct Fahrtaktionen {
    let modell: AppModell
    let teile: Set<String>
    private var jetzt: Int64 { Int64(Date.now.timeIntervalSince1970 * 1000) }

    func uebernehmen(_ f: Fahrt) {
        if let m = OepnvLive.companion.alsStrecke(f: f, fahrzeug: teile.contains("fahrzeug"), strecke: teile.contains("strecke"), halte: teile.contains("halte"), jetztMs: jetzt) {
            _ = modell.lage.markierungSichern(m: m, id: Lage.companion.neueId())
        }
    }

    func selbstEinsteigen(_ f: Fahrt) {
        if teile.contains("strecke") || teile.contains("halte") {
            if let m = OepnvLive.companion.alsStrecke(f: f, fahrzeug: true, strecke: teile.contains("strecke"), halte: teile.contains("halte"), jetztMs: jetzt) {
                _ = modell.lage.markierungSichern(m: m, id: Lage.companion.neueId())
            }
        }
        _ = modell.lage.fortbewegungSetzen(art: .oepnv, fahrzeugId: nil, oepnv: Einsteigen.shared.eigeneFahrt(f: f))
    }

    func zielEinsteigen(_ f: Fahrt, _ zielId: String) {
        _ = Einsteigen.shared.zielEinsteigen(lage: modell.lage, stand: modell.stand, f: f, zielId: zielId,
                                             strecke: teile.contains("strecke"), halte: teile.contains("halte"), jetztMs: jetzt)
    }
}

/// Was auf die Lagekarte kommt, als Pillen wie bisher (PillPicker): gewählte Teile als Kapseln mit Symbol und
/// Kreuz, die übrigen über das Plus; `minimum` Teile bleiben immer an.
struct Teilwahl: View {
    @Binding var teile: Set<String>
    var minimum = 0

    static func symbol(_ k: String) -> String {
        switch k {
        case "fahrzeug": "bus.fill"
        case "strecke": "point.bottomleft.forward.to.point.topright.scurvepath"
        default: "h.circle.fill"
        }
    }

    var body: some View {
        let alle = OepnvZweckCompanion.shared.teile.map { ((($0.first as? String) ?? ""), (($0.second as? String) ?? "")) }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(alle.filter { teile.contains($0.0) }, id: \.0) { e in
                    let k = e.0, titel = e.1
                    HStack(spacing: 5) {
                        Image(systemName: Self.symbol(k))
                        Text(titel).lineLimit(1)
                        if teile.count > minimum {
                            Button { teile.remove(k) } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(titel) entfernen")
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .glassEffect(.regular, in: .capsule)
                }
                let fehlen = alle.filter { !teile.contains($0.0) }
                if !fehlen.isEmpty {
                    Menu {
                        ForEach(fehlen, id: \.0) { e in
                            Button(e.1, systemImage: Self.symbol(e.0)) { teile.insert(e.0) }
                        }
                    } label: {
                        Group {
                            if teile.isEmpty { Label("Hinzufügen", systemImage: "plus") } else { Image(systemName: "plus") }
                        }
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 10)
                        .frame(minWidth: 32, minHeight: 30)
                        .contentShape(.capsule)
                    }
                    .glassEffect(.regular.interactive(), in: .capsule)
                }
            }
        }
    }
}

/// Suchfeld der ÖPNV-Karte wie bisher direkt auf der Karte: Linien im Ausschnitt („Alle Fahrzeuge der Linie 4“) und
/// Haltestellen; Zurücksetzen hebt auch den Linienfilter auf.
struct OepnvSuchfeld: View {
    @Environment(AppModell.self) private var modell
    let live: OepnvLive
    /// Zählt bei neuen Live-Daten hoch (die Linien kommen aus dem Ausschnitt).
    let stand: Int
    let filter: String?
    let nahe: () -> GeoPunkt?
    let linie: (String) -> Void
    let halt: (GeoPunkt) -> Void
    let zuruecksetzen: () -> Void
    @State private var text = ""
    @State private var halte: [HaltTreffer] = []
    @FocusState private var sucht: Bool

    var body: some View {
        let _ = stand
        let linien = live.linienTreffer(text: text)
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Linie oder Haltestelle, z. B. 4, U3, S1, Hauptbahnhof", text: $text)
                    .focused($sucht)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                if filter != nil || !text.isEmpty {
                    Button("Zurücksetzen", systemImage: "xmark.circle.fill") {
                        text = ""
                        zuruecksetzen()
                    }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
                }
            }
            .font(.body)
            .padding(.horizontal, 18)
            .frame(height: Mass.knopf)
            .glassEffect(.regular.interactive(), in: .capsule)

            if sucht, !(linien.isEmpty && halte.isEmpty) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(linien, id: \.name) { l in
                            Button {
                                text = l.name
                                sucht = false
                                linie(l.name)
                            } label: {
                                HStack(spacing: 10) {
                                    Linienschild(name: l.name, mode: l.typ, eigene: l.farbe)
                                    Text("Alle Fahrzeuge der Linie \(l.name)")
                                    Spacer()
                                }
                                .padding(.vertical, 8)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                        ForEach(halte.indices, id: \.self) { i in
                            let h = halte[i]
                            Button {
                                sucht = false
                                halt(h.punkt)
                            } label: {
                                HStack(spacing: 10) {
                                    Haltzeichen(groesse: 18)
                                    Text(h.name)
                                    Spacer()
                                }
                                .padding(.vertical, 8)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                }
                .frame(maxHeight: 260)
                .glassEffect(.regular, in: .rect(cornerRadius: 18))
            }
        }
        .task(id: text) {
            halte = []
            guard text.count >= 3, let api = modell.api else { return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            halte = (try? await OepnvLive.companion.haltestellen(api: api, text: text, nahe: nahe())) ?? []
        }
    }
}

/// Haltestellenzeichen wie bisher: grünes H auf gelbem Kreis.
struct Haltzeichen: View {
    var groesse: CGFloat = 24

    var body: some View {
        Text("H")
            .font(.system(size: groesse * 0.55, weight: .heavy))
            .foregroundStyle(Color(hex: "#0B5D1E"))
            .frame(width: groesse, height: groesse)
            .background(Color(hex: "#F5C400"), in: .circle)
            .overlay(Circle().stroke(Color(hex: "#0B5D1E"), lineWidth: 2))
            .accessibilityLabel("Haltestelle")
    }
}

/// Auswahl auf der ÖPNV-Karte: Fahrzeug (Fahrt) oder Haltestelle.
enum OepnvAuswahl: Equatable {
    case fahrzeug(String)
    case halt(LiveHalt)

    static func == (a: OepnvAuswahl, b: OepnvAuswahl) -> Bool {
        switch (a, b) {
        case let (.fahrzeug(x), .fahrzeug(y)): return x == y
        case let (.halt(x), .halt(y)): return x.stopId == y.stopId
        default: return false
        }
    }
}

/// Karte unten auf der ÖPNV-Karte wie bisher: angetipptes Fahrzeug mit Linienschild, Richtung und Echtzeitstand,
/// Teilen und „Übernehmen“ bzw. „Einsteigen“; angetippte Haltestelle mit den nächsten Abfahrten.
struct OepnvAuswahlKarte: View {
    @Environment(AppModell.self) private var modell
    let auswahl: OepnvAuswahl
    let live: OepnvLive
    let zweck: (any OepnvZweck)?
    let waehlen: (OepnvAuswahl?) -> Void
    let fertig: () -> Void
    @State private var fahrt: Fahrt?
    @State private var abfahrten: [Abfahrt] = []
    @State private var teile: Set<String> = ["fahrzeug"]

    private var einsteigen: Bool { zweck is OepnvZweckEinsteigen || zweck is OepnvZweckZielperson }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch auswahl {
            case .fahrzeug(let tripId): fahrzeugKarte(tripId)
            case .halt(let h): haltKarte(h)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
        .task(id: Self.schluessel(auswahl)) {
            fahrt = nil
            abfahrten = []
            guard let api = modell.api else { return }
            switch auswahl {
            case .fahrzeug(let tripId):
                teile = ["fahrzeug"]
                fahrt = try? await OepnvLive.companion.fahrt(api: api, tripId: tripId)
            case .halt(let h):
                teile = ["halte"]
                abfahrten = (try? await OepnvLive.companion.abfahrten(api: api, stopId: h.stopId)) ?? []
            }
        }
    }

    private static func schluessel(_ a: OepnvAuswahl) -> String {
        switch a {
        case .fahrzeug(let t): return "f:" + t
        case .halt(let h): return "h:" + h.stopId
        }
    }

    private var schliessenKnopf: some View {
        Button { waehlen(nil) } label: {
            Image(systemName: "xmark").font(.subheadline.weight(.bold)).frame(width: 36, height: 36).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("Auswahl aufheben")
    }

    @ViewBuilder private func fahrzeugKarte(_ tripId: String) -> some View {
        let a = live.abschnitt(tripId: tripId)
        HStack(spacing: 10) {
            if let a { Linienschild(name: a.name, mode: a.mode, groesse: 15) } else if let f = fahrt { Linienschild(name: f.name, mode: f.mode, eigene: f.color, groesse: 15) }
            VStack(alignment: .leading, spacing: 2) {
                Text(fahrt.flatMap { $0.headsign.isEmpty ? nil : $0.headsign } ?? a?.to.name ?? "Fahrt").font(.headline).lineLimit(1)
                if let a {
                    let st = Linienart.shared.livestand(a: a)
                    Text(st.text).font(.caption)
                        .foregroundStyle(st.art == "verspaetet" ? Color.orange : (st.art == "puenktlich" ? Color.green : Color.secondary))
                }
            }
            Spacer()
            schliessenKnopf
        }
        if fahrt == nil { ProgressView().frame(maxWidth: .infinity) }
        Teilwahl(teile: $teile)
        let aktion = Fahrtaktionen(modell: modell, teile: teile)
        if zweck is OepnvZweckEinsteigen {
            hauptknopf("Einsteigen", "tram.fill") { if let f = fahrt { aktion.selbstEinsteigen(f); fertig() } }
                .disabled(fahrt == nil)
        } else if let z = zweck as? OepnvZweckZielperson {
            hauptknopf("Einsteigen", "tram.fill") { if let f = fahrt { aktion.zielEinsteigen(f, z.zielId); fertig() } }
                .disabled(fahrt == nil)
        } else {
            hauptknopf("Übernehmen", "checkmark") { if let f = fahrt { aktion.uebernehmen(f); fertig() } }
                .disabled(fahrt == nil || teile.isEmpty)
        }
    }

    @ViewBuilder private func haltKarte(_ h: LiveHalt) -> some View {
        HStack {
            Haltzeichen(groesse: 22)
            Text(h.name).font(.headline).lineLimit(1)
            Spacer()
            schliessenKnopf
        }
        if abfahrten.isEmpty {
            Text("Abfahrten werden geladen …").font(.caption).foregroundStyle(.secondary)
        } else {
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(abfahrten.prefix(8).indices, id: \.self) { i in
                        let d = abfahrten[i]
                        Button { waehlen(.fahrzeug(d.tripId)) } label: {
                            HStack(spacing: 8) {
                                Linienschild(name: d.name, mode: d.mode, eigene: d.color)
                                Text(d.headsign).lineLimit(1)
                                Spacer()
                                Text(uhrzeit(d.time)).monospacedDigit()
                                let min = Int((d.time - d.scheduled) / 60_000)
                                if d.realTime, min > 0 { Text("+\(min)").font(.caption.weight(.bold)).foregroundStyle(Color.orange) }
                            }
                            .font(.subheadline)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 180)
        }
        if !einsteigen {
            hauptknopf("Haltestelle übernehmen", "checkmark") {
                _ = modell.lage.markierungSichern(m: OepnvLive.companion.alsHaltestelle(h: h), id: Lage.companion.neueId())
                fertig()
            }
        }
    }

    private func hauptknopf(_ titel: String, _ symbol: String, _ aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            Label(titel, systemImage: symbol).lineLimit(1).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
    }
}
