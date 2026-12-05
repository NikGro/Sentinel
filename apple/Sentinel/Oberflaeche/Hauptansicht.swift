import SentinelKern
import SwiftUI

/// Außer Dienst nur das Hauptmenü (Instanzen); im Dienst die Tabs Lage, Ziele, Kräfte und Mehr.
struct Hauptansicht: View {
    @Environment(AppModell.self) private var modell
    @State private var hauptmenue = false
    @State private var tab = "lage"
    /// Objekt, das die Karte beim Wechsel zum Lage-Tab zeigen soll (z. B. aus der Zielansicht).
    @State private var fokus: KartenObjektAuswahl?
    /// Aus dem Ziele-Tab angestoßenes Anlegen (weiter auf der Karte).
    @State private var auftrag: Anlegeauftrag?

    var body: some View {
        if (!modell.stand.imDienst && !modell.dauerhaftOffen) || hauptmenue {
            Hauptmenue { hauptmenue = false }
        } else {
            TabView(selection: $tab) {
                Tab("Lage", systemImage: "map", value: "lage") { Lagebildschirm(fokus: $fokus, auftrag: $auftrag) }
                Tab("Ziele", systemImage: "person.crop.rectangle.stack", value: "ziele") {
                    Zielliste(aufKarte: { objekt in
                        fokus = KartenObjektAuswahl(objekt: objekt)
                        tab = "lage"
                    }, anlegen: { was in
                        auftrag = Anlegeauftrag(was: was)
                        tab = "lage"
                    }, hinfuehren: { id in
                        auftrag = Anlegeauftrag(ziel: NavizielObjekt(objekt: KartenObjekt(art: .ziel, id: id)))
                        tab = "lage"
                    }, oepnvEinsteigen: { id in
                        auftrag = Anlegeauftrag(oepnv: OepnvZweckZielperson(zielId: id))
                        tab = "lage"
                    })
                }
                Tab("Kräfte", systemImage: "person.3", value: "kraefte") {
                    Kraefteliste(aufKarte: { objekt in
                        fokus = KartenObjektAuswahl(objekt: objekt)
                        tab = "lage"
                    }, hinfuehren: { objekt in
                        auftrag = Anlegeauftrag(ziel: NavizielObjekt(objekt: objekt))
                        tab = "lage"
                    })
                }
                Tab("Mehr", systemImage: "ellipsis", value: "mehr") { Mehr { hauptmenue = true } }
            }
        }
    }
}

/// Lagekarte mit Suchleiste oben, Knöpfen rechts (SOS, Kompass, Verkehr, Hinzufügen) und unten A-Position,
/// Fortbewegung und Lageleiste. Antippen öffnet die Kurzübersicht.
struct Lagebildschirm: View {
    @Environment(AppModell.self) private var modell
    @Binding var fokus: KartenObjektAuswahl?
    @Binding var auftrag: Anlegeauftrag?
    @State private var zielansicht: ZielansichtAuswahl?
    // ÖPNV live
    // Zuschaltbare Ebenen (Verkehr, ÖPNV live, Bestreifung, Weg-Zeit)
    @State private var ebenen = Kartenebenen.companion.standard
    @State private var sichtungsfrage: PlatzierungErgebnisVerschoben?
    @State private var ebenenWahl = false
    @State private var flaechen = Lageflaechen()
    @State private var flaechenStand = 0
    private var liveAn: Bool { ebenen.oepnvLive }
    @State private var live = OepnvLive()
    @State private var liveStand = 0
    /// Linienfilter der Live-Ansicht (aus der Suche), mit Chip zum Aufheben.
    @State private var linienFilter: String?
    @State private var liveAnstoss = 0
    @State private var fahrtAnsicht: ZielansichtAuswahl?
    /// ÖPNV-Karte (wie früher eine Ansicht über der Lagekarte): Zweck, solange offen; Live-Ebene davor.
    @State private var oepnvZweck: (any OepnvZweck)?
    @State private var liveVorher = false
    @State private var abfahrtenHalt: LiveHaltAuswahl?
    @State private var oepnvAuswahl: OepnvAuswahl?
    // Verlauf und Spur-Markierungen
    @State private var verlauf: Verlauf?
    @State private var verlaufStand = 0
    @State private var verlaufAnteil = 1.0
    @State private var verlaufStelle: String?
    @State private var verlaufWahl = false
    /// Zuletzt angetippte Stelle der Karte (für den Wert an der Stelle einer Linie oder Spur).
    @State private var tippPunkt: GeoPunkt?
    @State private var spurenStand = 0

    private func verlaufLaden(_ v: Verlauf, _ z: Zeitraum) {
        guard let api = modell.api else { return }
        Task {
            try? await v.laden(api: api, z: z)
            verlaufAnteil = 1
            verlaufStand += 1
            if let r = v.rahmen() { steuerung.einpassen(r) }
        }
    }
    @State private var steuerung = KartenSteuerung()
    @State private var auswahl: KartenObjektAuswahl?
    @State private var sucht = false
    @State private var ortTreffer: OrtAuswahl?
    // Anlegen: Plus-Menü (optional an einem Ort), Platzierungsmodus, danach Editor
    @State private var plus = false
    @State private var plusOrt: GeoPunkt?
    @State private var strecke: StreckenAuswahl?
    @State private var verbindungenOffen = false
    @State private var platzierung: Platzierung?
    @State private var editor: Markierungsbearbeitung?
    @State private var neuesZiel: NeuesZielAuswahl?
    @State private var sonderrechte = false
    @State private var lageUebersicht = false
    @State private var objekteOffen = false
    /// Höhe der oberen Leisten; die Knopfspalte beginnt darunter.
    @State private var obenHoehe: CGFloat = Mass.knopf
    @State private var fahrzeugWahl = false
    @State private var fahrzeugBearbeitung: FahrzeugBearbeitung?
    @State private var tempolimitAbfrage = Tempolimitabfrage()
    @State private var tempolimitJetzt: Int?
    @State private var strassenAbfrage = Strassenabfrage()
    @State private var ichStrasse: String?

    private func hinfuehren(_ ziel: Naviziel) {
        let m = modell
        _ = Ueberschlag.shared.abgleichen(lage: m.lage, alt: m.navigator.stand?.ziel, neu: ziel)
        m.navigator.starten(ziel, sonderrechte: sonderrechte, zuFuss: m.stand.ich?.data.fortbewegung == .fuss) { [weak m] in m?.stand ?? LageStand.companion.leer }
        steuerung.navigation(ort: modell.standort.aktuell)
    }

    private func naviBeenden() {
        _ = Ueberschlag.shared.abgleichen(lage: modell.lage, alt: modell.navigator.stand?.ziel, neu: nil)
        modell.oepnvVerbindung = nil
        modell.navigator.stoppen()
        steuerung.navigation(ort: nil)
    }

    private var jetztMs: Int64 { Int64(Date.now.timeIntervalSince1970 * 1000) }

