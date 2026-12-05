import SentinelKern
import SwiftUI

/// Navi-Leiste oben: nächstes Manöver groß, darunter Fahrspuren und das übernächste Manöver (gleich wie auf Android).
struct NaviLeisteOben: View {
    let n: Navistand
    /// Luftlinie zum Ziel, solange keine Route da ist (wie bisher statt der Entfernung zum Manöver).
    var luftlinie: Double? = nil

    var body: some View {
        // Wie bisher: dunkle Leiste (mit Sonderrechten dunkelrot), Pfeil und Entfernung immer sichtbar.
        let farbe: Color = n.info.sonderrechte ? Color(hex: "#6E1A1A") : Color(hex: "#1C1C1E")
        let f = n.fortschritt
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                Image(systemName: f?.manoever.sf ?? "arrow.up").font(.system(size: 38, weight: .bold)).frame(width: 52)
                VStack(alignment: .leading, spacing: 2) {
                    if !(f?.angekommen ?? false) {
                        Text(f.map { Format.shared.entfernung(meter: $0.bisManoever) } ?? luftlinie.map { Format.shared.entfernung(meter: $0) } ?? "–")
                            .font(.title2.weight(.bold)).monospacedDigit()
                    }
                    Text(f?.anweisung ?? n.fehler ?? "Route wird berechnet …").font(.headline).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            if f == nil, n.fehler == nil {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).tint(.white)
                    Text("Route wird berechnet …").font(.footnote.weight(.semibold))
                }
                .foregroundStyle(.white.opacity(0.85))
            }
            if let f {
                if !f.spuren.isEmpty {
                    // Fahrspuren wie bisher: nutzbare hell, übrige gedämpft.
                    HStack(spacing: 4) {
                        ForEach(f.spuren.indices, id: \.self) { i in
                            let s = f.spuren[i]
                            Image(systemName: (s.symbole.first ?? .geradeaus).sf)
                                .font(.system(size: 15, weight: .bold))
                                .frame(width: 26, height: 26)
                                .foregroundStyle(s.aktiv ? Color.white : Color.white.opacity(0.35))
                                .background(Color.white.opacity(s.aktiv ? 0.18 : 0.06), in: .rect(cornerRadius: 5))
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Spuren: \(f.spuren.filter { $0.aktiv }.count) von \(f.spuren.count) nutzbar")
                }
                if let d = f.danach {
                    Label("Dann: \(d)", systemImage: f.danachManoever?.sf ?? "arrow.up")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                }
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(farbe, in: .rect(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.08)))
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, 12)
        .accessibilityIdentifier("Navileiste")
    }
}

/// Navi-Leiste unten: Ankunft, Restzeit, Entfernung, Sonderrechte, Beenden.
struct NaviLeisteUnten: View {
    let n: Navistand
    @Binding var sonderrechte: Bool
    var modusWaehlen: (Naviziel) -> Void = { _ in }
    var zielImOepnv = false
    var ueberschlagHinweis: String?
    /// Server bietet Routing an (sonst Sonderrechte gesperrt).
    var routing = true
    /// Verkehrsmittel während der Navigation wechseln (wie auf der Karte).
    var fortbewegung: Fortbewegung = .fahrzeug
    var fortbewegungWaehlen: (Fortbewegung) -> Void = { _ in }
    let beenden: () -> Void

    /// Navigationsart als Symbolauswahl wie in der früheren App: Schlüssel, Symbol, Wortlaut, Ziel.
    private var arten: [(String, String, String, Naviziel)] {
        let basis = n.ziel.basis
        if zielImOepnv {
            return [("direkt", "tram.fill", "Zum Fahrzeug", basis),
                    ("1", "1.circle.fill", "1 Halt voraus", NavizielHalteVoraus(ziel: basis, halte: 1)),
                    ("2", "2.circle.fill", "2 Halte voraus", NavizielHalteVoraus(ziel: basis, halte: 2)),
                    ("ueber", "arrow.triangle.2.circlepath", "Überschlagend", NavizielUeberschlagend(ziel: basis))]
        }
        let bewegt = basis is NavizielAPosition || ((basis as? NavizielObjekt).map { ["kraft", "fahrzeug", "ziel"].contains($0.objekt.art.schluessel) } ?? false)
        guard bewegt else { return [] }
        return [("direkt", "scope", "Zum Ziel", basis),
                ("vorlauf", "arrow.up.forward.circle.fill", "Vorlauf: zur Kreuzung vor dem Ziel", NavizielVorlauf(ziel: basis)),
                ("parallel", "road.lanes", "Parallel: über eine Nebenstrecke zur Kreuzung vor dem Ziel", NavizielParallel(ziel: basis))]
    }

