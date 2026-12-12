import Foundation
import MapKit
import Testing
@testable import Sentinel

struct CallsignTests {
    @Test(arguments: [("P 35/24", "P 35/24"), ("p35/657", "P 35/657"), ("  flo 1/2 ", "FLO 1/2"), ("Ä 123/456", "Ä 123/456")])
    func normalisiertGueltigeRufnamen(input: String, expected: String) {
        #expect(Callsign.normalize(input) == expected)
    }

    @Test(arguments: ["", "P 3524", "ABCD 1/2", "P 1234/1", "P 35/1234", "35/24", "P  35/24", "P 35/24 x"])
    func lehntUngueltigeRufnamenAb(input: String) {
        #expect(Callsign.normalize(input) == nil)
    }

    @Test func funkkanalHatEinsBisFuenfZiffern() {
        #expect(RadioChannel.isValid("1"))
        #expect(RadioChannel.isValid("47110"))
        #expect(!RadioChannel.isValid(""))
        #expect(!RadioChannel.isValid("123456"))
        #expect(!RadioChannel.isValid("12a"))
    }
}

struct TargetTests {
    @Test func alterWirdAusGeburtsdatumBerechnet() throws {
        var target = Target()
        target.geburtsdatum = "1990-11-16"
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        let dayBefore = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 15, hour: 12)))
        let birthday = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 16, hour: 12)))
        #expect(target.age(at: dayBefore) == 35)
        #expect(target.age(at: birthday) == 36)
        #expect(Target().age() == nil)
    }

    @Test func geburtsdatumAlsText() throws {
        let date = try #require(Target.parseBirthDate("4.5.1990"))
        var target = Target()
        target.birthDate = date
        #expect(target.geburtsdatum == "1990-05-04")
        #expect(target.birthDateText == "04.05.1990")
        #expect(Target.parseBirthDate("04051990") != nil)
        #expect(Target.parseBirthDate("31.02.1990") == nil)
        #expect(Target.parseBirthDate("") == nil)
        #expect(Target.parseBirthDate("01.01.2999") == nil)
    }

    @Test func freitexteUndFotosWerdenZusammengefuehrt() {
        var target = Target()
        target.merkmale = "groß"
        target.hinweise = "bewaffnet"
        target.fotoBlob = "a"
        target.fahrzeugFotoBlob = "b"
        target.normalize()
        #expect(target.hinweise == "Merkmale: groß\n\nHinweise: bewaffnet")
        #expect(target.merkmale.isEmpty)
        #expect(target.anhaenge.map(\.blobId) == ["a", "b"])
        #expect(target.fotoBlob == "a")
        #expect(target.fahrzeugFotoBlob == nil)
    }

    @Test func anzeigenameFaelltAufPlatzhalterZurueck() {
        #expect(Target().displayName == "Unbekannte Person")
        #expect(Target(vorname: "Max", nachname: "Muster").displayName == "Max Muster")
        #expect(Target(art: .fahrzeug, bezeichnung: "BMW").displayName == "BMW")
        #expect(Target(art: .objekt).displayName == "Zielobjekt")
    }
}

struct WireCodecTests {
    @Test func dekodiertSnapshot() throws {
        let json = """
        {"t":"snapshot","self":{"id":"g1","role":"fahnder"},"server":{"version":"0.2.0","routing":true},"online":["g1"],
         "members":[{"id":"g1","rev":2,"updatedAt":1763190000000,"updatedBy":"g1","data":{"name":"Test","spitzname":"Falke","dienststelle":"PK 35","telefon":"","fotoBlob":null,"aktiv":true,"fortbewegung":"oepnv","fahrzeugId":null,"oepnv":{"linienId":"7","linie":"U3","richtung":"Barmbek"}}}],
         "vehicles":[{"id":"v1","rev":1,"updatedAt":1,"updatedBy":"g1","data":{"funkrufname":"P 35/24","bezeichnung":"Golf","kennzeichen":"","beschreibung":"","fotoBlob":null,"trackerId":null,"aktiv":false,"abgestellt":{"lat":53.5,"lon":10,"ts":1}}}],
         "annotations":[{"id":"m1","rev":1,"updatedAt":1,"updatedBy":"zentrale","data":{"layerId":"lage","typ":"fahndungsraum","titel":"","notiz":"","farbe":"#FF9F0A","symbol":"","punkte":[{"lat":53.5,"lon":10}],"radius":null,"wert":null,"zeit":1763190000000,"trackerId":null}}],
         "targets":[{"id":"t1","rev":1,"updatedAt":1,"updatedBy":"g1","data":{"art":"objekt","bezeichnung":"Wohnung","standort":{"lat":53.5,"lon":10,"ts":1}}}],
         "trackers":[],"layers":[{"id":"lage","rev":1,"updatedAt":1,"updatedBy":"system","data":{"name":"Lage","art":"lage","status":"live","beschreibung":""}}],
         "rooms":[{"id":"allgemein","rev":1,"updatedAt":1,"updatedBy":"system","data":{"name":"Allgemein"}}],
         "messages":[{"id":"n1","rev":1,"updatedAt":1,"updatedBy":"g1","data":{"roomId":"allgemein","text":"","anhang":{"blobId":"b1","art":"audio","name":"","mime":"audio/mp4","groesse":1200,"dauer":3.5}}}],
         "operation":{"funkkanal":"4711","titel":"","hinweise":"","a":{"memberId":"g1","seit":1},"ueberschlagen":{"teilnehmer":[],"zuweisungen":{},"naechste":[{"name":"Hauptbahnhof","lat":53.55,"lon":10.0}]},"rev":4},
         "positions":[{"id":"g1","p":{"lat":53.5,"lon":10,"ts":1763190000000,"acc":5}}],"trackerPositions":[]}
        """
        guard case .snapshot(let snapshot) = try WireCodec.decode(Data(json.utf8)) else {
            Issue.record("Snapshot erwartet")
            return
        }
        #expect(snapshot.me.id == "g1")
        #expect(snapshot.members.first?.data.spitzname == "Falke")
        #expect(snapshot.members.first?.data.fortbewegung == .oepnv)
        #expect(snapshot.members.first?.data.oepnv?.linie == "U3")
        #expect(snapshot.vehicles.first?.data.aktiv == false)
        #expect(snapshot.annotations.first?.data.typ == .fahndungsraum)
        #expect(snapshot.annotations.first?.data.since != nil)
        #expect(snapshot.targets.first?.data.art == .objekt)
        #expect(snapshot.targets.first?.data.displayName == "Wohnung")
        #expect(snapshot.rooms.first?.data.name == "Allgemein")
        #expect(snapshot.messages.first?.data.anhang?.art == .audio)
        #expect(snapshot.operation.ueberschlagen.naechste.first?.name == "Hauptbahnhof")
        #expect(snapshot.positions.first?.p.spd == nil)
    }