    /// Nächstes Blatt erst zeigen, wenn das vorige ganz geschlossen ist (sonst verwirft SwiftUI die Darstellung).
    private func nachSchliessen(_ aktion: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            aktion()
        }
    }

    private func ergebnis(_ e: PlatzierungErgebnis?) {
        switch e {
        case let e as PlatzierungErgebnisNeueMarkierung:
            editor = Markierungsbearbeitung(id: Lage.companion.neueId(), markierung: e.markierung, neu: true)
        case let e as PlatzierungErgebnisNeuesZiel:
            neuesZiel = NeuesZielAuswahl(ziel: e.ziel)
        case let e as PlatzierungErgebnisVerschoben:
            if Platzierung.companion.fragtSichtungszeit(e: e) { sichtungsfrage = e } else { _ = modell.lage.markierungSichern(m: e.markierung, id: e.id) }
        case let e as PlatzierungErgebnisZielVersetzt:
            _ = modell.lage.setzen(art: .ziel, id: e.id, daten: e.ziel)
        default:
            break
        }
    }

    private func anlegen(_ was: Anlegbar) {
        plus = false
        if was is AnlegbarStandortspur {
            if let o = modell.standort.aktuell,
               let m = Verlauf.companion.standortspur(stand: modell.stand, ort: GeoPunkt(lat: o.coordinate.latitude, lon: o.coordinate.longitude), jetztMs: jetztMs) {
                _ = modell.lage.markierungSichern(m: m, id: Lage.companion.neueId())
            }
            plusOrt = nil
            return
        }
        if was is AnlegbarStandortverlauf {
            plusOrt = nil
            steuerung.markieren(nil)
            nachSchliessen { verlaufWahl = true }
            return
        }
        if was is AnlegbarOepnvStrecke {
            oepnvKarteOeffnen(OepnvZweckUebernehmen.shared, bei: plusOrt)
            plusOrt = nil
            steuerung.markieren(nil)
            return
        }
        let ort = plusOrt
        plusOrt = nil
        steuerung.markieren(nil)
        let p = Platzierung.companion.anlegen(was: was, start: ort)
        // Einzelner Ort schon bekannt (Suchtreffer): direkt weiter, sonst Platzierungsmodus.
        if ort != nil && !p.mehrpunkt {
            let e = p.bestaetigen(jetztMs: jetztMs, ebene: Sonderbereich.shared.zielEbene(stand: modell.stand, b: modell.bereich), markierung: nil, ziel: nil)
            nachSchliessen { ergebnis(e) }
        } else {
            platzierung = p
        }
    }

    private func platzierungFertig(_ p: Platzierung) {
        platzierung = nil
        let stand = modell.stand
        let m = (p.zweck as? PlatzierungZweckVerschieben).flatMap { stand.markierungen[$0.markierungId]?.data }
        let z = (p.zweck as? PlatzierungZweckZielOrt).flatMap { stand.ziele[$0.zielId]?.data }
        ergebnis(p.bestaetigen(jetztMs: jetztMs, ebene: Sonderbereich.shared.zielEbene(stand: stand, b: modell.bereich), markierung: m, ziel: z))
    }

    private func oepnvKarteOeffnen(_ zweck: any OepnvZweck, bei ort: GeoPunkt? = nil) {
        if oepnvZweck == nil { liveVorher = ebenen.oepnvLive }
        ebenen = ebenen.mit(schluessel: "oepnvLive", an: true)
        oepnvZweck = zweck
        if let ort { steuerung.zeigen(ort, zoom: 15) }
    }

    private func oepnvKarteSchliessen() {
        guard oepnvZweck != nil else { return }
        oepnvZweck = nil
        oepnvAuswahl = nil
        if !liveVorher { ebenen = ebenen.mit(schluessel: "oepnvLive", an: false) }
    }

    /// Auf der ÖPNV-Karte zeigt ein Fahrzeug bzw. eine Haltestelle die Karte unten (wie bisher).
    private func oepnvAntippen(_ o: KartenObjekt) {
        switch o.art.schluessel {
        case "live": oepnvAuswahl = .fahrzeug(o.id)
        case "livehalt": if let h = live.halt(stopId: o.id) { oepnvAuswahl = .halt(h) }
        default: break
        }
    }

    private var oepnvLeiste: some View {
        let zweck = oepnvZweck
        return Hinweisleiste(hinweis: zweck?.hinweis ?? "", uebernehmen: nil, abbrechen: { oepnvKarteSchliessen() }) {
            if zweck is OepnvZweckUebernehmen {
                // Strecke nach Fahrplan (Linie, Abschnitt, Takt) statt eines fahrenden Fahrzeugs.
                Button("Strecke nach Fahrplan", systemImage: "calendar.badge.clock") {
                    let mitte = steuerung.ausschnitt().map { GeoPunkt(lat: ($0.sued + $0.nord) / 2, lon: ($0.west + $0.ost) / 2) }
                    let ebene = Sonderbereich.shared.zielEbene(stand: modell.stand, b: modell.bereich)
                    oepnvKarteSchliessen()
                    strecke = StreckenAuswahl(nahe: mitte, ebene: ebene)
                }
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
            }
        }
        .padding(.horizontal, Mass.rand)
    }

    private func linieZeigen(_ name: String) {
        live.linienFilter = name
        linienFilter = name
        liveStand += 1
        let punkte = live.linienPunkte(name: name)
        guard !punkte.isEmpty else { return }
        let n = Double(punkte.count)
        var lat = 0.0, lon = 0.0
        for p in punkte { lat += p.lat; lon += p.lon }
        steuerung.zeigen(GeoPunkt(lat: lat / n, lon: lon / n), zoom: 13)
    }

    /// Fortbewegung auf der Karte: Fahrzeug öffnet die Auswahl; ÖPNV braucht eine Fahrt (sonst Live-Ansicht).
    private func fortbewegungWaehlen(_ art: Fortbewegung) {
        if art == .fahrzeug { fahrzeugWahl = true; return }
        if let fahrt = modell.stand.ich?.data.oepnv {
            _ = modell.lage.fortbewegungSetzen(art: .oepnv, fahrzeugId: nil, oepnv: fahrt)
        } else {
            oepnvKarteOeffnen(OepnvZweckEinsteigen.shared)
        }
    }

    private func naviFortbewegung(_ art: Fortbewegung, _ n: Navistand) {
        if art == .fahrzeug { fahrzeugWahl = true; return }
        _ = modell.lage.fortbewegungSetzen(art: art, fahrzeugId: nil, oepnv: art == .oepnv ? modell.stand.ich?.data.oepnv : nil)
        if art == .fuss { hinfuehren(n.ziel) }
    }

    private func kurzaktion(_ k: Kurzaktion, _ info: Kurzinfo, _ a: KartenObjektAuswahl) {
        auswahl = nil
        // Vergleich über den Kotlin-Namen (Swift-Schreibweise mehrteiliger Namen ist nicht festgelegt).
        switch k.name {
        case "Hinfuehren":
            if ["live", "livehalt"].contains(a.objekt.art.schluessel) {
                if let p = info.ort { hinfuehren(NavizielOrt(punkt: p, titel: info.titel)) }
            } else {
                let istA = a.objekt.art == .kraft && modell.stand.einsatz.a?.memberId == a.objekt.id
                hinfuehren(istA ? NavizielAPosition.shared : NavizielObjekt(objekt: a.objekt))
            }
        case "Bearbeiten":
            if let v = modell.stand.markierungen[a.objekt.id] {
                nachSchliessen { editor = Markierungsbearbeitung(id: a.objekt.id, markierung: v.data, neu: false) }
            } else if a.objekt.art == .fahrzeug {
                nachSchliessen { fahrzeugBearbeitung = FahrzeugBearbeitung(id: a.objekt.id, neu: false) }
            }
        case "Verschieben":
            platzierung = Platzierung(zweck: PlatzierungZweckVerschieben(markierungId: a.objekt.id), punkte: [])
        case "StandortSetzen":
            platzierung = Platzierung(zweck: PlatzierungZweckZielOrt(zielId: a.objekt.id), punkte: [])
        case "Details":
            let id = a.objekt.id
            switch a.objekt.art.schluessel {
            case "live": nachSchliessen { fahrtAnsicht = ZielansichtAuswahl(id: id) }
            case "livehalt": if let h = live.halt(stopId: id) { nachSchliessen { abfahrtenHalt = LiveHaltAuswahl(halt: h) } }
            default: nachSchliessen { zielansicht = ZielansichtAuswahl(id: id) }
            }
        case "Verlauf":
            guard let v = Verlauf.companion.fuer(stand: modell.stand, o: a.objekt, titel: info.titel) else { break }
            verlauf = v
            verlaufStelle = nil
            verlaufLaden(v, Verlauf.companion.zeitraeume(jetztMs: jetztMs, mitternachtMs: mitternachtMs())[1])
        case "Anrufen":
            if let t = info.telefon, let url = URL(string: "tel:\(t.filter { !$0.isWhitespace })") { UIApplication.shared.open(url) }
        default:
            break
        }
    }

    private func suchergebnis(_ ergebnis: Suchergebnis) {
        // Beim Setzen eines Orts und auf der ÖPNV-Karte führt die Suche nur die Karte dorthin (Linien filtern).
        if platzierung != nil || oepnvZweck != nil {
            switch ergebnis {
            case .ort(let treffer): steuerung.zeigen(treffer.punkt, zoom: 17)
            case .halt(let h): steuerung.zeigen(h.punkt, zoom: 17)
            case .objekt(_, let punkt): if let punkt { steuerung.zeigen(punkt, zoom: 17) }
            case .linie(let name): linieZeigen(name)
            }
            return
        }
        switch ergebnis {
        case .linie(let name):
            linieZeigen(name)
        case .halt(let h):
            steuerung.zeigen(h.punkt, zoom: 16)
        case .objekt(let objekt, let punkt):
            if let punkt { steuerung.zeigen(punkt) }
            auswahl = KartenObjektAuswahl(objekt: objekt)
        case .ort(let treffer):
            steuerung.zeigen(treffer.punkt, zoom: 17)
            steuerung.markieren(treffer.punkt)
            ortTreffer = OrtAuswahl(treffer: treffer)
        }
    }

    private var plusMenue: some View {
        let orte: Bool = modell.bereich.name == "DauerhafteOrte"
        let lage: Bool = modell.bereich.name == "Lage"
        let bearbeiten: (() -> Void)? = lage ? { plus = false; modell.dauerhaftOffen = true } : nil
        return PlusMenue(paket: modell.stand.istPaketbereich, orte: orte, dauerhaftBearbeiten: bearbeiten) { anlegen($0) }
    }

    private func ortKarte(_ o: OrtAuswahl) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(o.treffer.titel).font(.title3.weight(.semibold))
            if !o.treffer.untertitel.isEmpty { Text(o.treffer.untertitel).foregroundStyle(.secondary) }
            StrassenbildVorschau(ort: o.treffer.punkt)
            HStack(spacing: 12) {
                Button {
                    ortTreffer = nil
                    hinfuehren(NavizielOrt(punkt: o.treffer.punkt, titel: o.treffer.titel))
                } label: { Label("Hinführen", systemImage: "arrow.triangle.turn.up.right.diamond.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(.glassProminent)
                Button {
                    plusOrt = o.treffer.punkt
                    ortTreffer = nil
                    nachSchliessen { plus = true }
                } label: { Label("Hier anlegen", systemImage: "plus").frame(maxWidth: .infinity) }
                    .buttonStyle(.glass)
            }
            .controlSize(.large)
            Spacer()
        }
        .padding(20)
    }

    @ViewBuilder private var untereLeiste: some View {
        if oepnvZweck != nil, let a = oepnvAuswahl {
            OepnvAuswahlKarte(auswahl: a, live: live, zweck: oepnvZweck, waehlen: { oepnvAuswahl = $0 }, fertig: { oepnvKarteSchliessen() })
        } else if oepnvZweck != nil {
            Text(OepnvZweckCompanion.shared.QUELLE)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .glassEffect(.regular, in: .capsule)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if let v = verlauf {
            verlaufLeiste(v)
        } else if let n = modell.navigator.stand {
            // Wie bisher: unter der Navi-Leiste bleibt die Lageleiste.
            VStack(spacing: Mass.abstand) {
                naviLeiste(n)
                if modell.einsatzbetrieb { Lageleiste { lageUebersicht = true } }
            }
        } else {
            VStack(spacing: Mass.abstand) {
                if modell.einsatzbetrieb, platzierung == nil {
                    HStack(spacing: Mass.abstand) {
                        Fortbewegungswahl { fortbewegungWaehlen($0) }
                        AKnopf()
                        ZurAKnopf { hinfuehren(NavizielAPosition.shared) }
                    }
                }
                // Beim Platzieren wie bisher nur Karte und gelbe Leiste.
                if modell.einsatzbetrieb, platzierung == nil { Lageleiste { lageUebersicht = true } }
            }
        }
    }

    private func verlaufAnteilSetzen(_ v: Verlauf, _ a: Double) {
        verlaufAnteil = a
        verlaufStelle = nil
        if let t = v.zeitBei(anteil: a) { steuerung.markieren(v.ort(zeitMs: t.int64Value)) }
    }

    private func verlaufBehalten(_ v: Verlauf) {
        if let m = v.alsMarkierung() { _ = modell.lage.markierungSichern(m: m, id: Lage.companion.neueId()) }
        verlauf = nil
        steuerung.markieren(nil)
    }

    private func verlaufSchliessen() {
        verlauf = nil
        verlaufStand += 1
        steuerung.markieren(nil)
    }

    private func verlaufLeiste(_ v: Verlauf) -> some View {
        let anteil = Binding<Double>(get: { verlaufAnteil }, set: { verlaufAnteilSetzen(v, $0) })
        return VerlaufLeiste(v: v, stand: verlaufStand, anteil: anteil,
                             zeitraumWaehlen: { verlaufLaden(v, $0) },
                             behalten: { verlaufBehalten(v) },
                             schliessen: { verlaufSchliessen() },
                             stelle: verlaufStelle)
    }

    private func naviLeiste(_ n: Navistand) -> some View {
        let sonder = Binding<Bool>(get: { sonderrechte }, set: { neu in
            sonderrechte = neu
            hinfuehren(n.ziel)
        })
        let stand = modell.stand
        let imOepnv: Bool = Navizielaufloesung.shared.oepnvFahrzeug(ziel: n.ziel, stand: stand) != nil
        let art: Fortbewegung = stand.ich?.data.fortbewegung ?? .fahrzeug
        let bus: (() -> Void)? = art == .fahrzeug ? nil : { verbindungenOffen = true }
        let hinweis = Ueberschlag.shared.hinweis(stand: stand)
        return NaviLeisteUnten(n: n, sonderrechte: sonder, modusWaehlen: { hinfuehren($0) }, zielImOepnv: imOepnv,
                               busUndBahn: bus, mitVerbindung: modell.oepnvVerbindung != nil,
                               ueberschlagHinweis: hinweis, fortbewegung: art,
                               fortbewegungWaehlen: { naviFortbewegung($0, n) }, beenden: naviBeenden)
    }

    /// Knöpfe am rechten Rand: SOS, Standort/Kompass, Kartenstil, Ebenen, A-Position zeigen, Hinzufügen.
    private var knopfspalte: some View {
        // Beim Platzieren und auf der ÖPNV-Karte nur SOS und Kompass, sonst (auch in der Navigation) alle Knöpfe.
        let voll = oepnvZweck == nil && platzierung == nil
        return VStack(spacing: Mass.abstand) {
            if modell.einsatzbetrieb { SosKnopf() }
            GlassEffectContainer(spacing: Mass.abstand) {
                VStack(spacing: Mass.abstand) {
                    KompassKnopf(angeheftet: steuerung.anheftung != .frei, richtung: steuerung.richtung) {
                        steuerung.anheftenUmschalten(ort: modell.standort.aktuell)
                    }
                    if voll {
                    KartenstilKnopf(ebenen: $ebenen)
                    Rundknopf(titel: "Ebenen", symbol: "square.3.layers.3d") { ebenenWahl = true }
                    }
                    if voll, modell.einsatzbetrieb, let a = modell.stand.aPosition, !modell.stand.haeltA {
                        Button { steuerung.zeigen(a.punkt, zoom: 17) } label: {
                            ASymbol(groesse: 26).frame(width: Mass.knopf, height: Mass.knopf).contentShape(.circle)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .accessibilityLabel("A-Position zeigen")
                    }
                    if voll {
                        Rundknopf(titel: "Hinzufügen", symbol: "plus", hervorgehoben: true) {
                            plusOrt = nil
                            plus = true
                        }
                    }
                }
            }
        }
        .padding(.trailing, Mass.rand)
        .padding(.top, obenHoehe + Mass.abstand)
    }

    var body: some View {
        LageKarte(modell: modell, steuerung: steuerung, platzierung: platzierung, beiTipp: { punkt in
                if platzierung != nil { platzierung = platzierung?.tippen(p: punkt); return }
                tippPunkt = punkt
                if let st = verlauf?.stelle(p: punkt, toleranzMeter: 60) {
                    // Angetippte Stelle der Spur: Regler dorthin, Werte anzeigen
                    verlaufAnteil = st.anteil; verlaufStelle = st.text; steuerung.markieren(st.punkt)
                }
            },
                  beiLangemDruck: { punkt in
                      guard platzierung == nil, modell.navigator.stand == nil else { return }
                      steuerung.markieren(punkt)
                      Task { ortTreffer = OrtAuswahl(treffer: try await Ortsauswahl.shared.aufloesen(api: modell.api, p: punkt)) }
                  },
                  live: liveAn ? live : nil, liveStand: liveStand, beiKameraRuhe: { if liveAn { liveAnstoss += 1 } },
                  spurenJson: { let _ = (spurenStand, verlaufStand); return modell.spuren.geoJson(stand: modell.stand, verlauf: verlauf) }(),
                  wegZeitJson: { let _ = flaechenStand; return flaechen.wegZeitGeoJson() }(),
                  bestreifungJson: { let _ = flaechenStand; return flaechen.bestreifungGeoJson(jetztMs: jetztMs) }(),
                  ebenen: ebenen, ichStrasse: ichStrasse) {
            if oepnvZweck != nil { oepnvAntippen($0) } else { auswahl = KartenObjektAuswahl(objekt: $0) }
        }
            .ignoresSafeArea()
            .safeAreaInset(edge: .top) {
              VStack(spacing: 8) {
                if let n = modell.navigator.stand, platzierung == nil {
                    NaviLeisteOben(n: n, luftlinie: { () -> Double? in
                        guard let o = modell.standort.aktuell,
                              let z = Navizielaufloesung.shared.aufloesen(ziel: n.ziel, stand: modell.stand, jetztMs: jetztMs) else { return nil }
                        return GeoPunkt(lat: o.coordinate.latitude, lon: o.coordinate.longitude).distanz(zu: z.punkt)
                    }())
                } else if oepnvZweck != nil {
                    Suchleiste(titel: "Linie oder Haltestelle suchen", suchen: { sucht = true }, objekte: nil)
                        .padding(.horizontal, Mass.rand)
                    oepnvLeiste
                } else if let p = platzierung {
                    Suchleiste(titel: "Ort oder Adresse suchen", suchen: { sucht = true }, objekte: nil)
                        .padding(.horizontal, Mass.rand)
                    Platzierungsleiste(p: p, zuruecknehmen: { platzierung = p.zuruecknehmen() }, abbrechen: { platzierung = nil }) { platzierungFertig(p) }
                } else {
                if let text = Sonderbereich.shared.leiste(stand: modell.stand, b: modell.bereich) {
                    Bereichsleiste(text: text, hinweis: Sonderbereich.shared.hinweis(b: modell.bereich)) {
                        if modell.bereich.name == "Paket" { _ = modell.lage.instanzWechseln(id: Sonderbereich.shared.zurueck(stand: modell.stand, vorher: modell.vorherigeInstanz)) }
                        modell.dauerhaftOffen = false
                    }
                }
                Suchleiste(suchen: { sucht = true }, objekte: modell.einsatzbetrieb ? { objekteOffen = true } : nil)
                    .padding(.horizontal, Mass.rand)
                }
                if let l = linienFilter, platzierung == nil {
                    Button {
                        live.linienFilter = nil
                        linienFilter = nil
                        liveStand += 1
                    } label: {
                        Label("Linie \(l)", systemImage: "xmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .accessibilityHint("Filter aufheben")
                }
                // Notruf-Leiste (rot), solange ein Notruf läuft: wer, und direkt hinführen
                if let notruf = modell.stand.fremderNotruf, platzierung == nil {
                    HStack {
                        Text("NOTRUF: \(notruf.data.spitzname)").font(.headline.weight(.bold))
                        Spacer()
                        Button("Hinführen") { hinfuehren(NavizielObjekt(objekt: KartenObjekt(art: .kraft, id: notruf.id))) }
                            .font(.headline.weight(.bold))
                            .buttonStyle(.plain)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .glassEffect(.regular.tint(.red), in: .capsule)
                    .padding(.horizontal, 22)
                    .accessibilityIdentifier("Notrufleiste")
                }
              }
              .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { obenHoehe = $0 }
            }
            .overlay(alignment: .bottomLeading) {
                // Tempo und Tempolimit (in Bewegung, auch ohne Navigation)
                if modell.navigator.stand == nil, verlauf == nil {
                    let kmh = modell.standort.aktuell.map { Int(max(0, $0.speed) * 3.6) }.flatMap { $0 >= 5 ? $0 : nil }
                    HStack(spacing: 8) {
                        if let kmh {
                            VStack(spacing: 0) {
                                Text("\(kmh)").font(.headline.weight(.bold)).monospacedDigit()
                                Text("km/h").font(.caption2)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .glassEffect(.regular, in: .rect(cornerRadius: 12))
                        }
                        if let t = tempolimitJetzt { Tempolimit(kmh: t) }
                    }
                    .padding(.leading, 22)
                    .padding(.bottom, 8)
                }
            }
            .task(id: modell.standort.aktuell?.timestamp) {
                // Straße unter dem eigenen Punkt (wie bisher)
                guard let o = modell.standort.aktuell, let api = modell.api else { return }
                if (try? await strassenAbfrage.aktualisieren(api: api, ort: GeoPunkt(lat: o.coordinate.latitude, lon: o.coordinate.longitude), jetztMs: jetztMs))?.boolValue == true {
                    ichStrasse = strassenAbfrage.strasse
                }
            }
            .task(id: modell.standort.aktuell?.timestamp) {
                guard let o = modell.standort.aktuell, let api = modell.api else { return }
                if o.speed * 3.6 < 5 && tempolimitJetzt == nil { return }
                if (try? await tempolimitAbfrage.aktualisieren(api: api, ort: GeoPunkt(lat: o.coordinate.latitude, lon: o.coordinate.longitude), jetztMs: jetztMs))?.boolValue == true {
                    tempolimitJetzt = tempolimitAbfrage.kmh.map { Int($0.int32Value) }
                }
            }
            .sheet(isPresented: $lageUebersicht) { LageUebersicht().presentationDetents([.medium, .large]) }
            .overlay(alignment: .topTrailing) {
                knopfspalte
            }
            .safeAreaInset(edge: .bottom) {
                untereLeiste
                .padding(.horizontal, Mass.rand)
                .padding(.bottom, Mass.abstand)
            }
            .sheet(isPresented: $objekteOffen) {
                ObjektlisteAnsicht { hinfuehren($0) }.presentationDetents([.fraction(0.94)])
            }
            .sheet(isPresented: $fahrzeugWahl) { FahrzeugWaehlen().presentationDetents([.medium, .large]) }
            .sheet(item: $fahrzeugBearbeitung) { b in FahrzeugEditor(bearbeitung: b) }
            .sheet(isPresented: $sucht) {
                Suche(live: liveAn ? live : nil) { suchergebnis($0) }
            }
            .sheet(item: $ortTreffer, onDismiss: { if plusOrt == nil { steuerung.markieren(nil) } }) { o in
                ortKarte(o)
                .presentationDetents([.fraction(0.28), .medium])
                .presentationBackgroundInteraction(.enabled)
            }
            .sheet(item: $auswahl) { a in
                Kurzuebersicht(objekt: a.objekt, live: live, tipp: tippPunkt, oepnvEinsteigen: { zielId in
                    auswahl = nil
                    let info = Kurzinfo.companion.fuer(stand: modell.stand, objekt: KartenObjekt(art: .ziel, id: zielId), jetztMs: jetztMs, ich: nil)
                    oepnvKarteOeffnen(OepnvZweckZielperson(zielId: zielId), bei: info?.ort)
                }) { k, info in kurzaktion(k, info, a) }
                .presentationDetents([.fraction(0.3), .medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            }
            .sheet(isPresented: $plus, onDismiss: { if platzierung == nil && editor == nil && neuesZiel == nil { plusOrt = nil; steuerung.markieren(nil) } }) {
                plusMenue
                    .presentationDetents([.medium, .large])
            }
            .sheet(item: $editor) { b in
                MarkierungsEditor(bearbeitung: b) { id in
                    platzierung = Platzierung(zweck: PlatzierungZweckVerschieben(markierungId: id), punkte: [])
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(item: $strecke) { a in StreckenEditor(auswahl: a) }
            .sheet(isPresented: $verlaufWahl) {
                VerlaufWaehlen { v in
                    verlaufWahl = false
                    verlauf = v
                    verlaufStelle = nil
                    verlaufLaden(v, Verlauf.companion.zeitraeume(jetztMs: jetztMs, mitternachtMs: mitternachtMs())[1])
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $verbindungenOffen) {
                VerbindungenAnsicht(
                    von: modell.standort.aktuell.map { GeoPunkt(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) },
                    nach: modell.navigator.stand?.route.last
                )
                .presentationDetents([.medium, .large])
            }
            .sheet(item: $neuesZiel) { n in
                ZielAnlegen(ziel: n.ziel)
            }
            .sheet(item: $fahrtAnsicht) { f in FahrtAnsicht(tripId: f.id, zweck: oepnvZweck) { oepnvKarteSchliessen() } }
            .sheet(item: $abfahrtenHalt) { h in
                AbfahrtenAnsicht(halt: h.halt, fertig: { oepnvKarteSchliessen() }) { trip in
                    abfahrtenHalt = nil
                    nachSchliessen { fahrtAnsicht = ZielansichtAuswahl(id: trip) }
                }
            }
            .task {
                // Spur-Markierungen laufend nachladen
                while !Task.isCancelled {
                    if let api = modell.api, (try? await modell.spuren.aktualisieren(api: api, stand: modell.stand, jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000)))?.boolValue == true {
                        spurenStand += 1
                    }
                    try? await Task.sleep(for: .seconds(10))
                }
            }
            .onChange(of: ebenen.verkehr) { _, an in steuerung.verkehr(an) }
            .task(id: ebenen) {
                while !Task.isCancelled {
                    if let api = modell.api, (try? await flaechen.aktualisieren(api: api, stand: modell.stand, ebenen: ebenen, jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000)))?.boolValue == true {
                        flaechenStand += 1
                    }
                    try? await Task.sleep(for: .milliseconds(Int(Lageflaechen.companion.TAKT_MS)))
                }
            }
            .alert(Platzierung.companion.SICHTUNG_FRAGE, isPresented: Binding(get: { sichtungsfrage != nil }, set: { if !$0 { sichtungsfrage = nil } }), presenting: sichtungsfrage) { e in
                Button(Platzierung.companion.SICHTUNG_JETZT) {
                    _ = modell.lage.markierungSichern(m: Platzierung.companion.sichtung(e: e, neu: true, jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000)), id: e.id)
                }
                Button(Platzierung.companion.SICHTUNG_BEHALTEN, role: .cancel) { _ = modell.lage.markierungSichern(m: e.markierung, id: e.id) }
            } message: { _ in
                Text(Platzierung.companion.SICHTUNG_TEXT)
            }
            .sheet(isPresented: $ebenenWahl) { KartenebenenAnsicht(ebenen: $ebenen).presentationDetents([.medium, .large]) }
            .task(id: liveAn ? liveAnstoss : -1) {
                guard liveAn else {
                    live.leeren()
                    live.linienFilter = nil
                    linienFilter = nil
                    liveStand += 1
                    return
                }
                while !Task.isCancelled {
                    if let b = steuerung.ausschnitt(), let api = modell.api {
                        try? await live.laden(api: api, sued: b.sued, west: b.west, nord: b.nord, ost: b.ost, zoom: b.zoom)
                        liveStand += 1
                    }
                    try? await Task.sleep(for: .milliseconds(Int(OepnvLive.companion.AKTUALISIEREN_MS)))
                }
            }
            .sheet(item: $zielansicht) { auswahl in
                NavigationStack {
                    Zielansicht(id: auswahl.id, aufKarte: {
                        zielansicht = nil
                        let info = Kurzinfo.companion.fuer(stand: modell.stand, objekt: KartenObjekt(art: .ziel, id: auswahl.id), jetztMs: jetztMs, ich: nil)
                        if let p = info?.ort { steuerung.zeigen(p, zoom: 17) }
                    }, standortSetzen: {
                        zielansicht = nil
                        platzierung = Platzierung(zweck: PlatzierungZweckZielOrt(zielId: auswahl.id), punkte: [])
                    }, hinfuehren: {
                        zielansicht = nil
                        hinfuehren(NavizielObjekt(objekt: KartenObjekt(art: .ziel, id: auswahl.id)))
                    }, oepnvEinsteigen: {
                        zielansicht = nil
                        let info = Kurzinfo.companion.fuer(stand: modell.stand, objekt: KartenObjekt(art: .ziel, id: auswahl.id), jetztMs: jetztMs, ich: nil)
                        oepnvKarteOeffnen(OepnvZweckZielperson(zielId: auswahl.id), bei: info?.ort)
                    })
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { zielansicht = nil } } }
                }
            }
            .onChange(of: auftrag?.id, initial: true) {
                guard let a = auftrag else { return }
                auftrag = nil
                if let was = a.was { anlegen(was) }
                if let ziel = a.ziel { hinfuehren(ziel) }
                if let z = a.oepnv {
                    let info = (z as? OepnvZweckZielperson).flatMap { Kurzinfo.companion.fuer(stand: modell.stand, objekt: KartenObjekt(art: .ziel, id: $0.zielId), jetztMs: jetztMs, ich: nil) }
                    oepnvKarteOeffnen(z, bei: info?.ort)
                }
            }
            .onChange(of: fokus?.id, initial: true) {
                guard let f = fokus else { return }
                let info = Kurzinfo.companion.fuer(stand: modell.stand, objekt: f.objekt, jetztMs: jetztMs, ich: nil)
                if let p = info?.ort { steuerung.zeigen(p, zoom: 17) }
                auswahl = f
                fokus = nil
            }
    }
}

/// Anlegen, das ein anderer Tab anstößt (z. B. „+“ in den Zielen).
struct Anlegeauftrag: Identifiable {
    let id = UUID()
    var was: (any Anlegbar)? = nil
    var ziel: (any Naviziel)? = nil
    var oepnv: (any OepnvZweck)? = nil
}

struct ZielansichtAuswahl: Identifiable {
    let id: String
}

struct LiveHaltAuswahl: Identifiable {
    let halt: LiveHalt
    var id: String { halt.stopId }
}

struct OrtAuswahl: Identifiable {
    let treffer: Suchtreffer
    var id: String { treffer.id }
}

struct KartenObjektAuswahl: Identifiable {
    let objekt: KartenObjekt
    var id: String { objekt.schluessel }
}

/// Kurzübersicht eines angetippten Objekts: Inhalt aus dem Kern (gleich wie auf Android), Aktionen als Knöpfe.
/// Kurzübersicht eines angetippten Objekts im Aufbau der bisherigen App: Kopfzeile mit Symbol, Titel und kleinen
/// runden Knöpfen (Hinführen blau, Bearbeiten, Schließen), darunter der Inhalt wie bisher: bei Zielen die ganze
/// Zielansicht, bei Fahndern, Fahrzeugen und Markierungen deren Abschnitte.
struct Kurzuebersicht: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let objekt: KartenObjekt
    var live: OepnvLive?
    var tipp: GeoPunkt? = nil
    var oepnvEinsteigen: ((String) -> Void)? = nil
    var aktion: (Kurzaktion, Kurzinfo) -> Void = { _, _ in }
    @State private var zielBearbeiten = 0

    /// Aktionen, die es in dieser Ausbaustufe schon gibt.
    private static let umgesetzt: Set<String> = ["Hinfuehren", "Bearbeiten", "Verschieben", "StandortSetzen", "Anrufen", "Details", "Verlauf"]

    var body: some View {
        let ich = modell.standort.aktuell.map { GeoPunkt(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }
        let jetzt = Int64(Date.now.timeIntervalSince1970 * 1000)
        if let info = (live?.kurzinfo(objekt: objekt, jetztMs: jetzt) ?? Kurzinfo.companion.fuer(stand: modell.stand, objekt: objekt, jetztMs: jetzt, ich: ich))
            .map({ Tippstelle.shared.ergaenzen(info: $0, stand: modell.stand, objekt: objekt, tipp: tipp, spuren: modell.spuren) }) {
            let knoepfe = Sonderbereich.shared.aktionen(stand: modell.stand, objekt: objekt, info: info, b: modell.bereich).filter { Self.umgesetzt.contains($0.name) }
            let k = { (name: String) in knoepfe.first { $0.name == name } }
            let istZiel = objekt.art == .ziel
            let kopf = Kurzkopf(symbol: info.symbol.sf, farbe: Color(hex: info.farbe), titel: info.titel, untertitel: info.untertitel,
                                hinfuehren: k("Hinfuehren").map { h -> () -> Void in { aktion(h, info) } },
                                bearbeiten: istZiel ? { zielBearbeiten += 1 } : k("Bearbeiten").map { b -> () -> Void in { aktion(b, info) } },
                                schliessen: { schliessen() })
            Group {
                if istZiel {
                    Zielansicht(id: objekt.id, aufKarte: { schliessen() },
                                standortSetzen: k("StandortSetzen").map { s -> () -> Void in { aktion(s, info) } },
                                oepnvEinsteigen: oepnvEinsteigen.map { f -> () -> Void in { f(objekt.id) } },
                                kurz: true, bearbeitenAnfrage: zielBearbeiten)
                } else {
                    List {
                        KurzInhalt(objekt: objekt, info: info, knoepfe: knoepfe, aktion: aktion)
                    }
                    .listSectionSpacing(.compact)
                }
            }
            .contentMargins(.top, 6, for: .scrollContent)
            .safeAreaInset(edge: .top, spacing: 0) { kopf }
        } else {
            ContentUnavailableView("Nicht mehr vorhanden", systemImage: "questionmark.circle")
        }
    }
}

/// Inhalt der Kurzübersicht (auch in der Kräfteliste) wie bisher: Anrufen, Profil bzw. Bild, die Abschnitte aus dem
/// Kern, weitere Aktionen und „Zuletzt geändert“.
struct KurzInhalt: View {
    @Environment(AppModell.self) private var modell
    let objekt: KartenObjekt
    let info: Kurzinfo
    let knoepfe: [Kurzaktion]
    let aktion: (Kurzaktion, Kurzinfo) -> Void

    /// Diese stehen in der Kopfzeile bzw. als eigener Knopf oben, nicht in der Liste.
    private static let oben: Set<String> = ["Hinfuehren", "Bearbeiten", "Anrufen"]
    private static let symbole = ["Verschieben": "arrow.up.and.down.and.arrow.left.and.right", "StandortSetzen": "mappin.and.ellipse",
                                  "Details": "info.circle", "Verlauf": "point.bottomleft.forward.to.point.topright.scurvepath"]

    var body: some View {
        let stand = modell.stand
        // Anrufen ganz oben, getrennt vom Rest (Hinführen über den blauen Knopf der Kopfzeile).
        if let anrufen = knoepfe.first(where: { $0.name == "Anrufen" }) {
            Section {
                Button { aktion(anrufen, info) } label: {
                    Label("Anrufen", systemImage: "phone.fill").font(.headline).frame(maxWidth: .infinity).frame(height: 44)
                }
                .buttonStyle(.glass).tint(.green).controlSize(.large)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }
        }
        kopfbereich(stand)
        let abschnitte = Self.abschnitte(info.zeilen)
        ForEach(abschnitte.indices, id: \.self) { i in
            let a = abschnitte[i]
            Section {
                ForEach(a.zeilen.indices, id: \.self) { j in zeile(a.zeilen[j]) }
                if a.titel.isEmpty, i == 0 { sichtungKnoepfe(stand) }
            } header: {
                if !a.titel.isEmpty { Text(a.titel) }
            } footer: {
                if let f = info.fussnoten[a.titel] { Text(f) }
            }
        }
        fahrzeugDerKraft(stand)
        let weitere = knoepfe.filter { !Self.oben.contains($0.name) }
        if !weitere.isEmpty {
            Section {
                ForEach(weitere.indices, id: \.self) { i in
                    Button(weitere[i].titel, systemImage: Self.symbole[weitere[i].name] ?? "circle") { aktion(weitere[i], info) }
                }
            }
        }
        let gesperrt = objekt.art == .markierung && (stand.markierungen[objekt.id].map { Sonderbereich.shared.gesperrt(stand: stand, m: $0.data, b: modell.bereich) } ?? false)
        if gesperrt || info.fusszeile != nil {
            Section {
                if gesperrt { Label(Sonderbereich.shared.GESPERRT_TEXT, systemImage: "lock.fill").font(.footnote).foregroundStyle(.secondary) }
                if let f = info.fusszeile { Text(f).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }

    private struct Abschnitt { let titel: String; var zeilen: [Kurzzeile] }

    /// Zeilen nach Abschnitt, in der Reihenfolge ihres ersten Auftretens.
    private static func abschnitte(_ zeilen: [Kurzzeile]) -> [Abschnitt] {
        var liste: [Abschnitt] = []
        for z in zeilen {
            if let i = liste.firstIndex(where: { $0.titel == z.abschnitt }) { liste[i].zeilen.append(z) } else { liste.append(Abschnitt(titel: z.abschnitt, zeilen: [z])) }
        }
        return liste
    }

    @ViewBuilder private func zeile(_ z: Kurzzeile) -> some View {
        if z.titel == Kurzinfo.companion.HAELT_A {
            Label { Text(z.titel) } icon: {
                Text("A").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                    .frame(width: 22, height: 22).background(Color.aPosition, in: .rect(cornerRadius: 6))
            }
            .foregroundStyle(Color.aPosition)
        } else if z.titel.isEmpty, z.wert == Kurzinfo.companion.ECHTZEIT {
            Label(z.wert, systemImage: "dot.radiowaves.left.and.right").font(.caption).foregroundStyle(Color.green)
        } else if z.titel.isEmpty, z.wert == Kurzinfo.companion.FAHRPLAN {
            Label(z.wert, systemImage: "calendar").font(.caption).foregroundStyle(Color.secondary)
        } else if z.titel.isEmpty, z.wert == Kurzinfo.companion.GESCHAETZT {
            Label(z.wert, systemImage: "questionmark.circle").font(.caption).foregroundStyle(Color.orange)
        } else if z.titel == Kurzinfo.companion.VERSCHWINDET, let bis = Int64(z.wert) {
            TimelineView(.periodic(from: .now, by: 1)) { k in
                LabeledContent(z.titel, value: Format.shared.countdown(bisMs: bis, jetztMs: Int64(k.date.timeIntervalSince1970 * 1000)))
                    .monospacedDigit()
            }
        } else if z.titel.isEmpty, z.wert == Kurzinfo.companion.KEIN_STANDORT {
            Text(z.wert).foregroundStyle(Color.secondary)
        } else if z.titel.isEmpty {
            Text(z.wert).textSelection(.enabled)
        } else if z.wert.isEmpty {
            Text(z.titel)
        } else if z.titel == "Kennzeichen" {
            LabeledContent(z.titel) { Text(z.wert).font(.body.monospaced().weight(.semibold)) }
        } else {
            LabeledContent(z.titel, value: z.wert)
        }
    }

    /// Profil des Fahnders, Bild und Einsatzschalter des Fahrzeugs, Symbolzeile der Markierung (wie bisher).
    @ViewBuilder private func kopfbereich(_ stand: LageStand) -> some View {
        switch objekt.art.schluessel {
        case "kraft":
            if let f = stand.fahnder[objekt.id]?.data {
                let aktiv = f.aktiv && stand.istOnline(fahnderId: objekt.id)
                Section {
                    HStack(spacing: 16) {
                        Kraftbild(spitzname: f.spitzname, foto: f.fotoBlob, groesse: 72, farbe: aktiv ? .green : .gray)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(f.spitzname).font(.title2.weight(.bold))
                            if !f.name.isEmpty { Text(f.name) }
                            if !f.dienststelle.isEmpty { Text(f.dienststelle).font(.subheadline).foregroundStyle(.secondary) }
                        }
                    }
                    .listRowBackground(Color.clear)
                }
                if stand.einsatz.a?.memberId == objekt.id, objekt.id == stand.ichId {
                    Section { Button("A abgeben", role: .destructive) { _ = modell.lage.aFreigeben() } }
                }
            }
        case "fahrzeug":
            if let v = stand.fahrzeuge[objekt.id] {
                if let foto = v.data.fotoBlob {
                    ServerBild(blobId: foto)
                        .frame(maxWidth: .infinity).frame(height: 190)
                        .clipShape(.rect(cornerRadius: 12))
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                Section {
                    Toggle("Im heutigen Einsatz", isOn: Binding(get: { stand.imEinsatz(fahrzeug: v) }, set: { _ = modell.lage.fahrzeugImEinsatz(fahrzeugId: v.id, aktiv: $0) }))
                }
            }
        case "markierung":
            Section {
                HStack(spacing: 14) {
                    markierungSymbol(stand.markierungen[objekt.id]?.data)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(info.titel).font(.title3.weight(.bold))
                        if !info.untertitel.isEmpty { Text(info.untertitel).font(.subheadline).foregroundStyle(.secondary) }
                    }
                }
                .listRowBackground(Color.clear)
            }
        default:
            EmptyView()
        }
    }

    /// Symbol wie bisher: Marker, Text und Haltestellen im Farbkreis, ÖPNV als Linienschild, Flächen und Räume als
    /// umrandetes Feld in der Farbe der Form.
    @ViewBuilder private func markierungSymbol(_ m: Markierung?) -> some View {
        let farbe = Color(hex: info.farbe)
        if let m, m.typ.istOepnv, let l = m.linie {
            Linienschild(name: l.ref, mode: l.typ, eigene: l.farbe, groesse: 20).frame(minWidth: 44, minHeight: 44)
        } else if m == nil || m?.typ == .marker || m?.typ == .text || m?.typ == .haltestellen {
            Image(systemName: info.symbol.sf)
                .font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(farbe, in: .circle)
        } else {
            RoundedRectangle(cornerRadius: 6)
                .fill(farbe.opacity(0.6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(farbe, lineWidth: 2))
                .frame(width: 44, height: 44)
        }
    }

    /// Fahndungsraum: neue Sichtung direkt aus der Übersicht (wie bisher „Jetzt“ und „Hier und jetzt“).
    @ViewBuilder private func sichtungKnoepfe(_ stand: LageStand) -> some View {
        if objekt.art == .markierung, let v = stand.markierungen[objekt.id], Markierungseditor.shared.zeigtSichtung(m: v.data),
           !Sonderbereich.shared.gesperrt(stand: stand, m: v.data, b: modell.bereich) {
            HStack {
                Button("Jetzt", systemImage: "clock.arrow.circlepath") { sichtung(v, hier: false) }
                if modell.standort.aktuell != nil {
                    Button("Hier und jetzt", systemImage: "location.fill") { sichtung(v, hier: true) }
                }
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
        }
    }

    private func sichtung(_ v: Versioniert<Markierung>, hier: Bool) {
        let jetzt = Int64(Date.now.timeIntervalSince1970 * 1000)
        var m = Markierungseditor.shared.sichtungVor(m: v.data, minuten: 0, jetztMs: jetzt)
        if hier, let p = modell.standort.aktuell {
            m = Platzierung.companion.verschieben(m: m, neu: GeoPunkt(lat: p.coordinate.latitude, lon: p.coordinate.longitude))
        }
        _ = modell.lage.markierungSichern(m: m, id: v.id)
    }

    /// Fahrzeug, in dem der Fahnder sitzt (wie bisher eigener Abschnitt).
    @ViewBuilder private func fahrzeugDerKraft(_ stand: LageStand) -> some View {
        if objekt.art == .kraft, let f = stand.fahnder[objekt.id]?.data, let v = stand.fahrzeugVon(f: f) {
            Section("Fahrzeug") {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(v.data.funkrufname).font(.headline)
                        if !v.data.bezeichnung.isEmpty { Text(v.data.bezeichnung).font(.subheadline).foregroundStyle(.secondary) }
                    }
                } icon: { Image(systemName: "car.fill").foregroundStyle(Color(hex: Farben.shared.KRAEFTE)) }
            }
        }
    }
}

/// Kopfzeile der Kurzübersicht: Symbol im Farbkreis, Titel und Untertitel, rechts kleine runde Glasknöpfe.
private struct Kurzkopf: View {
    let symbol: String
    let farbe: Color
    let titel: String
    let untertitel: String
    let hinfuehren: (() -> Void)?
    let bearbeiten: (() -> Void)?
    let schliessen: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.body.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(farbe.gradient, in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(titel).font(.headline).lineLimit(2).minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if !untertitel.isEmpty {
                    Text(untertitel).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 4)
            if let hinfuehren { RunderKnopf(symbol: "arrow.triangle.turn.up.right.diamond.fill", titel: "Hinführen", betont: true, aktion: hinfuehren) }
            if let bearbeiten { RunderKnopf(symbol: "pencil", titel: "Bearbeiten", aktion: bearbeiten) }
            RunderKnopf(symbol: "xmark", titel: "Schließen", aktion: schliessen)
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 4)
    }
}

/// Kleiner runder Glasknopf (44 Punkte Trefferfläche).
private struct RunderKnopf: View {
    let symbol: String
    let titel: String
    var betont = false
    let aktion: () -> Void

    var body: some View {
        Button(action: aktion) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(betont ? .white : .primary)
                .frame(width: 44, height: 44)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(betont ? .regular.tint(.blue).interactive() : .regular.interactive(), in: .circle)
        .accessibilityLabel(titel)
    }
}

/// Notrufknopf: auslösen erst nach 1,5 s Halten (Ring füllt sich), damit ein versehentlicher Tipp nichts auslöst.
/// Den eigenen Notruf beendet ein Tipp mit Rückfrage (gleich wie Android).
private struct SosKnopf: View {
    @Environment(AppModell.self) private var modell
    @State private var gedrueckt = false
    @State private var rueckfrage = false

    var body: some View {
        let eigen = modell.stand.eigenerNotruf
        Text(eigen ? "Ende" : "SOS")
            .font(.headline.weight(.heavy))
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .glassEffect(.regular.tint(.red).interactive(), in: .circle)
            .overlay {
                Circle()
                    .trim(from: 0, to: gedrueckt ? 1 : 0)
                    .stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 50, height: 50)
                    .animation(gedrueckt ? .linear(duration: 1.5) : .easeOut(duration: 0.15), value: gedrueckt)
            }
            .contentShape(.circle)
            .onTapGesture { if eigen { rueckfrage = true } }
            .onLongPressGesture(minimumDuration: 1.5, perform: {
                guard !eigen else { return }
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
                _ = modell.lage.notrufAusloesen()
            }, onPressingChanged: { gedrueckt = $0 && !eigen })
            .accessibilityLabel(eigen ? "Notruf beenden" : "Notruf, zum Auslösen 1,5 Sekunden halten")
            .accessibilityIdentifier("SOS")
            .confirmationDialog("Notruf beenden?", isPresented: $rueckfrage, titleVisibility: .visible) {
                Button("Beenden", role: .destructive) { _ = modell.lage.notrufBeenden() }
            }
    }
}

/// Lageübersicht (aus der Lageleiste): Einsatz, Funkkanal, A-Position und Erreichbarkeit der Kräfte mit Anrufen.
struct LageUebersicht: View {
    @Environment(AppModell.self) private var modell

    var body: some View {
        let stand = modell.stand
        let jetzt = Int64(Date.now.timeIntervalSince1970 * 1000)
        NavigationStack {
            List {
                Section {
                    let zeile = [stand.einsatz.funkkanal.map { "Kanal \($0)" }, stand.aHalter.map { "A: \($0.data.spitzname) (\(stand.fortbewegungText(f: $0.data)))" }].compactMap { $0 }.joined(separator: " · ")
                    Text(zeile.isEmpty ? "Kein Kanal, keine A" : zeile).foregroundStyle(.secondary)
                    if !stand.einsatz.hinweise.isEmpty { Text(stand.einsatz.hinweise) }
                }
                Section("Kräfte") {
                    ForEach(Kraefteansicht.shared.sortiert(stand: stand), id: \.id) { f in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.data.spitzname)
                                Text(Kraefteansicht.shared.status(stand: stand, f: f, jetztMs: jetzt)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if !f.data.telefon.isEmpty, f.id != stand.ichId, let url = URL(string: "tel:\(f.data.telefon.filter { !$0.isWhitespace })") {
                                Link(destination: url) { Image(systemName: "phone.fill") }
                                    .buttonStyle(.bordered).buttonBorderShape(.circle).tint(.green)
                            }
                        }
                    }
                }
            }
            .navigationTitle(stand.einsatz.titel.isEmpty ? (stand.aktuelleInstanz?.data.name ?? "Lage") : stand.einsatz.titel)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
