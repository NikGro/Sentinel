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
                // Wie bisher: in den Sonderbereichen (dauerhafte Orte, Pakete) kein Einsatzbetrieb, also keine Kräfte.
                if modell.einsatzbetrieb {
                    Tab("Kräfte", systemImage: "person.3", value: "kraefte") {
                        Kraefteliste(aufKarte: { objekt in
                            fokus = KartenObjektAuswahl(objekt: objekt)
                            tab = "lage"
                        }, hinfuehren: { objekt in
                            auftrag = Anlegeauftrag(ziel: NavizielObjekt(objekt: objekt))
                            tab = "lage"
                        })
                    }
                }
                Tab("Mehr", systemImage: "ellipsis", value: "mehr") { Mehr { hauptmenue = true } }
            }
            .onChange(of: modell.einsatzbetrieb) { _, an in if !an, tab == "kraefte" { tab = "lage" } }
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
    /// Wie bisher gemerkt (nur auf diesem Gerät): Kartenstil, 3D, Verkehr, Weg-Zeit, ausgeblendete Zielarten und Ebenen.
    @State private var ebenen = Kartenebenen.companion.ausText(text: UserDefaults.standard.string(forKey: "kartenebenen"))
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
    @State private var taktfahrzeug: Taktfahrzeug?
    // Verlauf und Spur-Markierungen
    @State private var verlauf: Verlaufsfenster?
    @State private var verlaufStand = 0
    @State private var verlaufPunkt: Verlaufspunkt?
    /// Suche aus der Leiste oben im Verlauf: öffnet aus dem Verlaufsfenster und verschiebt nur die Karte.
    @State private var verlaufSucht = false
    /// Zuletzt angetippte Stelle der Karte (für den Wert an der Stelle einer Linie oder Spur).
    @State private var tippPunkt: GeoPunkt?
    @State private var spurenStand = 0

    /// Standortverlauf öffnen (leer aus dem Plus-Menü) bzw. eine Spur hinzunehmen (aus der Kurzübersicht).
    private func verlaufOeffnen(_ v: Verlauf?) {
        let f = verlauf ?? Verlaufsfenster(erster: nil, zeitraum: Verlauf.companion.zeitraeume(jetztMs: jetztMs, mitternachtMs: mitternachtMs())[1])
        if let v { _ = f.hinzufuegen(v: v) }
        verlauf = f
        verlaufPunkt = nil
        verlaufLaden(einpassen: true)
    }

    private func verlaufLaden(einpassen: Bool = false) {
        verlaufStand += 1
        guard let f = verlauf, let api = modell.api else { return }
        Task {
            try? await f.laden(api: api)
            verlaufStand += 1
            if einpassen, let r = f.rahmen() { steuerung.einpassen(r) }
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
            nachSchliessen { verlaufOeffnen(nil) }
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

    /// Taktfahrzeug als eigenes ÖPNV-Fahrzeug sichern; liefert dessen Id.
    private func taktfahrzeugAnlegen(_ t: Taktfahrzeug) -> String? {
        guard let m = Markierungseditor.shared.fahrzeugAusTakt(stand: modell.stand, t: t) else { return nil }
        let id = Lage.companion.neueId()
        _ = modell.lage.markierungSichern(m: m, id: id)
        return id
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
            if let m = modell.stand.markierungen[a.objekt.id]?.data, m.typ == .verlauf {
                auswahl = nil
                verlauf = Verlaufsfenster.companion.ausMarkierung(stand: modell.stand, m: m, jetztMs: jetztMs)
                verlaufPunkt = nil
                verlaufLaden(einpassen: true)
                break
            }
            guard let v = Verlauf.companion.fuer(stand: modell.stand, o: a.objekt, titel: info.titel) else { break }
            auswahl = nil
            verlaufOeffnen(v)
        case "Anrufen":
            if let t = info.telefon, let url = URL(string: "tel:\(t.filter { !$0.isWhitespace })") { UIApplication.shared.open(url) }
        default:
            break
        }
    }

    private func suchergebnis(_ ergebnis: Suchergebnis) {
        // Beim Setzen eines Orts und auf der ÖPNV-Karte führt die Suche nur die Karte dorthin (Linien filtern).
        // Im Verlauf ebenso: die Suche verschiebt nur die Karte.
        if platzierung != nil || oepnvZweck != nil || verlauf != nil {
            switch ergebnis {
            case .ort(let treffer): steuerung.zeigen(treffer.punkt, zoom: 17)
            case .halt(let h): steuerung.zeigen(h.punkt, zoom: 17)
            case .objekt(_, let punkt): if let punkt { steuerung.zeigen(punkt, zoom: 17) }
            case .linie(let name): linieZeigen(name)
            case .navi(let ziel):
                if let z = Navizielaufloesung.shared.aufloesen(ziel: ziel, stand: modell.stand, jetztMs: jetztMs) { steuerung.zeigen(z.punkt, zoom: 17) }
            }
            return
        }
        switch ergebnis {
        case .navi(let ziel):
            hinfuehren(ziel)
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

    /// Suchtreffer bzw. gedrückter Ort wie bisher als Karte unten: Name, Ort, Schließen, „Hinführen“ und „Hier anlegen“,
    /// darunter die Straßenansicht.
    private func ortKarte(_ o: OrtAuswahl) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(o.treffer.titel).font(.headline).lineLimit(2)
                    if !o.treffer.untertitel.isEmpty { Text(o.treffer.untertitel).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 0)
                Button { ortSchliessen() } label: {
                    Image(systemName: "xmark").font(.subheadline.weight(.bold)).frame(width: 36, height: 36).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Schließen")
            }
            HStack(spacing: Mass.abstand) {
                if modell.einsatzbetrieb {
                    Button {
                        ortSchliessen()
                        hinfuehren(NavizielOrt(punkt: o.treffer.punkt, titel: o.treffer.titel))
                    } label: {
                        Label("Hinführen", systemImage: "arrow.triangle.turn.up.right.diamond.fill").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                }
                Button {
                    plusOrt = o.treffer.punkt
                    ortTreffer = nil
                    plus = true
                } label: {
                    Label("Hier anlegen", systemImage: "plus").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(.secondary)
            }
            .controlSize(.large)
            StrassenbildVorschau(ort: o.treffer.punkt)
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }

    private func ortSchliessen() {
        ortTreffer = nil
        steuerung.markieren(nil)
    }

    @ViewBuilder private var untereLeiste: some View {
        if let o = ortTreffer, modell.navigator.stand == nil, platzierung == nil, oepnvZweck == nil {
            ortKarte(o)
        } else if oepnvZweck != nil, let a = oepnvAuswahl {
            OepnvAuswahlKarte(auswahl: a, live: live, zweck: oepnvZweck, waehlen: { oepnvAuswahl = $0 }, fertig: { oepnvKarteSchliessen() })
        } else if oepnvZweck != nil, live.zuGross {
            // Wie bisher: Hinweis als Karte unten, wenn der Ausschnitt zu groß ist.
            VStack(alignment: .leading, spacing: 4) {
                Label("Zum Anzeigen der Fahrzeuge näher heranzoomen.", systemImage: "plus.magnifyingglass").font(.subheadline)
                Text(OepnvZweckCompanion.shared.QUELLE).font(.caption2).foregroundStyle(.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: 22))
        } else if oepnvZweck != nil {
            Text(OepnvZweckCompanion.shared.QUELLE)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .glassEffect(.regular, in: .capsule)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if verlauf != nil {
            // Der Verlauf hat wie bisher sein eigenes Fenster von unten.
            EmptyView()
        } else if let n = modell.navigator.stand {
            // Wie bisher: unter der Navi-Leiste bleibt die Lageleiste.
            VStack(spacing: Mass.abstand) {
                naviLeiste(n)
                if modell.einsatzbetrieb { Lageleiste { lageUebersicht = true } }
            }
        } else if platzierung == nil, let text = Sonderbereich.shared.leiste(stand: modell.stand, b: modell.bereich) {
            // Sonderbereich wie bisher: unten statt Fortbewegung, A und Lageleiste.
            Bereichsleiste(text: text, hinweis: Sonderbereich.shared.hinweis(b: modell.bereich), paket: modell.bereich.name == "Paket") {
                if modell.bereich.name == "Paket" { _ = modell.lage.instanzWechseln(id: Sonderbereich.shared.zurueck(stand: modell.stand, vorher: modell.vorherigeInstanz)) }
                modell.dauerhaftOffen = false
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

    /// Gezeigte Spuren als Objekt speichern; der Verlauf schließt, das Objekt bleibt für alle auf der Karte.
    private func verlaufAufKarteLegen(_ f: Verlaufsfenster) {
        guard let m = f.alsMarkierung(jetztMs: jetztMs, ebeneId: Sonderbereich.shared.zielEbene(stand: modell.stand, b: modell.bereich)) else { return }
        _ = modell.lage.markierungSichern(m: m, id: Lage.companion.neueId())
        modell.meldung = Meldung(titel: Verlaufsfenster.companion.UEBERNOMMEN, text: Verlaufsfenster.companion.UEBERNOMMEN_TEXT,
                                 dringlichkeit: .hinweis, objekt: nil, ort: nil, kennung: "verlauf")
        verlaufSchliessen()
    }

    private func verlaufSchliessen() {
        verlauf = nil
        verlaufPunkt = nil
        verlaufStand += 1
        steuerung.markieren(nil)
    }

    private func naviLeiste(_ n: Navistand) -> some View {
        let sonder = Binding<Bool>(get: { sonderrechte }, set: { neu in
            sonderrechte = neu
            hinfuehren(n.ziel)
        })
        let stand = modell.stand
        let imOepnv: Bool = Navizielaufloesung.shared.oepnvFahrzeug(ziel: n.ziel, stand: stand) != nil
        let art: Fortbewegung = stand.ich?.data.fortbewegung ?? .fahrzeug
        let hinweis = Ueberschlag.shared.hinweis(stand: stand)
        return NaviLeisteUnten(n: n, sonderrechte: sonder, modusWaehlen: { hinfuehren($0) }, zielImOepnv: imOepnv,
                               ueberschlagHinweis: hinweis, routing: stand.routing, fortbewegung: art,
                               fortbewegungWaehlen: { naviFortbewegung($0, n) }, beenden: naviBeenden)
    }

    /// Knöpfe am rechten Rand: SOS, Standort/Kompass, Kartenstil, Ebenen, A-Position zeigen, Hinzufügen.
    private var knopfspalte: some View {
        // Beim Platzieren und auf der ÖPNV-Karte nur SOS und Kompass, sonst (auch in der Navigation) alle Knöpfe.
        // Im Verlauf wie bisher nur Kompass und „Ganze Spur zeigen“, damit die Spuren frei bleiben.
        let voll = oepnvZweck == nil && platzierung == nil && ortTreffer == nil && verlauf == nil
        return VStack(spacing: Mass.abstand) {
            if modell.einsatzbetrieb { SosKnopf() }
            GlassEffectContainer(spacing: Mass.abstand) {
                VStack(spacing: Mass.abstand) {
                    KompassKnopf(angeheftet: steuerung.anheftung != .frei, richtung: steuerung.richtung) {
                        steuerung.anheftenUmschalten(ort: modell.standort.aktuell)
                    }
                    if let f = verlauf {
                        Rundknopf(titel: "Ganze Spur zeigen", symbol: "arrow.up.left.and.arrow.down.right") {
                            if let r = f.rahmen() { steuerung.einpassen(r) }
                        }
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
                if let st = verlauf?.stelle(p: punkt, toleranzMeter: 60), let titel = st.first as String?, let stelle = st.second {
                    // Angetippte Stelle der Spur: Werte oben im Verlaufsfenster
                    verlaufPunkt = Verlaufspunkt(titel: titel, stelle: stelle); steuerung.markieren(stelle.punkt)
                }
            },
                  beiLangemDruck: { punkt in
                      guard platzierung == nil, modell.navigator.stand == nil else { return }
                      steuerung.markieren(punkt)
                      Task { ortTreffer = OrtAuswahl(treffer: try await Ortsauswahl.shared.aufloesen(api: modell.api, p: punkt)) }
                  },
                  live: liveAn ? live : nil, liveStand: liveStand, beiKameraRuhe: { if liveAn { liveAnstoss += 1 } },
                  spurenJson: { let _ = (spurenStand, verlaufStand); return modell.spuren.geoJsonMit(stand: modell.stand, fenster: verlauf) }(),
                  wegZeitJson: { let _ = flaechenStand; return flaechen.wegZeitGeoJson() }(),
                  bestreifungJson: { let _ = flaechenStand; return flaechen.bestreifungGeoJson(jetztMs: jetztMs) }(),
                  ebenen: ebenen, ichStrasse: ichStrasse) {
            if oepnvZweck != nil {
                oepnvAntippen($0)
            } else if $0.art.schluessel == "oepnv" {
                // Im Takt eingeblendetes Fahrzeug: wie bisher Rückfrage, ob es als eigenes Fahrzeug angelegt wird.
                taktfahrzeug = Markierungseditor.shared.taktfahrzeug(stand: modell.stand, id: $0.id)
            } else {
                auswahl = KartenObjektAuswahl(objekt: $0)
            }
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
                    OepnvSuchfeld(
                        live: live, stand: liveStand, filter: linienFilter,
                        nahe: { steuerung.ausschnitt().map { GeoPunkt(lat: ($0.sued + $0.nord) / 2, lon: ($0.west + $0.ost) / 2) } },
                        linie: { linieZeigen($0) },
                        halt: { steuerung.zeigen($0, zoom: 16) },
                        zuruecksetzen: {
                            live.linienFilter = nil
                            linienFilter = nil
                            liveStand += 1
                        }
                    )
                    .padding(.horizontal, Mass.rand)
                    oepnvLeiste
                } else if let p = platzierung {
                    Suchleiste(titel: "Ort oder Adresse suchen", suchen: { sucht = true }, objekte: nil)
                        .padding(.horizontal, Mass.rand)
                    Platzierungsleiste(p: p, zuruecknehmen: { platzierung = p.zuruecknehmen() }, abbrechen: { platzierung = nil }) { platzierungFertig(p) }
                } else if verlauf != nil {
                    // Verlauf: nur die Suchleiste (verschiebt die Karte); geschlossen wird unten.
                    Suchleiste(titel: "Ort oder Straße suchen", suchen: { verlaufSucht = true }, objekte: nil)
                        .padding(.horizontal, Mass.rand)
                } else {
                Suchleiste(suchen: { sucht = true }, objekte: modell.einsatzbetrieb ? { objekteOffen = true } : nil)
                    .padding(.horizontal, Mass.rand)
                }
                if let l = linienFilter, platzierung == nil, oepnvZweck == nil {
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
                // Notrufleiste wie bisher: rot, „SOS: Name“ bzw. „Ihr Notruf läuft“, seit wann, Hinführen bzw. Beenden.
                if let sos = modell.stand.einsatz.sos, platzierung == nil, modell.einsatzbetrieb {
                    Notrufleiste(memberId: sos.memberId, seit: sos.seit, hinfuehren: {
                        sonderrechte = true
                        hinfuehren(NavizielObjekt(objekt: KartenObjekt(art: .kraft, id: sos.memberId)))
                    })
                    .padding(.horizontal, Mass.rand)
                }
              }
              .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { obenHoehe = $0 }
            }
            .overlay(alignment: .bottomLeading) {
                // Tempo wie bisher, wenn angeheftet; das Tempolimit, sobald es für die Straße bekannt ist.
                if modell.navigator.stand == nil, verlauf == nil {
                    HStack(spacing: Mass.abstand) {
                        if steuerung.anheftung != .frei, let o = modell.standort.aktuell, o.speed >= 0 { Tempoanzeige(meterJeSekunde: o.speed) }
                        if let t = tempolimitJetzt { Tempolimit(kmh: t) }
                    }
                    .padding(.leading, Mass.rand)
                    .padding(.bottom, Mass.abstand)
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
            .sheet(isPresented: $lageUebersicht) { LageUebersicht() }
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
            .sheet(item: $auswahl) { a in
                NavigationStack {
                    Kurzuebersicht(objekt: a.objekt, live: live, tipp: tippPunkt, oepnvEinsteigen: { zielId in
                        auswahl = nil
                        let info = Kurzinfo.companion.fuer(stand: modell.stand, objekt: KartenObjekt(art: .ziel, id: zielId), jetztMs: jetztMs, ich: nil)
                        oepnvKarteOeffnen(OepnvZweckZielperson(zielId: zielId), bei: info?.ort)
                    }, fahrzeugLink: true) { k, info in kurzaktion(k, info, a) }
                    .toolbar(.hidden, for: .navigationBar)
                    // Wie bisher: Fahrzeug des Fahnders öffnet die Fahrzeugansicht im selben Fenster.
                    .navigationDestination(for: FahrzeugWahl.self) { w in
                        FahrzeugDetail(id: w.id) {
                            auswahl = nil
                            hinfuehren(NavizielObjekt(objekt: KartenObjekt(art: .fahrzeug, id: w.id)))
                        }
                        .toolbar(.visible, for: .navigationBar)
                    }
                }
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
            // Verlauf: Fenster von unten wie die Kurzübersicht; die Karte bleibt darüber bedienbar.
            .sheet(isPresented: Binding(get: { verlauf != nil && auswahl == nil && editor == nil },
                                        set: { if !$0, verlauf != nil, auswahl == nil, editor == nil { verlaufSchliessen() } })) {
                if let f = verlauf {
                    VerlaufFenster(fenster: f, stand: verlaufStand, punkt: verlaufPunkt, sucht: $verlaufSucht, suchergebnis: { suchergebnis($0) },
                                   geaendert: { verlaufLaden() },
                                   punktSchliessen: { verlaufPunkt = nil; steuerung.markieren(nil) },
                                   aufKarteLegen: { verlaufAufKarteLegen(f) }, schliessen: { verlaufSchliessen() })
                    .presentationDetents([.fraction(0.3), .medium, .large])
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                }
            }
            .sheet(isPresented: $verbindungenOffen) {
                VerbindungenAnsicht(
                    von: modell.standort.aktuell.map { GeoPunkt(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) },
                    nach: modell.navigator.stand?.route.last
                )
                .presentationDetents([.medium, .large])
            }
            .sheet(item: $neuesZiel) { n in
                NavigationStack { ZielEditor(id: n.zielId, neu: n.ziel) }
            }
            .confirmationDialog(taktfahrzeug?.titel ?? "", isPresented: Binding(get: { taktfahrzeug != nil }, set: { if !$0 { taktfahrzeug = nil } }),
                                titleVisibility: .visible, presenting: taktfahrzeug) { t in
                Button("Als ÖPNV-Fahrzeug anlegen") { _ = taktfahrzeugAnlegen(t) }
                Button("Hinführen") {
                    if let id = taktfahrzeugAnlegen(t) { hinfuehren(NavizielObjekt(objekt: KartenObjekt(art: .markierung, id: id))) }
                }
            } message: { t in
                Text(t.hinweis)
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
            .onChange(of: ebenen.alsText()) { _, text in UserDefaults.standard.set(text, forKey: "kartenebenen") }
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
            .onChange(of: modell.stand.einsatz.sos?.memberId) { _, neu in
                // Wie bisher: beim Notruf eines anderen sofort mit Sonderrechten hinführen.
                guard let neu, neu != modell.stand.ichId, modell.einsatzbetrieb else { return }
                sonderrechte = true
                hinfuehren(NavizielObjekt(objekt: KartenObjekt(art: .kraft, id: neu)))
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
    /// Fahrzeug eines Fahnders öffnet die Fahrzeugansicht (wie bisher, auch auf der Karte).
    var fahrzeugLink = false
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
                        KurzInhalt(objekt: objekt, info: info, knoepfe: knoepfe, fahrzeugLink: fahrzeugLink, aktion: aktion)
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
    @Environment(\.dismiss) private var schliessen
    let objekt: KartenObjekt
    let info: Kurzinfo
    let knoepfe: [Kurzaktion]
    /// In der Kräfteliste: Fahrzeug des Fahnders öffnet die Fahrzeugansicht (wie bisher).
    var fahrzeugLink = false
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
                if a.titel == Kurzinfo.companion.VERLAUF, let v = verlaufKnopf {
                    Button(Kurzinfo.companion.IM_VERLAUF_OEFFNEN, systemImage: "point.bottomleft.forward.to.point.topright.scurvepath") { aktion(v, info) }
                }
            } header: {
                if !a.titel.isEmpty, !Kurzinfo.companion.OHNE_UEBERSCHRIFT.contains(a.titel) { Text(a.titel) }
            } footer: {
                if let f = info.fussnoten[a.titel] { Text(f) }
            }
        }
        fahrzeugDerKraft(stand)
        // Fotos und Dateien der Markierung zum Ansehen (wie bisher).
        if objekt.art == .markierung, let m = stand.markierungen[objekt.id]?.data, !m.anhaenge.isEmpty {
            Section("Fotos und Dateien") {
                AnhangListe(anhaenge: m.anhaenge, nurAnsehen: true, hinzufuegen: { _ in }, entfernen: { _ in })
            }
        }
        let weitere = knoepfe.filter { !Self.oben.contains($0.name) && !(verlaufKnopf != nil && $0.name == "Verlauf") }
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

    /// Objekt „Verlauf …“: „Im Verlauf öffnen“ steht im Abschnitt Standortverlauf statt unten.
    private var verlaufKnopf: Kurzaktion? {
        guard objekt.art == .markierung, modell.stand.markierungen[objekt.id]?.data.typ == .verlauf else { return nil }
        return knoepfe.first { $0.name == "Verlauf" }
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
            // Wie bisher direkt darunter im Abschnitt Status, nur für die eigene A-Position; schließt danach.
            if objekt.art == .kraft, objekt.id == modell.stand.ichId {
                Button("A abgeben", role: .destructive) {
                    _ = modell.lage.aFreigeben()
                    schliessen()
                }
            }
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
        } else if z.wert.isEmpty, let sym = z.symbol {
            Label(z.titel, systemImage: sym.sf)
        } else if z.wert.isEmpty, z.abschnitt == "Alarm" {
            Label(z.titel, systemImage: "questionmark")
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
                if fahrzeugLink {
                    NavigationLink(value: FahrzeugWahl(id: v.id)) { FahrzeugZeile(v: v) }
                } else {
                    FahrzeugZeile(v: v)
                }
            }
        }
    }
}

/// Kopfzeile der Kurzübersicht: Symbol im Farbkreis, Titel und Untertitel, rechts kleine runde Glasknöpfe.
struct Kurzkopf: View {
    let symbol: String
    let farbe: Color
    let titel: String
    let untertitel: String
    let hinfuehren: (() -> Void)?
    let bearbeiten: (() -> Void)?
    let schliessen: () -> Void
    /// Blauer Plusknopf, z. B. „Auf die Karte legen“ im Standortverlauf.
    var plus: (() -> Void)? = nil
    var plusTitel = ""
    var plusAktiv = true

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
            if let plus { RunderKnopf(symbol: "plus", titel: plusTitel, betont: true, aktion: plus).disabled(!plusAktiv).opacity(plusAktiv ? 1 : 0.4) }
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
        .glassEffect(betont ? .regular.tint(.accentColor).interactive() : .regular.interactive(), in: .circle)
        .accessibilityLabel(titel)
    }
}

/// Notrufknopf wie bisher: 1,5 Sekunden halten (weißer Ring füllt sich innen, Knopf wächst), ein kurzer Tipp erklärt
/// das; läuft der eigene Notruf, beendet ein Tipp ihn nach Rückfrage.
private struct SosKnopf: View {
    @Environment(AppModell.self) private var modell
    @State private var haelt = false
    @State private var fortschritt = 0.0
    @State private var hinweis = false
    @State private var rueckfrage = false
    @State private var takt: Task<Void, Never>?
    @State private var ausgeloestUm = Date.distantPast
    private static let halteSekunden = 1.5

    var body: some View {
        let eigen = modell.stand.eigenerNotruf
        Text("SOS")
            .font(.system(size: 13, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: Mass.knopf, height: Mass.knopf)
            .glassEffect(.regular.tint(eigen ? .red : .red.opacity(0.8)), in: .circle)
            .overlay {
                Circle()
                    .trim(from: 0, to: fortschritt)
                    .stroke(.white, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(4)
                    .opacity(fortschritt > 0 ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .scaleEffect(haelt ? 1.18 : 1)
            .animation(.snappy, value: haelt)
            .contentShape(.circle)
            .onLongPressGesture(minimumDuration: Self.halteSekunden, maximumDistance: 30) {
                takt?.cancel()
                haelt = false
                fortschritt = 0
                if !modell.stand.eigenerNotruf {
                    ausgeloestUm = .now
                    _ = modell.lage.notrufAusloesen()
                }
            } onPressingChanged: { an in
                guard !modell.stand.eigenerNotruf else { return }
                haelt = an
                takt?.cancel()
                if an {
                    let start = Date.now
                    takt = Task {
                        while !Task.isCancelled {
                            fortschritt = min(1, Date.now.timeIntervalSince(start) / Self.halteSekunden)
                            try? await Task.sleep(for: .milliseconds(30))
                        }
                    }
                } else {
                    withAnimation(.snappy) { fortschritt = 0 }
                }
            }
            .simultaneousGesture(TapGesture().onEnded {
                guard Date.now.timeIntervalSince(ausgeloestUm) > 1.5 else { return }
                if modell.stand.eigenerNotruf { rueckfrage = true } else if fortschritt < 1 { hinweis = true }
            })
            .sensoryFeedback(.impact(weight: .heavy), trigger: haelt) { _, jetzt in jetzt }
            .alert("Gedrückt halten", isPresented: $hinweis) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Zum Auslösen des Notrufs den Knopf 1,5 Sekunden gedrückt halten. Alle Kräfte werden dann mit Sonderrechten zu Ihnen geführt.")
            }
            .alert("Notruf beenden?", isPresented: $rueckfrage) {
                Button("Weiter Notruf", role: .cancel) {}
                Button("Beenden", role: .destructive) { _ = modell.lage.notrufBeenden() }
            } message: {
                Text("Die Navigation der anderen Kräfte zu Ihnen läuft weiter, bis sie sie selbst beenden.")
            }
            .accessibilityLabel(eigen ? "Notruf läuft, beenden" : "Notruf, gedrückt halten")
            .accessibilityIdentifier("SOS")
    }
}

/// Roter Balken, solange ein Notruf läuft (wie bisher).
private struct Notrufleiste: View {
    @Environment(AppModell.self) private var modell
    /// Wer den Notruf ausgelöst hat und seit wann (ms).
    let memberId: String
    let seit: Int64
    let hinfuehren: () -> Void

    var body: some View {
        let stand = modell.stand
        let eigen = memberId == stand.ichId
        let name = stand.fahnder[memberId]?.data.spitzname ?? "Unbekannt"
        let fuehrtSchon = (modell.navigator.stand?.ziel as? NavizielObjekt)?.objekt.id == memberId
        HStack(spacing: 10) {
            Image(systemName: "sos.circle.fill").font(.title2)
            VStack(alignment: .leading, spacing: 1) {
                Text(eigen ? "Ihr Notruf läuft" : "SOS: \(name)").font(.subheadline.weight(.bold))
                Text("seit \(Date(timeIntervalSince1970: Double(seit) / 1000).formatted(date: .omitted, time: .shortened))").font(.caption).opacity(0.85)
            }
            Spacer(minLength: 0)
            if eigen {
                knopf("Beenden") { _ = modell.lage.notrufBeenden() }
            } else if !fuehrtSchon {
                knopf("Hinführen", aktion: hinfuehren)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .frame(minHeight: Mass.knopf)
        .background(Color.red, in: .rect(cornerRadius: Mass.knopf / 2))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("Notrufleiste")
    }

    private func knopf(_ titel: String, aktion: @escaping () -> Void) -> some View {
        Button(titel, action: aktion)
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.white.opacity(0.25), in: .capsule)
    }
}

/// Aktuelle Geschwindigkeit, rund wie in einer Navi-App (wie bisher).
struct Tempoanzeige: View {
    let meterJeSekunde: Double

    var body: some View {
        let kmh = Int((meterJeSekunde * 3.6).rounded())
        VStack(spacing: -2) {
            Text("\(kmh)").font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
            Text("km/h").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
        }
        .frame(width: Mass.knopf, height: Mass.knopf)
        .glassEffect(.regular, in: .circle)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(kmh) Kilometer pro Stunde")
    }
}

/// Lageübersicht (aus der Lageleiste): Einsatz, Funkkanal, A-Position und Erreichbarkeit der Kräfte mit Anrufen.
struct LageUebersicht: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    @State private var kanalOffen = false
    @State private var hinweiseOffen = false

    var body: some View {
        let stand = modell.stand
        let e = stand.einsatz
        NavigationStack {
            List {
                Section("Einsatz") {
                    LabeledContent("Lage") { Text(stand.aktuelleInstanz?.data.name ?? "–") }
                    Button { kanalOffen = true } label: {
                        LabeledContent {
                            Text(e.funkkanal ?? "nicht gesetzt").monospacedDigit()
                        } label: {
                            Label("Funkkanal", systemImage: "antenna.radiowaves.left.and.right")
                        }
                    }
                    .tint(.primary)
                    if !e.hinweise.isEmpty { Text(e.hinweise).font(.callout) }
                    Button("Titel und Hinweise bearbeiten", systemImage: "square.and.pencil") { hinweiseOffen = true }
                }
                Section("A-Position") {
                    if let a = stand.aHalter, let seit = e.a?.seit {
                        LabeledContent(stand.beschriftung(f: a.data)) {
                            Text("seit \(Date(timeIntervalSince1970: Double(seit) / 1000).formatted(date: .omitted, time: .shortened))")
                        }
                        if a.data.fortbewegung == .oepnv, let l = a.data.oepnv {
                            Label("\(l.linie) Richtung \(l.richtung)", systemImage: "tram.fill")
                            ForEach(Array(e.ueberschlagen.naechste.enumerated()), id: \.offset) { i, halt in
                                HStack {
                                    Text("\(i + 1).").monospacedDigit().foregroundStyle(.secondary)
                                    Text(halt.name)
                                    Spacer()
                                    let zugewiesen = e.ueberschlagen.zuweisungen.filter { $0.value == halt }.compactMap { z in stand.kraefte.first(where: { k in k.id == z.key })?.data.spitzname }
                                    if !zugewiesen.isEmpty {
                                        Text(zugewiesen.joined(separator: ", ")).font(.caption).foregroundStyle(.green)
                                    }
                                }
                            }
                        }
                    } else {
                        Text("Niemand hält die A-Position.").foregroundStyle(.secondary)
                    }
                }
                Section("Kräfte") {
                    ForEach(Kraefteansicht.shared.sortiert(stand: stand), id: \.id) { f in
                        HStack(spacing: 12) {
                            Kraftbild(spitzname: f.data.spitzname, foto: f.data.fotoBlob, groesse: 36,
                                      farbe: stand.istOnline(fahnderId: f.id) && f.data.aktiv ? .green : .gray)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.data.spitzname).font(.body.weight(.semibold))
                                Text(f.data.aktiv ? stand.fortbewegungText(f: f.data) : "Ruhemodus").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if !f.data.telefon.isEmpty, f.id != stand.ichId, let url = URL(string: "tel:\(f.data.telefon.filter { !$0.isWhitespace })") {
                                Link(destination: url) { Image(systemName: "phone.fill") }
                                    .buttonStyle(.bordered).buttonBorderShape(.circle).tint(.green)
                                    .accessibilityLabel("\(f.data.spitzname) anrufen")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Lageübersicht")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { schliessen() } } }
            .sheet(isPresented: $kanalOffen) { FunkkanalEditor(aktuell: e.funkkanal).presentationDetents([.height(260)]) }
            .sheet(isPresented: $hinweiseOffen) { EinsatzhinweiseEditor(titel: e.titel, hinweise: e.hinweise) }
        }
    }
}

/// Funkkanal setzen wie bisher: 1 bis 5 Ziffern.
struct FunkkanalEditor: View {
    let aktuell: String?
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    @State private var text = ""
    @FocusState private var fokus: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Kanal", text: $text)
                        .keyboardType(.numberPad)
                        .font(.title2.monospacedDigit())
                        .focused($fokus)
                        .onChange(of: text) { _, neu in text = String(neu.filter(\.isNumber).prefix(5)) }
                } footer: {
                    Text("1 bis 5 Ziffern. Gilt für alle und wird in jeder Ansicht angezeigt.")
                }
            }
            .navigationTitle("Funkkanal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Setzen") {
                        _ = modell.lage.funkkanalSetzen(kanal: text.isEmpty ? nil : text)
                        schliessen()
                    }
                }
            }
            .onAppear { text = aktuell ?? ""; fokus = true }
        }
    }
}

/// Einsatzhinweise wie bisher (der Titel bleibt erhalten).
struct EinsatzhinweiseEditor: View {
    let titel: String
    @State var hinweise: String
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        NavigationStack {
            Form {
                Section("Einsatzhinweise") {
                    TextField("Auftrag, Treffpunkt, Eigensicherung …", text: $hinweise, axis: .vertical).lineLimit(5...14).leerbar($hinweise)
                }
            }
            .navigationTitle("Einsatzinformationen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        _ = modell.lage.lageSetzen(titel: String(titel.prefix(80)), hinweise: String(hinweise.prefix(4000)))
                        schliessen()
                    }
                }
            }
        }
    }
}
