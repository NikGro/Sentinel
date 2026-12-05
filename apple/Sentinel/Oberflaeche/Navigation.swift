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
                if f.spuren.count > 1 {
                    HStack(spacing: 4) {
                        ForEach(f.spuren.indices, id: \.self) { i in
                            let s = f.spuren[i]
                            Image(systemName: (s.symbole.first ?? .geradeaus).sf)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(s.aktiv ? farbe : .white)
                                .frame(width: 30, height: 30)
                                .background(s.aktiv ? Color.white : Color.white.opacity(0.18), in: .rect(cornerRadius: 6))
                        }
                    }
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
    /// Zu Fuß bzw. im ÖPNV: Verbindungen mit Bus und Bahn statt Sonderrechte.
    var busUndBahn: (() -> Void)?
    var mitVerbindung = false
    var ueberschlagHinweis: String?
    /// Verkehrsmittel während der Navigation wechseln (wie auf der Karte).
    var fortbewegung: Fortbewegung = .fahrzeug
    var fortbewegungWaehlen: (Fortbewegung) -> Void = { _ in }
    let beenden: () -> Void

    /// Navigationsart als Symbolauswahl wie in der früheren App: Schlüssel, Symbol, Wortlaut, Ziel.
    private var arten: [(String, String, String, Naviziel)] {
        let basis = n.ziel.basis
        if zielImOepnv {
            return [("direkt", "tram.fill", "Zum Fahrzeug", basis),
                    ("1", "1.circle", "1 Halt voraus", NavizielHalteVoraus(ziel: basis, halte: 1)),
                    ("2", "2.circle", "2 Halte voraus", NavizielHalteVoraus(ziel: basis, halte: 2)),
                    ("ueber", "arrow.forward.to.line", "Überschlagend", NavizielUeberschlagend(ziel: basis))]
        }
        let bewegt = basis is NavizielAPosition || ((basis as? NavizielObjekt).map { ["kraft", "fahrzeug", "ziel"].contains($0.objekt.art.schluessel) } ?? false)
        guard bewegt else { return [] }
        return [("direkt", "scope", "Direkt", basis),
                ("vorlauf", "arrow.up.right.circle", "Vorlauf: zur Kreuzung vor dem Ziel", NavizielVorlauf(ziel: basis)),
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
                    if let ueberschlagHinweis { Text(ueberschlagHinweis).font(.caption.weight(.semibold)).foregroundStyle(.tint) }
                    if n.info.verkehr { Text("Umfährt Stau oder Sperrung").font(.caption.weight(.semibold)).foregroundStyle(.tint) }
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
            HStack(spacing: 8) {
                Picker("Fortbewegung", selection: Binding(get: { fortbewegung }, set: fortbewegungWaehlen)) {
                    Image(systemName: "figure.walk").accessibilityLabel("Zu Fuß").tag(Fortbewegung.fuss)
                    Image(systemName: "car.fill").accessibilityLabel("Fahrzeug").tag(Fortbewegung.fahrzeug)
                    Image(systemName: "tram.fill").accessibilityLabel("ÖPNV").tag(Fortbewegung.oepnv)
                }
                .pickerStyle(.segmented)
                let arten = arten
                if !arten.isEmpty {
                    Picker("Navigationsart", selection: Binding(get: { gewaehlt }, set: { k in
                        if let a = arten.first(where: { $0.0 == k }) { modusWaehlen(a.3) }
                    })) {
                        ForEach(arten, id: \.0) { a in Image(systemName: a.1).accessibilityLabel(a.2).tag(a.0) }
                    }
                    .pickerStyle(.segmented)
                }
                if let kmh = n.tempolimit { Tempolimit(kmh: kmh) }
            }
            .controlSize(.large)
            if gewaehlt != "direkt", let a = arten.first(where: { $0.0 == gewaehlt }) {
                Text(a.2).font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            if let busUndBahn {
                Button(mitVerbindung ? "Verbindung mit Bus und Bahn" : "Bus und Bahn", systemImage: "tram.fill", action: busUndBahn)
                    .buttonStyle(.glass)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Toggle(isOn: $sonderrechte) {
                    Label {
                        Text("Sonderrechte").font(.subheadline.weight(.semibold))
                    } icon: {
                        Image(systemName: "light.beacon.max.fill").foregroundStyle(sonderrechte ? Color.red : Color.secondary)
                    }
                }
                .tint(.red)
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