    private var gewaehlt: String {
        switch n.ziel {
        case let h as NavizielHalteVoraus: "\(h.halte)"
        case is NavizielUeberschlagend: "ueber"
        case is NavizielVorlauf: "vorlauf"
        case is NavizielParallel: "parallel"
        default: "direkt"
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    if let f = n.fortschritt, !f.angekommen {
                        Text(Format.shared.dauer(sekunden: f.restSekunden)).font(.title3.weight(.bold).monospacedDigit())
                        Text("\(Format.shared.entfernung(meter: f.restMeter)) · Ankunft \(Date.now.addingTimeInterval(f.restSekunden).formatted(date: .omitted, time: .shortened))")
                            .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    } else if let fehler = n.fehler {
                        Text(fehler).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("Route wird berechnet …").font(.subheadline)
                    }
                    Text(n.titel.isEmpty ? "Ziel" : n.titel).font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
                    if gewaehlt == "parallel", n.fortschritt != nil, !n.info.gemieden {
                        // Ehrlich sagen, wenn es keine Nebenstrecke gab: Dann führt die Route über die Straße des Ziels.
                        Label("Keine Nebenstrecke, Route über die Straße des Ziels", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.orange)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                Button(action: beenden) {
                    Text("Beenden")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .fixedSize()
                        .padding(.horizontal, 18)
                        .frame(height: 44)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.tint(.red).interactive(), in: .capsule)
                .accessibilityIdentifier("Navigation beenden")
            }
            // Schmal nebeneinander wie bisher: links das Verkehrsmittel, rechts die Navigationsart.
            HStack(spacing: 8) {
                Picker("Fortbewegung", selection: Binding(get: { fortbewegung }, set: fortbewegungWaehlen)) {
                    Image(systemName: "figure.walk").accessibilityLabel("Zu Fuß").tag(Fortbewegung.fuss)
                    Image(systemName: "car.fill").accessibilityLabel("Fahrzeug").tag(Fortbewegung.fahrzeug)
                    Image(systemName: "tram.fill").accessibilityLabel("ÖPNV").tag(Fortbewegung.oepnv)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .sensoryFeedback(.selection, trigger: fortbewegung)
                let arten = arten
                if !arten.isEmpty {
                    Picker("Navigationsart", selection: Binding(get: { gewaehlt }, set: { k in
                        if let a = arten.first(where: { $0.0 == k }) { modusWaehlen(a.3) }
                    })) {
                        ForEach(arten, id: \.0) { a in Image(systemName: a.1).accessibilityLabel(a.2).tag(a.0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
                    .sensoryFeedback(.selection, trigger: gewaehlt)
                }
            }
            .controlSize(.large)
            // Die Symbole allein sind nicht selbsterklärend: Vorlauf und Parallel in Worten darunter.
            if gewaehlt == "vorlauf" || gewaehlt == "parallel", let a = arten.first(where: { $0.0 == gewaehlt }) {
                Text(a.2).font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            if fortbewegung == .oepnv {
                NaviVerbindungskarte(nach: n.route.last)
            }
            // Wie bisher: Sonderrechte außer zu Fuß, gesperrt ohne Routing auf dem Server.
            if fortbewegung != .fuss {
                Toggle(isOn: $sonderrechte) {
                    Label {
                        Text("Sonderrechte").font(.subheadline.weight(.semibold))
                    } icon: {
                        Image(systemName: "light.beacon.max.fill").foregroundStyle(sonderrechte ? Color.red : Color.secondary)
                    }
                }
                .tint(.red)
                .disabled(!routing)
                .accessibilityHint(routing ? "Einbahnstraßen und Abbiegeverbote werden ignoriert" : "Auf diesem Server nicht verfügbar")
            }
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}

/// Tempolimit-Schild (rot umrandet, wie im Straßenverkehr).
struct Tempolimit: View {
    let kmh: Int

    var body: some View {
        Text("\(kmh)")
            .font(.system(size: kmh >= 100 ? 15 : 18, weight: .heavy, design: .rounded).monospacedDigit())
            .foregroundStyle(.black)
            .frame(width: Mass.knopf, height: Mass.knopf)
            .background(.white, in: .circle)
            .overlay(Circle().strokeBorder(Color.red, lineWidth: 5))
            .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
            .accessibilityLabel("Höchstgeschwindigkeit \(kmh) Kilometer pro Stunde")
    }
}

/// ÖPNV-Verbindung in der Navi-Leiste wie bisher: erste Verbindung zum Ziel, „08:12 – 08:40“, Umstiege, aufklappbare
/// Schritte; ohne Verbindung „Apple Karten“. Die Verbindung zeichnet die Karte statt der Fußroute.
struct NaviVerbindungskarte: View {
    let nach: GeoPunkt?
    @Environment(AppModell.self) private var modell
    @State private var laedt = true
    @State private var offen = false

    private var v: Verbindungen { Verbindungen.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let c = modell.oepnvVerbindung {
                Button {
                    withAnimation(.snappy) { offen.toggle() }
                } label: {
                    HStack {
                        Text(v.titel(v: c)).font(.subheadline.weight(.semibold).monospacedDigit())
                        Text(c.transfers == 0 ? "ohne Umstieg" : "\(c.transfers)× umsteigen").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Label(offen ? "Weniger" : "Schritte", systemImage: offen ? "chevron.up" : "chevron.down").font(.caption.weight(.semibold))
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                if offen {
                    VStack(alignment: .leading, spacing: 10) {
                        // Wie bisher: Fußweg in einer Zeile; Fahrt mit Richtung, Ab, An mit Halten und Echtzeit.
                        ForEach(Array(v.naviSchritte(v: c).enumerated()), id: \.offset) { _, s in
                            HStack(alignment: .top, spacing: 10) {
                                Group {
                                    if let linie = s.linie { Linienschild(name: linie, mode: s.mode, groesse: 12).frame(minWidth: 28) } else { Image(systemName: "figure.walk").font(.subheadline.weight(.semibold)).frame(width: 28) }
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    if s.linie == nil {
                                        Text(s.titel).font(.subheadline)
                                    } else {
                                        Text(s.titel).font(.subheadline.weight(.semibold)).lineLimit(1)
                                        Text(s.ab).font(.caption.monospacedDigit())
                                        Text(s.an).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                        if s.echtzeit {
                                            Label("Echtzeit", systemImage: "dot.radiowaves.left.and.right").font(.caption2).foregroundStyle(.green)
                                        }
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    .padding(.top, 4)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(c.legs.enumerated()), id: \.offset) { i, a in
                                if i > 0 { Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary) }
                                if a.zuFuss {
                                    Label("\(v.minuten(a: a)) Min.", systemImage: "figure.walk").font(.caption)
                                } else {
                                    HStack(spacing: 4) {
                                        Linienschild(name: a.name, mode: a.mode)
                                        Text("\(Date(timeIntervalSince1970: Double(a.from.time) / 1000).formatted(date: .omitted, time: .shortened)) \(a.from.name)").font(.caption).lineLimit(1)
                                    }
                                }
                            }
                        }
                    }
                }
            } else if laedt {
                HStack { ProgressView(); Text("Verbindung wird gesucht …").font(.subheadline) }
            } else {
                HStack {
                    Text("Keine Verbindung gefunden.").font(.subheadline)
                    Spacer()
                    if let nach, let url = URL(string: "maps://?daddr=\(nach.lat),\(nach.lon)&dirflg=r") {
                        Button("Apple Karten") { UIApplication.shared.open(url) }.buttonStyle(.glass)
                    }
                }
            }
        }
        .task(id: nach.map { "\($0.lat),\($0.lon)" }) {
            laedt = true
            defer { laedt = false }
            guard let api = modell.api, let o = modell.standort.aktuell, let nach else { return }
            let von = GeoPunkt(lat: o.coordinate.latitude, lon: o.coordinate.longitude)
            modell.oepnvVerbindung = (try? await v.laden(api: api, von: von, nach: nach))?.first
        }
        .onDisappear { modell.oepnvVerbindung = nil }
    }
}