    @Test func alteDatenOhneNeueFelderWerdenGelesen() throws {
        let member = try JSONDecoder().decode(Member.self, from: Data(#"{"name":"Nikki","funkrufname":"P 35/24","dienststelle":"ZF 35"}"#.utf8))
        #expect(member.spitzname == "Nikki")
        #expect(member.aktiv)
        #expect(member.fortbewegung == .fuss)
        let vehicle = try JSONDecoder().decode(Vehicle.self, from: Data(#"{"bezeichnung":"Volvo"}"#.utf8))
        #expect(vehicle.funkrufname == "Volvo")
    }

    @Test func dekodiertEinzelneEreignisse() throws {
        let put = #"{"t":"put","kind":"message","entity":{"id":"n1","rev":1,"updatedAt":5,"updatedBy":"zentrale","data":{"roomId":"r1","text":"Hallo"}}}"#
        guard case .putMessage(let message) = try WireCodec.decode(Data(put.utf8)) else {
            Issue.record("Nachricht erwartet")
            return
        }
        #expect(message.data.text == "Hallo")
        #expect(message.data.roomId == "r1")

        guard case .delete(let kind, let id) = try WireCodec.decode(Data(#"{"t":"del","kind":"annotation","id":"m1"}"#.utf8)) else {
            Issue.record("Löschung erwartet")
            return
        }
        #expect(kind == MapObject.kind)
        #expect(id == "m1")

        guard case .unknown = try WireCodec.decode(Data(#"{"t":"zukunft"}"#.utf8)) else {
            Issue.record("Unbekannte Nachrichten dürfen nicht stören")
            return
        }
    }

    @Test func kodiertKommandosUndPositionen() throws {
        let command = try #require(WireCodec.command("funkkanal.setzen", args: ["kanal": "4711"], ref: "r1"))
        let object = try #require(JSONSerialization.jsonObject(with: command) as? [String: Any])
        #expect(object["t"] as? String == "cmd")
        #expect((object["args"] as? [String: String])?["kanal"] == "4711")

        let position = try #require(WireCodec.position(Position(lat: 53.5, lon: 10, ts: 1_763_190_000_000)))
        let body = try #require(JSONSerialization.jsonObject(with: position) as? [String: Any])
        #expect(body["t"] as? String == "pos")
        #expect((body["p"] as? [String: Any])?["acc"] == nil, "Fehlende Werte werden weggelassen")
    }
}

struct ServerURLTests {
    @Test func akzeptiertNurVerschluesselteAdressen() {
        #expect(APIClient.normalizedServerURL("sentinel.ng-lab.de")?.absoluteString == "https://sentinel.ng-lab.de")
        #expect(APIClient.normalizedServerURL(" https://sentinel.ng-lab.de/ ")?.absoluteString == "https://sentinel.ng-lab.de")
        #expect(APIClient.normalizedServerURL("http://sentinel.ng-lab.de") == nil)
        #expect(APIClient.normalizedServerURL("") == nil)
    }
}

struct SearchTests {
    @Test func hausnummerZuerstWirdUmgestellt() {
        #expect(SearchService.normalizedAddress("12 Musterstraße") == "Musterstraße 12")
        #expect(SearchService.normalizedAddress("12a Musterstraße") == "Musterstraße 12a")
        #expect(SearchService.normalizedAddress("Musterstraße 12") == "Musterstraße 12")
        #expect(SearchService.normalizedAddress("Hauptbahnhof") == "Hauptbahnhof")
    }

    @Test func kreuzungenMitUndOderSchraegstrich() {
        #expect(SearchService.intersectionParts("Mönckebergstraße / Steinstraße")?.1 == "Steinstraße")
        #expect(SearchService.intersectionParts("A & B")?.0 == "A")
        #expect(SearchService.intersectionParts("Musterstraße 12") == nil)
        #expect(SearchService.intersectionParts("Hegbark Ecke Wenzelplatz")?.0 == "Hegbark")
        #expect(SearchService.intersectionParts("Hegbark ecke Wenzelplatz")?.1 == "Wenzelplatz")
        #expect(SearchService.intersectionParts("Heegbarg x Saseler Damm")?.1 == "Saseler Damm")
        #expect(SearchService.intersectionParts("Heegbarg Ecke")?.1 == "")
        #expect(SearchService.intersectionParts("Eckernförder Straße 3") == nil, "„Ecke“ nur als eigenes Wort")
    }
}

struct NavigationTests {
    @Test func himmelsrichtungen() {
        #expect(LocationContext.cardinal(0) == "Nord")
        #expect(LocationContext.cardinal(44) == "Nordost")
        #expect(LocationContext.cardinal(180) == "Süd")
        #expect(LocationContext.cardinal(359) == "Nord")
        #expect(LocationContext.cardinal(270) == "West")
    }

    @Test func manoeverSymbole() {
        #expect(ManeuverSymbol.lane("slight left") == "arrow.up.left")
        #expect(ManeuverSymbol.lane("right") == "arrow.turn.up.right")
        #expect(ManeuverSymbol.lane("straight") == "arrow.up")
    }

    @Test func verkehrsvorgabeMitFahrtrichtung() {
        // Gerade Strecke nach Osten, etwa 5 km: Durchfahrtspunkte mit Richtung Ost (90°).
        var coordinates = (0...50).map { CLLocationCoordinate2D(latitude: 53.55, longitude: 9.9 + Double($0) * 0.0015) }
        let polyline = MKPolyline(coordinates: &coordinates, count: coordinates.count)
        let vias = TrafficGuide.vias(along: polyline)
        #expect(!vias.isEmpty)
        #expect(vias.allSatisfy { ($0["type"] as? String) == "through" })
        #expect(vias.allSatisfy { abs(($0["heading"] as? Int ?? 0) - 90) <= 1 })
    }

    @Test func verkehrsvorgabeFolgtKurzerUmleitung() {
        // Direkte Route geradeaus nach Osten (gut 1 km); Apple fährt in der Mitte einen Bogen 150 m nach Norden
        // (Baustelle). Ohne eigenen Punkt im Bogen führe die Route wieder mitten hindurch.
        let direct = (0...10).map { CLLocationCoordinate2D(latitude: 53.55, longitude: 9.9 + Double($0) * 0.0015) }
        var apple = Array(direct[0...4])
        apple += [CLLocationCoordinate2D(latitude: 53.5513, longitude: 9.906), CLLocationCoordinate2D(latitude: 53.5513, longitude: 9.909)]
        apple += Array(direct[6...10])
        let vias = TrafficGuide.vias(along: apple, avoiding: direct)
        #expect(vias.contains { ($0["lat"] as? Double ?? 0) > 53.551 }, "Punkt im Umleitungsbogen")
        // Ohne Abweichung (und so kurz) keine Punkte.
        #expect(TrafficGuide.vias(along: direct, avoiding: direct).isEmpty)
    }

    @Test func polylineSechsStellen() {
        // Bekanntes Beispiel: (38.5, -120.2), (40.7, -120.95), (43.252, -126.453) mit Faktor 1e6.
        let points = OSRMRoute.decodePolyline6("_izlhA~rlgdF_{geC~ywl@_kwzCn`{nI")
        #expect(points.count == 3)
        #expect(abs(points[0].latitude - 38.5) < 1e-6 && abs(points[2].longitude + 126.453) < 1e-6)
    }

    @Test func dauerAlsUhrzeit() {
        #expect(Format.clock(65) == "1:05")
        #expect(Format.clock(0) == "0:00")
    }
}

struct Version03Tests {
    @Test func hausnummerVornWirdFuerVorschlaegeAbgetrennt() {
        #expect(SearchService.leadingNumber("3 Heg")?.number == "3")
        #expect(SearchService.leadingNumber("3 Heg")?.street == "Heg")
        #expect(SearchService.leadingNumber("12 a Musterweg")?.number == "12a")
        #expect(SearchService.leadingNumber("Hegpark 3") == nil)
    }

    @Test func wellenformHatFesteBalkenzahlUndBleibtImBereich() {
        let levels = (0..<137).map { Double($0 % 10) / 10 }
        let bars = AudioRecorder.waveform(levels, bars: 48)
        #expect(bars.count == 48)
        #expect(bars.allSatisfy { $0 >= 0 && $0 <= 1 })
        #expect(AudioRecorder.waveform([]).isEmpty)
        #expect(AudioRecorder.normalized(-80) == 0)
        #expect(AudioRecorder.normalized(0) == 1)
    }

    @Test func unbekannteMarkierungsartMachtDenLagestandNichtUnbrauchbar() throws {
        let json = ##"{"self":{"id":"a","role":"device"},"server":{"version":"9","routing":false},"online":[],"members":[],"vehicles":[],"annotations":[{"id":"x","rev":1,"updatedAt":1,"updatedBy":"a","data":{"layerId":"lage","typ":"zukunft","punkte":[{"lat":1,"lon":2}]}},{"id":"y","rev":1,"updatedAt":1,"updatedBy":"a","data":{"layerId":"lage","typ":"haltestellen","titel":"","notiz":"","farbe":"#0A84FF","symbol":"","punkte":[{"lat":1,"lon":2}],"radius":500}}],"targets":[],"trackers":[],"layers":[],"rooms":[],"messages":[],"operation":{},"positions":[],"trackerPositions":[]}"##
        let snapshot = try JSONDecoder().decode(Snapshot.self, from: Data(json.utf8))
        #expect(snapshot.annotations.map(\.id) == ["y"])
    }
}

struct TransitSimulationTests {
    @Test func fahrzeugFaehrtZwischenDenHalten() throws {
        let points = [GeoPoint(lat: 53.55, lon: 10.0), GeoPoint(lat: 53.56, lon: 10.0), GeoPoint(lat: 53.57, lon: 10.0)]
        let departure = Date(timeIntervalSince1970: 1_000_000)
        let times = TransitSimulation.arrivals(points, typ: "bus")
        #expect(times.count == 3)
        #expect(times[2] > times[1] + TransitSimulation.dwell)
        #expect(TransitSimulation.state(points, typ: "bus", departure: departure, at: departure.addingTimeInterval(-10)) == nil)
        let halfway = try #require(TransitSimulation.state(points, typ: "bus", departure: departure, at: departure.addingTimeInterval(times[1] / 2)))
        #expect(halfway.nextIndex == 1)
        #expect(abs(halfway.point.lat - 53.555) < 0.0005)
        let waiting = try #require(TransitSimulation.state(points, typ: "bus", departure: departure, at: departure.addingTimeInterval(times[1] + 10)))
        #expect(waiting.atStop && waiting.nextIndex == 1)
        #expect(TransitSimulation.state(points, typ: "bus", departure: departure, at: departure.addingTimeInterval(times[2] + 1)) == nil)
    }

    @Test func taktBlendetLaufendeFahrtenEin() {
        var object = MapObject(layerId: "lage", typ: .oepnvlinie, punkte: [GeoPoint(lat: 53.55, lon: 10.0), GeoPoint(lat: 53.60, lon: 10.0)])
        object.linie = TransitRef(id: "1", ref: "U3", typ: "subway", richtung: "Barmbek")
        object.takt = 5
        let now = Date(timeIntervalSince1970: 2_000_000)
        object.zeit = (now.addingTimeInterval(-3600).timeIntervalSince1970 * 1000)
        // 5,5 km mit etwa 63 km/h ≈ 5,5 min Fahrt, dazu je fünf Minuten Stehen an den Endhalten: ≈ 15,5 min bei
        // 5-Minuten-Takt, also drei oder vier Fahrzeuge gleichzeitig.
        let count = TransitSimulation.vehicles(on: object, at: now).count
        #expect((3...4).contains(count))
    }

    @Test func fahrmodellHaeltBremstUndFaehrtWeichAn() throws {
        // Drei Halte je etwa 1,1 km auf gerader Strecke, Fahrplan je 4 Minuten.
        let path = (0...100).map { GeoPoint(lat: 53.55 + Double($0) * 0.0002, lon: 10.0) }
        let stops = [path[0], path[50], path[100]]
        let start = 1_700_000_000_000.0
        let motion = try #require(TransitSimulation.motion(stops, path: path, times: [start, start + 240_000, start + 480_000], typ: "bus"))
        // Realistische Standzeit am Zwischenhalt (Bus etwa 20 s).
        let stand = motion.depart[1] - motion.arrive[1]
        #expect(stand >= 15 && stand <= 25, "Standzeit \(stand) s")
        // Weich: Das Tempo ändert sich nie sprunghaft (Abtastung alle 0,2 s).
        var previous = motion.speed(at: start / 1000)
        var t = start / 1000
        var maxChange = 0.0
        while t < start / 1000 + 480 {
            t += 0.2
            let v = motion.speed(at: t)
            maxChange = max(maxChange, abs(v - previous))
            previous = v
        }
        #expect(maxChange < 0.6, "größte Tempoänderung in 0,2 s: \(maxChange) m/s")
        // Kurz vor dem Halt deutlich langsamer als in der Mitte der Fahrt.
        let middle = motion.speed(at: (motion.depart[0] + motion.arrive[1]) / 2)
        let beforeStop = motion.speed(at: motion.arrive[1] - 3)
        #expect(beforeStop < middle * 0.5)
    }

    @Test func fahrmodellIstInKurvenLangsamer() throws {
        // Gerade nach Norden, dann scharf nach Osten.
        let north = (0...60).map { GeoPoint(lat: 53.55 + Double($0) * 0.0002, lon: 10.0) }
        let east = (1...60).map { GeoPoint(lat: 53.562, lon: 10.0 + Double($0) * 0.0003) }
        let path = north + east
        let motion = try #require(TransitMotion.estimated([path[0], path[path.count - 1]], path: path, typ: "bus"))
        let corner = motion.stopMeters[0] + 1330
        var cornerSpeed = Double.greatestFiniteMagnitude, straightSpeed = 0.0
        var t = 0.0
        while t < (motion.arrive.last ?? 0) {
            let m = motion.meters(at: t), v = motion.speed(at: t)
            if abs(m - corner) < 15 { cornerSpeed = min(cornerSpeed, v) }
            if abs(m - 600) < 15 { straightSpeed = max(straightSpeed, v) }
            t += 0.5
        }
        #expect(cornerSpeed < straightSpeed * 0.8, "Kurve \(cornerSpeed) m/s, Gerade \(straightSpeed) m/s")
    }

}

struct SpurTests {
    @Test func zwischenZweiPunktenWerdenWerteAngenommen() throws {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let a = SpurPunkt(point: GeoPoint(lat: 53.55, lon: 10.0), date: start, speed: 10, quelle: .gps, info: nil)
        let b = SpurPunkt(point: GeoPoint(lat: 53.56, lon: 10.0), date: start.addingTimeInterval(120), speed: 20, quelle: .gps, info: nil)
        let spur = Spur(subject: SpurSubject(art: .member, id: "x"), punkte: [a, b])
        let middle = spur.sample(index: 0, fraction: 0.5)
        #expect(middle.between)
        #expect(abs(middle.punkt.point.lat - 53.555) < 1e-9)
        #expect(middle.punkt.date == start.addingTimeInterval(60))
        #expect(abs((middle.speed?.value ?? 0) - 15) < 1e-9)
        // Angetippt nah an der Linie, weit weg von beiden Punkten: Stelle in der Mitte (Bildschirm wie Meter).
        let hit = try #require(spur.hit(at: CGPoint(x: 3, y: 555)) { CGPoint(x: 0, y: ($0.lat - 53.55) * 111_000) })
        #expect(hit.index == 0 && abs(hit.fraction - 0.5) < 0.01 && hit.distance < 4)
    }
}

struct VorlaufTests {
    @MainActor @Test func naechsteKreuzungVorausInFahrtrichtung() throws {
        // Ziel fährt nach Norden; Kreuzungen hinter ihm, seitlich und voraus.
        let here = GeoPoint(lat: 53.5500, lon: 10.0000)
        let crossings: [(name: String, points: [GeoPoint])] = [
            ("Hinterweg", [GeoPoint(lat: 53.5490, lon: 10.0000)]),
            ("Seitenstraße", [GeoPoint(lat: 53.5500, lon: 10.0030)]),
            ("Fernweg", [GeoPoint(lat: 53.5540, lon: 10.0000)]),
            ("Nahweg", [GeoPoint(lat: 53.5510, lon: 10.0001)]),
        ]
        let next = try #require(LeadPlanner.next(crossings: crossings, street: "Hauptstraße", from: here, heading: 0))
        #expect(next.name == "Nahweg")
        // In Gegenrichtung (Süden) liegt der Hinterweg voraus.
        #expect(LeadPlanner.next(crossings: crossings, street: "Hauptstraße", from: here, heading: 180)?.name == "Hinterweg")
    }

    @MainActor @Test func fahrtrichtungAusDenLetztenPositionen() throws {
        let points = (0..<6).map { GeoPoint(lat: 53.55 + Double($0) * 0.0001, lon: 10.0 + Double($0) * 0.0001) }
        let heading = try #require(LeadPlanner.heading(of: points))
        #expect(abs(heading - 31) < 5, "Nordost, etwa 31°: \(heading)")
        #expect(LeadPlanner.heading(of: [GeoPoint(lat: 53.55, lon: 10.0)]) == nil)
    }
}

struct TransitSmootherTests {
    @MainActor @Test func neueEchtzeitSpringtNichtZurueck() throws {
        let path = (0...100).map { GeoPoint(lat: 53.55 + Double($0) * 0.0002, lon: 10.0) }
        let stops = [path[0], path[100]]
        let start = 1_700_000_000_000.0
        let early = try #require(TransitSimulation.motion(stops, path: path, times: [start, start + 600_000], typ: "bus"))
        // Neue Echtzeit: zwei Minuten Verspätung, das Fahrzeug läge rechnerisch weiter hinten.
        let late = try #require(TransitSimulation.motion(stops, path: path, times: [start + 120_000, start + 720_000], typ: "bus"))
        let smoother = TransitSmoother()
        let t = Date(timeIntervalSince1970: (start + 300_000) / 1000)
        let before = smoother.point(id: "x", motion: early, at: t)
        let after = smoother.point(id: "x", motion: late, at: t.addingTimeInterval(0.1))
        #expect(after.lat >= before.lat - 1e-9, "fährt nicht rückwärts")
    }
}


struct DeclutterTests {
    @Test func uebereinanderliegendeSymboleAlsSpalte() {
        let here = CLLocationCoordinate2D(latitude: 53.6, longitude: 10.1)
        let items = [("c", here), ("a", here), ("b", here), ("fern", CLLocationCoordinate2D(latitude: 53.7, longitude: 10.1))]
            .map { (id: $0.0, coordinate: $0.1) }
        let offsets = Declutter.offsets(items, metersPerPoint: 0.5)
        #expect(offsets["fern"] == nil)
        // Rechts neben dem Ort, in fester Reihenfolge untereinander, mit Platz für den Namen.
        #expect(offsets["a"] == CGSize(width: Declutter.columnOffset, height: -Declutter.rowSpacing))
        #expect(offsets["b"] == CGSize(width: Declutter.columnOffset, height: 0))
        #expect(offsets["c"] == CGSize(width: Declutter.columnOffset, height: Declutter.rowSpacing))
    }
}

struct AddressStreetTests {
    @Test func strasseAusAnschrift() {
        #expect(AddressStreet.street(of: "Musterstraße 3, 22391 Hamburg") == "Musterstraße")
        #expect(AddressStreet.street(of: "Wellingsbüttler Weg 12a") == "Wellingsbüttler Weg")
        #expect(AddressStreet.street(of: "Am Markt 1-3") == "Am Markt")
        #expect(AddressStreet.street(of: "Hauptbahnhof") == nil)
    }
}

struct RouteProjectionTests {
    @Test func wendeLinieFuehrtErstNachVorn() throws {
        // Route: 100 m nach Norden bis zur Wendestelle, dann 3 m daneben zurück nach Süden (Gegenfahrbahn) und weiter.
        let north = (0...10).map { CLLocationCoordinate2D(latitude: 53.55 + Double($0) * 0.00009, longitude: 10.0) }
        let back = (0...20).map { CLLocationCoordinate2D(latitude: 53.5509 - Double($0) * 0.00009, longitude: 10.00004) }
        let route = north + back
        // Man fährt nach Norden, 20 m nach dem Start; der Rückweg liegt fast genauso nah.
        let here = MKMapPoint(CLLocationCoordinate2D(latitude: 53.55018, longitude: 10.00003))
        let hit = try #require(RouteProjection.project(route, from: 0, point: here, course: 0))
        #expect(hit.index < 10, "auf dem Hinweg (Index \(hit.index)), nicht auf dem Rückweg")
        // Fährt man schon zurück (Süden), gilt der Rückweg.
        let late = try #require(RouteProjection.project(route, from: 10, point: here, course: 180))
        #expect(late.index >= 10)
    }
    @Test func linieBeginntUnterDerPfeilspitze() throws {
        // Gerade nach Norden, Stützpunkte alle 10 m; man steht 25 m nach dem Start, Vorlauf 8 m.
        let route = (0...10).map { CLLocationCoordinate2D(latitude: 53.55 + Double($0) * 0.00009, longitude: 10.0) }
        let here = CLLocationCoordinate2D(latitude: 53.55 + 0.000225, longitude: 10.0)
        let rest = try #require(RouteProjection.remaining(route, progressIndex: 0, here: here, course: 0, lead: 8))
        let first = try #require(rest.first)
        let ahead = MKMapPoint(here).distance(to: MKMapPoint(first))
        #expect(abs(ahead - 8) < 0.5, "Linie beginnt 8 m voraus (\(ahead) m)")
        #expect(rest.last?.latitude == route.last?.latitude)
        // Am Ende der Route bleibt nichts übrig.
        #expect(RouteProjection.remaining(route, progressIndex: 9, here: route[10], course: 0, lead: 20) == nil)
    }

    @Test func linieBleibtAmBewegtenZiel() {
        // Route 100 m nach Norden, berechnet zum alten Zielort am Ende.
        let route = (0...10).map { CLLocationCoordinate2D(latitude: 53.55 + Double($0) * 0.00009, longitude: 10.0) }
        // Ziel kommt auf der Route entgegen (bei 50 m): Linie endet dort.
        let coming = CLLocationCoordinate2D(latitude: 53.55 + 0.00045, longitude: 10.00001)
        let shorter = RouteProjection.reaching(route, destination: coming)
        #expect(shorter.count == 7)
        #expect(MKMapPoint(shorter.last!).distance(to: MKMapPoint(coming)) < 2)
        // Ziel ist über das Routenende hinaus weitergefahren: letztes Stück direkt hin.
        let beyond = CLLocationCoordinate2D(latitude: 53.5512, longitude: 10.0003)
        let longer = RouteProjection.reaching(route, destination: beyond)
        #expect(longer.count == route.count + 1 && longer.last?.latitude == beyond.latitude)
        // Ziel unverändert: Linie unverändert.
        #expect(RouteProjection.reaching(route, destination: route.last).count == route.count)
    }
}

/// Bewusste Umwege rund um Apple Karten (`docs/ARCHITEKTUR.md`): Prüfregel der Verkehrsvorgabe, Kamera-Rechnung.
struct MapWorkaroundTests {
    private let guide = TrafficGuide(path: [], distance: 10_000, travelTime: 900)

    @Test func vorgabeGiltNurOhneSchleifen() {
        let direct = OSRMRoute(distance: 10_000, duration: 700)
        #expect(guide.accepts(OSRMRoute(distance: 10_050, duration: 720), comparedTo: direct))
        // Deutlich länger als Apples eigener Weg: Durchfahrtspunkt auf der falschen Fahrbahn.
        #expect(!guide.accepts(OSRMRoute(distance: 12_000, duration: 800), comparedTo: direct))
        // Mehr Wenden als direkt: verworfen.
        #expect(!guide.accepts(OSRMRoute(distance: 10_000, duration: 700, uTurns: 1), comparedTo: direct))
    }

    @Test func vorgabeMitUmwegWegenSperrung() {
        // Apple fährt selbst 30 % mehr (Sperrung): Die längere gelenkte Route gilt trotzdem.
        let detour = TrafficGuide(path: [], distance: 13_000, travelTime: 1_100)
        let direct = OSRMRoute(distance: 10_000, duration: 700)
        #expect(detour.accepts(OSRMRoute(distance: 13_100, duration: 1_000), comparedTo: direct))
        // Mit Sonderrechten nur bei deutlichem Umweg.
        #expect(!detour.accepts(OSRMRoute(distance: 13_100, duration: 1_000), comparedTo: direct, specialRights: true))
        let blocked = TrafficGuide(path: [], distance: 14_000, travelTime: 1_200)
        #expect(blocked.accepts(OSRMRoute(distance: 14_100, duration: 1_100), comparedTo: direct, specialRights: true))
    }

    @Test func osrmAntwortAuswerten() throws {
        let json = """
        {"routes":[{"distance":1234.5,"duration":99,"geometry":{"type":"LineString","coordinates":[[10,53.5],[10.1,53.6]]},
        "legs":[{"steps":[{"maneuver":{"type":"turn","modifier":"uturn"}},{"maneuver":{"type":"depart"}}]}]}]}
        """
        let route = try #require(OSRMRoute(Data(json.utf8)))
        #expect(route.distance == 1234.5 && route.duration == 99)
        #expect(route.coordinates.count == 2 && route.coordinates[1].latitude == 53.6)
        #expect(route.uTurns == 1)
        #expect(OSRMRoute(Data("{}".utf8)) == nil)
    }

    @Test func winkelAufKuerzestemWeg() {
        #expect(abs(CameraMath.approachAngle(350, 10, a: 0.5) - 0) < 1e-9 || abs(CameraMath.approachAngle(350, 10, a: 0.5) - 360) < 1e-9)
        #expect(abs(CameraMath.approachAngle(10, 350, a: 0.5) - 0) < 1e-9 || abs(CameraMath.approachAngle(10, 350, a: 0.5) - 360) < 1e-9)
        #expect(abs(CameraMath.approachAngle(90, 180, a: 1) - 180) < 1e-9)
        #expect(CameraMath.ease(0) == 0 && CameraMath.ease(1) == 1 && abs(CameraMath.ease(0.5) - 0.5) < 1e-9)
    }

    @Test func pfeilVersatzGleitetZumSollwert() {
        var lift = PuckLift()
        #expect(!lift.isActive)
        lift.target = 40
        for _ in 0..<120 { lift.advance(dt: 1.0 / 60) }
        #expect(abs(lift.current - 40) < 1)
        // Ohne Nachmessen verschiebt der Versatz die Mitte noch nicht.
        let own = CLLocationCoordinate2D(latitude: 53.55, longitude: 10)
        #expect(lift.cameraCenter(for: own).latitude == own.latitude)
        lift.target = 0
        for _ in 0..<300 { lift.advance(dt: 1.0 / 60) }
        #expect(!lift.isActive && lift.shift == .zero)
    }
}

struct MobilityAdvisorTests {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)
    private let origin = GeoPoint(lat: 53.55, lon: 10.0)

    /// Bewegung nach Norden mit fester Geschwindigkeit, alle 15 Sekunden eine Position.
    private func run(_ advisor: inout MobilityAdvisor, speed: Double, minutes: Double, mobility: Fortbewegung) -> [MobilityAdvisor.Suggestion] {
        var result: [MobilityAdvisor.Suggestion] = []
        for step in 0...Int(minutes * 4) {
            let seconds = Double(step) * 15
            let point = GeoPoint(lat: origin.lat + speed * seconds / 111_000, lon: origin.lon)
            if let s = advisor.add(.init(date: start.addingTimeInterval(seconds), point: point, speed: speed), mobility: mobility) {
                result.append(s)
            }
        }
        return result
    }

    @Test func zuFussSchnellSchlaegtEinsteigenVor() {
        var advisor = MobilityAdvisor()
        #expect(run(&advisor, speed: 12, minutes: 4, mobility: .fuss).isEmpty)
        var later = MobilityAdvisor()
        #expect(run(&later, speed: 12, minutes: 7, mobility: .fuss) == [.board])
    }

    @Test func geparktesFahrzeugSchlaegtNichtsVor() {
        var advisor = MobilityAdvisor()
        #expect(run(&advisor, speed: 0, minutes: 10, mobility: .fahrzeug).isEmpty)
    }

    @Test func imFahrzeugGehendSchlaegtAussteigenVorNurEinmal() {
        var advisor = MobilityAdvisor()
        #expect(run(&advisor, speed: 1.3, minutes: 12, mobility: .oepnv) == [.alight])
    }

    @Test func frageSchliesstSichWennAnlassEntfaellt() {
        var advisor = MobilityAdvisor()
        #expect(run(&advisor, speed: 12, minutes: 7, mobility: .fuss) == [.board])
        let end = start.addingTimeInterval(7 * 60)
        #expect(advisor.stillHolds(.board, mobility: .fuss, now: end))
        // Kurz an der Ampel: Frage bleibt.
        let top = GeoPoint(lat: origin.lat + 12 * 420 / 111_000, lon: origin.lon)
        for step in 1...4 {
            _ = advisor.add(.init(date: end.addingTimeInterval(Double(step) * 15), point: top, speed: 0), mobility: .fuss)
        }
        #expect(advisor.stillHolds(.board, mobility: .fuss, now: end.addingTimeInterval(60)))
        // Wieder zu Fuß unterwegs: nach drei Minuten ohne schnelle Bewegung geht die Frage zu.
        for step in 5...14 {
            _ = advisor.add(.init(date: end.addingTimeInterval(Double(step) * 15), point: top, speed: 1.2), mobility: .fuss)
        }
        #expect(!advisor.stillHolds(.board, mobility: .fuss, now: end.addingTimeInterval(14 * 15)))
        // Inzwischen selbst umgestellt: Frage hat sich erledigt.
        #expect(!advisor.stillHolds(.board, mobility: .fahrzeug, now: end))
    }

    @Test func zuFussGehendSchlaegtNichtsVor() {
        var advisor = MobilityAdvisor()
        #expect(run(&advisor, speed: 1.4, minutes: 10, mobility: .fuss).isEmpty)
    }
}

struct CoverageTests {
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    /// Punkt `north`/`east` Meter vom Bezugspunkt, `seconds` nach dem Start.
    func punkt(_ north: Double, _ east: Double = 0, _ seconds: Double) -> SpurPunkt {
        SpurPunkt(point: GeoPoint(lat: 53.6 + north / CoverageTrack.metersPerLat, lon: 10.1 + east / CoverageTrack.metersPerLon),
                  date: start.addingTimeInterval(seconds), speed: nil, quelle: .gps, info: nil)
    }

    func count(_ track: CoverageTrack, north: Double, east: Double = 0) -> Int {
        let p = CoverageTrack.meters(GeoPoint(lat: 53.6 + north / CoverageTrack.metersPerLat, lon: 10.1 + east / CoverageTrack.metersPerLon))
        return Int(track.counts[CoverageTrack.cell(p.x, p.y)]?.count ?? 0)
    }

    @Test func einmalDurchfahrenZaehltBandVonDreissigMetern() {
        var track = CoverageTrack()
        track.add(stride(from: 0.0, through: 300, by: 10).map { punkt($0, 0, $0 / 10) })
        #expect(count(track, north: 150) == 1)
        #expect(count(track, north: 150, east: 11) == 1)
        #expect(count(track, north: 150, east: -11) == 1)
        #expect(count(track, north: 150, east: 22) == 0)
        #expect(track.counts.values.allSatisfy { $0.count == 1 })
    }

    @Test func hinUndZurueckZaehltZweimal() {
        var track = CoverageTrack()
        let hin = stride(from: 0.0, through: 300, by: 10).map { punkt($0, 0, $0 / 10) }
        let zurueck = stride(from: 290.0, through: 0, by: -10).map { punkt($0, 0, 30 + (300 - $0) / 10) }
        track.add(hin + zurueck)
        #expect(count(track, north: 100) == 2)
        // Am Wendepunkt liegt weniger als 60 m Fahrstrecke dazwischen: einmal.
        #expect(count(track, north: 298) == 1)
    }

    @Test func stehenUndZitternZaehltNichtDoppelt() {
        var track = CoverageTrack()
        var punkte = [punkt(0, 0, 0)]
        for i in 1...200 { punkte.append(punkt(Double(i % 2) * 2, Double(i % 3) * 1.5, Double(i) * 5)) }
        track.add(punkte)
        #expect(track.counts.values.allSatisfy { $0.count == 1 })
    }

    @Test func neuePunkteNurEinmalGezaehlt() {
        var track = CoverageTrack()
        let punkte = stride(from: 0.0, through: 200, by: 10).map { punkt($0, 0, $0 / 10) }
        track.add(Array(punkte.prefix(10)))
        track.add(punkte)
        #expect(track.counts.values.allSatisfy { $0.count == 1 })
    }

    @Test func randIstRundUndHatDieRichtigeFlaeche() {
        // Einzelner Punkt in der Mitte eines 64er-Rasters: Kreis mit 7,5 m Radius (Raster 2 m).
        let n = 64, w = n + 1
        var field = [Float](repeating: 0, count: w * w)
        for i in 0...n {
            for j in 0...n {
                let d = ((Double(i) - 30) * (Double(i) - 30) + (Double(j) - 30) * (Double(j) - 30)).squareRoot() * 2
                field[i * w + j] = Float(d - 7.5)
            }
        }
        let rings = CoverageOutline.rings(field, n: n)
        #expect(rings.count == 1)
        let area = CoverageOutline.area2(rings[0]) / 2 * 4
        #expect(abs(area - Double.pi * 7.5 * 7.5) < 6)
        #expect(rings[0].count > 12)
    }

    @Test func rundeStreckeHatEinLoch() async {
        // Runde um einen Block (Kreis mit 30 m Radius): Fläche mit Loch in der Mitte.
        let punkte = (0...100).map { k -> SpurPunkt in
            let a = Double(k) / 100 * 2 * Double.pi
            return punkt(30 * sin(a), 30 * cos(a), Double(k) * 2)
        }
        let pieces = await CoverageEngine().update([(key: "a", punkte: punkte)], team: false)
        #expect(!pieces.isEmpty)
        #expect(pieces.allSatisfy { $0.level <= 2 })
        #expect(pieces.contains { !$0.holes.isEmpty } || pieces.count > 1)
    }

    @Test func teamZaehltZusammen() async {
        let a = stride(from: 0.0, through: 100, by: 10).map { punkt($0, 0, $0 / 10) }
        let b = stride(from: 0.0, through: 100, by: 10).map { punkt($0, 0, 100 + $0 / 10) }
        let einzeln = await CoverageEngine().update([(key: "a", punkte: a), (key: "b", punkte: b)], team: false)
        let team = await CoverageEngine().update([(key: "a", punkte: a), (key: "b", punkte: b)], team: true)
        #expect(einzeln.allSatisfy { $0.level == 1 })
        #expect(team.contains { $0.level == 2 })
    }
}
