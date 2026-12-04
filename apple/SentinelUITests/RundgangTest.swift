import CoreLocation
import XCTest

/// Rundgang mit der Beispiellage, Schritt für Schritt wie in der früheren iOS-App (gleiche Knöpfe, gleiche Namen der
/// Bildschirmfotos). Er prüft die Parität in Menüführung und Bedienung: Fehlt ein Element, wird das vermerkt und der
/// Rundgang läuft weiter, damit alle Bildschirmfotos entstehen.
final class RundgangTest: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-demo"]
        app.launch()
        addUIInterruptionMonitor(withDescription: "Systemabfrage") { alert in
            for label in ["Beim Verwenden der App erlauben", "Allow While Using App", "Einmal erlauben", "Allow Once", "Erlauben", "Allow"] where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
    }

    private func bild(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    /// Tippt das Element an, wenn es erscheint; sonst Fehler mit Hinweis, Rundgang läuft weiter.
    @discardableResult
    private func tippe(_ e: XCUIElement, _ was: String, warten: TimeInterval = 3) -> Bool {
        guard e.waitForExistence(timeout: warten) else {
            XCTFail("Fehlt: \(was)")
            return false
        }
        e.tap()
        return true
    }

    private func knopf(_ label: String) -> XCUIElement { app.buttons[label].firstMatch }
    private func text(_ label: String) -> XCUIElement { app.staticTexts[label].firstMatch }
    private func beginnt(_ prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    func testKarteUndAlleBereiche() {
        XCTAssertTrue(app.tabBars.buttons["Lage"].waitForExistence(timeout: 30), "Hauptansicht erscheint")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.01)).tap()
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 53.5503, longitude: 9.9930))
        // Wie im Rundgang der früheren App: Karte an den eigenen Standort heften, dann Standort bewegen.
        if knopf("Auf eigenen Standort anheften").waitForExistence(timeout: 3) { knopf("Auf eigenen Standort anheften").tap() }
        sleep(2)
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 53.5512, longitude: 9.9951))
        sleep(3)
        XCTAssertTrue(knopf("A übernehmen").exists, "A-Position lässt sich übernehmen")
        XCTAssertTrue(knopf("Hinzufügen").exists, "Plus-Knopf ist da")
        XCTAssertTrue(knopf("Suchen oder navigieren").exists, "Suche ist da")
        XCTAssertTrue(knopf("Lageübersicht").exists || beginnt("Funkkanal").exists, "Lageleiste auf der Karte")
        bild("01-karte")

        if tippe(knopf("A übernehmen"), "A übernehmen") {
            XCTAssertTrue(knopf("A wirklich übernehmen?").waitForExistence(timeout: 2), "Zweiter Druck wird verlangt")
            bild("01b-a-bestaetigen")
            sleep(4)
        }

        if tippe(knopf("Kartenstil"), "Kartenstil") {
            XCTAssertTrue(knopf("Hybrid").waitForExistence(timeout: 3) || knopf("Satellit").exists, "Kartenstil-Menü")
            bild("01c-kartenstil")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            sleep(1)
        }

        if tippe(knopf("Hinzufügen"), "Hinzufügen") {
            XCTAssertTrue(knopf("Fahndungsraum").waitForExistence(timeout: 3), "Fahndungsraum im Plus-Menü")
            bild("02-plus-menue")
            if tippe(knopf("Fahndungsraum"), "Fahndungsraum") {
                sleep(1)
                bild("03-fahndungsraum-setzen")
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.42)).tap()
                if knopf("Übernehmen").waitForExistence(timeout: 2) {
                    bild("03a-vorschau-pin")
                    knopf("Übernehmen").tap()
                }
                if app.navigationBars["Neu: Fahndungsraum"].waitForExistence(timeout: 3) {
                    bild("03b-fahndungsraum-editor")
                    knopf("Abbrechen").tap()
                } else {
                    XCTFail("Fehlt: Editor „Neu: Fahndungsraum“")
                    for label in ["Schließen", "Abbrechen"] where knopf(label).exists { knopf(label).tap(); sleep(1) }
                }
            } else {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
            }
            sleep(1)
        }

        // ÖPNV-Karte wie früher: Plus-Menü „ÖPNV“, gelbe Leiste mit X, Suche nach Linie oder Haltestelle
        if tippe(knopf("Hinzufügen"), "Hinzufügen"), tippe(knopf("ÖPNV"), "ÖPNV im Plus-Menü") {
            if text("Fahrzeug oder Haltestelle antippen").waitForExistence(timeout: 3) {
                sleep(2)
                bild("02a-oepnv-karte")
                // X der gelben Leiste
                let x = knopf("Abbrechen")
                x.tap()
                sleep(1)
                if !knopf("Ebenen").waitForExistence(timeout: 3) {
                    bild("02b-oepnv-nach-x")
                    for z in app.debugDescription.split(separator: "\n") where z.contains("Button") { print("KNOPFBAUM \(z)") }
                    XCTFail("Fehlt: ÖPNV-Karte schließt mit X (\(x.exists ? "X gefunden" : "X nicht gefunden"))")
                }
            } else {
                XCTFail("Fehlt: ÖPNV-Karte (Hinweisleiste)")
            }
            sleep(1)
        }

        if tippe(knopf("Zu Objekten navigieren"), "Zu Objekten navigieren") {
            XCTAssertTrue(text("Zur A-Position").waitForExistence(timeout: 5), "A-Position steht oben in der Objektliste")
            XCTAssertTrue(text("Zur Linie der A: nächste Haltestelle").exists, "Überschlagen wird angeboten, wenn die A im ÖPNV fährt")
            bild("04-suche-objekte")
            if tippe(text("Zur A-Position"), "Zur A-Position") {
                sleep(3)
                bild("04b-navigation")
                if knopf("Beenden").waitForExistence(timeout: 3) { knopf("Beenden").tap() }
            } else {
                knopf("Schließen").tap()
            }
            sleep(1)
        }

        if tippe(knopf("Ebenen"), "Ebenen") {
            XCTAssertTrue(app.navigationBars["Kartenebenen"].waitForExistence(timeout: 3), "Fenster „Kartenebenen“")
            bild("04c-ebenen")
            tippe(knopf("Fertig"), "Fertig in Kartenebenen")
            sleep(1)
        }

        // Kurzübersichten der Objekte (über die Suche geöffnet, wie Antippen auf der Karte)
        for (suche, name) in [("Max", "10a-kurz-zielperson"), ("Adler", "10b-kurz-fahnder"), ("P 35/24", "10c-kurz-fahrzeug"), ("Wohnung", "10d-kurz-zielobjekt"), ("Letzte Sichtung", "10e-kurz-fahndungsraum"), ("Treffpunkt", "10f-kurz-marker")] {
            guard tippe(knopf("Suchen oder navigieren"), "Suche") else { break }
            let feld = app.searchFields.firstMatch
            guard feld.waitForExistence(timeout: 3) else { XCTFail("Fehlt: Suchfeld"); break }
            feld.tap()
            // Ohne Bildschirmtastatur schlägt Tippen hart fehl und beendet den Rundgang: dann nur vermerken.
            guard app.keyboards.firstMatch.waitForExistence(timeout: 3) else {
                XCTFail("Fehlt: Tastatur im Suchfeld")
                if knopf("Schließen").exists { knopf("Schließen").tap() }
                break
            }
            app.typeText(suche)
            sleep(1)
            // Treffer als Knopf oder Zelle (Label enthält den Suchtext)
            let p = NSPredicate(format: "label CONTAINS[c] %@", suche)
            let treffer = app.buttons.matching(p).allElementsBoundByIndex.first { $0.isHittable && !$0.label.contains("Suchen") }
                ?? app.cells.containing(p).allElementsBoundByIndex.first { $0.isHittable }
                ?? app.staticTexts.matching(p).allElementsBoundByIndex.first { $0.isHittable && $0.frame.minY > 150 }
            if let treffer {
                treffer.tap()
                sleep(2)
                bild(name)
            } else {
                XCTFail("Fehlt: Suchtreffer „\(suche)“")
                for z in app.debugDescription.split(separator: "\n") where z.contains("Button") || z.contains("Cell") || z.contains("SearchField") { print("KNOPFBAUM \(z)") }
            }
            // Fenster schließen (Kurzübersicht bzw. Suche), bis die Suchleiste wieder da ist
            // Die Suchleiste bleibt neben der Kurzübersicht antippbar: daher schließen, solange ein „Schließen“ da ist.
            for _ in 0..<3 where knopf("Schließen").exists || app.searchFields.firstMatch.exists || !knopf("Suchen oder navigieren").isHittable {
                if knopf("Schließen").exists { knopf("Schließen").tap() } else { app.swipeDown(velocity: .fast) }
                sleep(1)
            }
        }

        tippe(app.tabBars.buttons["Ziele"], "Tab „Ziele“")
        XCTAssertTrue(text("Max Mustermann").waitForExistence(timeout: 5), "Zielperson in der Liste")
        bild("05-ziele")
        // Wie in der früheren App: erst die Zielansicht fotografieren, dann Bearbeiten öffnen.
        if tippe(text("Max Mustermann"), "Max Mustermann"), knopf("Bearbeiten").waitForExistence(timeout: 5) {
            sleep(1)
            bild("05a-ziel-ansicht")
            tippe(knopf("Bearbeiten"), "Bearbeiten in der Zielansicht")
            sleep(1)
            bild("05b-ziel-bearbeiten")
            app.swipeUp()
            bild("05c-ziel-bearbeiten-standort")
            tippe(knopf("Abbrechen"), "Abbrechen im Ziel-Editor")
            sleep(1)
            if app.navigationBars.buttons.firstMatch.exists { app.navigationBars.buttons.firstMatch.tap() }
        }

        tippe(app.tabBars.buttons["Kräfte"], "Tab „Kräfte“")
        XCTAssertTrue(text("P 35/24").waitForExistence(timeout: 5) || beginnt("P 35/24").exists, "Fahrzeug mit Funkrufname")
        XCTAssertTrue(text("Adler").exists || beginnt("Adler").exists, "Fahnder mit Spitzname")
        bild("06-kraefte")

        tippe(app.tabBars.buttons["Mehr"], "Tab „Mehr“")
        XCTAssertTrue(text("Mehr").waitForExistence(timeout: 5), "Mehr-Ansicht erscheint")
        bild("08-mehr")
        if tippe(beginnt("Hauptmenü"), "Weg ins Hauptmenü") {
            XCTAssertTrue(text("Dauerhafte Orte bearbeiten").waitForExistence(timeout: 3), "Sonderbereich im Hauptmenü")
            XCTAssertTrue(text("Paket vorbereiten").exists, "Pakete im Hauptmenü")
            bild("08a-hauptmenue")
            if tippe(app.tabBars.buttons["Mehr"], "Tab „Mehr“ im Hauptmenü") {
                XCTAssertTrue(knopf("GPS-Tracker").waitForExistence(timeout: 5) || text("GPS-Tracker").exists, "Verwaltung im Hauptmenü")
                bild("08b-hauptmenue-mehr")
            }
            if tippe(app.tabBars.buttons["Instanzen"], "Tab „Instanzen“") {
                tippe(app.buttons["instanz-oeffnen"].firstMatch, "Zeile der eigenen Instanz")
            }
        }

        if tippe(app.tabBars.buttons["Lage"], "Tab „Lage“") {
            let fahrzeug = knopf("Fahrzeug")
            XCTAssertTrue(fahrzeug.waitForExistence(timeout: 5), "Fortbewegung als Dreier-Auswahl auf der Karte")
            bild("09a-fortbewegung-karte")
            if tippe(fahrzeug, "Fahrzeug") {
                XCTAssertTrue(app.navigationBars["Fahrzeug wählen"].waitForExistence(timeout: 3), "Fenster „Fahrzeug wählen“")
                bild("09-fortbewegung")
            }
        }
    }
}
