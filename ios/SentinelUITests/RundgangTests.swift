import CoreLocation
import XCTest

/// Rundgang durch die App mit Beispieldaten: prüft, dass jede Hauptansicht startet und ihre Kernelemente zeigt.
/// Die Bildschirmfotos hängen am Testergebnis und werden in der Pipeline als Artefakt abgelegt.
final class RundgangTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo"]
        app.launch()
        // Systemabfragen (Standortfreigabe) dürfen den Rundgang nicht aufhalten.
        addUIInterruptionMonitor(withDescription: "Systemabfrage") { alert in
            for label in ["Beim Verwenden der App erlauben", "Allow While Using App", "Einmal erlauben", "Allow Once"] where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
        return app
    }

    /// Löst eine wartende Systemabfrage aus, ohne die App zu bedienen: Tipp in die Statusleiste, nicht auf die Karte.
    private func settle(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.01)).tap()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testKarteUndAlleBereiche() {
        let app = launch()
        XCTAssertTrue(app.tabBars.buttons["Lage"].waitForExistence(timeout: 20), "Hauptansicht erscheint")
        settle(app)
        // Wie auf dem Gerät: echter Standort, Karte folgt dem eigenen Punkt. Friert die Karte dabei ein, scheitern alle weiteren Schritte.
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 53.5503, longitude: 9.9930))
        if app.buttons["Auf eigenen Standort anheften"].waitForExistence(timeout: 3) { app.buttons["Auf eigenen Standort anheften"].tap() }
        sleep(2)
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 53.5512, longitude: 9.9951))
        sleep(2)
        XCTAssertTrue(app.buttons["A übernehmen"].exists, "A-Position lässt sich übernehmen")
        XCTAssertTrue(app.buttons["Hinzufügen"].exists, "Plus-Knopf ist da")
        XCTAssertTrue(app.buttons["Suchen oder navigieren"].exists, "Suche ist da")
        XCTAssertTrue(app.buttons["Lageübersicht"].exists || app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Funkkanal'")).firstMatch.exists, "Lageleiste auf der Karte")
        capture("01-karte")

        // Zweistufige Übernahme: Der erste Druck schärft nur.
        app.buttons["A übernehmen"].tap()
        XCTAssertTrue(app.buttons["A wirklich übernehmen?"].waitForExistence(timeout: 2), "Zweiter Druck wird verlangt")
        capture("01b-a-bestaetigen")

        // Kartenstil und Verkehrslage in einem Knopf
        app.buttons["Kartenstil"].tap()
        XCTAssertTrue(app.buttons["Hybrid"].waitForExistence(timeout: 3), "Kartenstil-Menü")
        capture("01c-kartenstil")
        app.buttons["Hybrid"].firstMatch.tap()
        sleep(1)

        app.buttons["Hinzufügen"].tap()
        XCTAssertTrue(app.buttons["Fahndungsraum"].waitForExistence(timeout: 3), "Fahndungsraum im Plus-Menü")
        capture("02-plus-menue")
        app.buttons["Fahndungsraum"].tap()
        sleep(1)
        capture("03-fahndungsraum-setzen")
        // Ort antippen öffnet den Editor mit Zeitwahl und Haltestellen-Option
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.42)).tap()
        // Erst Vorschau-Pin, dann bestätigen.
        if app.buttons["Übernehmen"].waitForExistence(timeout: 2) {
            capture("03a-vorschau-pin")
            app.buttons["Übernehmen"].tap()
        }
        if app.navigationBars["Neu: Fahndungsraum"].waitForExistence(timeout: 3) {
            capture("03b-fahndungsraum-editor")
            app.buttons["Abbrechen"].firstMatch.tap()
        } else {
            // Unter dem Finger lag ein Kartenobjekt: dessen Kurzinfo schließen und den Zeichenmodus beenden.
            for _ in 0..<2 where app.buttons["Schließen"].exists {
                app.buttons["Schließen"].firstMatch.tap()
                sleep(1)
            }
            if app.buttons["Abbrechen"].firstMatch.exists { app.buttons["Abbrechen"].firstMatch.tap() }
        }
        sleep(1)

        app.buttons["Zu Objekten navigieren"].tap()
        XCTAssertTrue(app.staticTexts["Zur A-Position"].waitForExistence(timeout: 5), "A-Position steht oben in der Objektliste")
        XCTAssertTrue(app.staticTexts["Zur Linie der A: nächste Haltestelle"].exists, "Überschlagen wird angeboten, wenn die A im ÖPNV fährt")
        capture("04-suche-objekte")
        // Navigation zur A starten und Navi-Ansicht fotografieren
        app.staticTexts["Zur A-Position"].tap()
        sleep(3)
        capture("04b-navigation")
        if app.buttons["Beenden"].waitForExistence(timeout: 3) { app.buttons["Beenden"].tap() }
        sleep(1)

        app.buttons["Ebenen"].tap()
        XCTAssertTrue(app.navigationBars["Kartenebenen"].waitForExistence(timeout: 3))
        capture("04c-ebenen")
        app.buttons["Fertig"].firstMatch.tap()

        app.tabBars.buttons["Ziele"].tap()
        XCTAssertTrue(app.staticTexts["Max Mustermann"].waitForExistence(timeout: 5))
        capture("05-ziele")
        app.staticTexts["Max Mustermann"].tap()
        if app.buttons["Bearbeiten"].waitForExistence(timeout: 3) {
            capture("05a-ziel-ansicht")
            app.buttons["Bearbeiten"].tap()
            sleep(1)
            capture("05b-ziel-bearbeiten")
            app.swipeUp()
            capture("05c-ziel-bearbeiten-standort")
            app.buttons["Abbrechen"].firstMatch.tap()
            sleep(1)
            if app.navigationBars.buttons["Ziele"].exists { app.navigationBars.buttons["Ziele"].tap() }
        }

        app.tabBars.buttons["Kräfte"].tap()
        XCTAssertTrue(app.staticTexts["P 35/24"].waitForExistence(timeout: 5), "Fahrzeug mit Funkrufname")
        XCTAssertTrue(app.staticTexts["Adler"].exists, "Fahnder mit Spitzname")
        capture("06-kraefte")

        // Chat ist vorerst ausgeblendet (Features.chat); nur prüfen, wenn der Tab da ist.
        if app.tabBars.buttons["Chat"].exists {
            app.tabBars.buttons["Chat"].tap()
            XCTAssertTrue(app.staticTexts["Team Nord"].waitForExistence(timeout: 5), "Chaträume")
            app.staticTexts["Allgemein"].tap()
            XCTAssertTrue(app.staticTexts["Bin auf Position, Sicht auf den Eingang."].waitForExistence(timeout: 5))
            capture("07-chat")
        }

        app.tabBars.buttons["Mehr"].tap()
        XCTAssertTrue(app.staticTexts["Mehr"].waitForExistence(timeout: 5), "Mehr-Ansicht erscheint")
        capture("08-mehr")
        // Hauptmenü mit Instanzen und Sonderbereichen, Verwaltung im Tab „Mehr“ des Hauptmenüs.
        let home = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Hauptmenü'")).firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 3), "Weg ins Hauptmenü")
        home.tap()
        XCTAssertTrue(app.staticTexts["Dauerhafte Orte bearbeiten"].waitForExistence(timeout: 3), "Sonderbereich im Hauptmenü")
        XCTAssertTrue(app.staticTexts["Paket vorbereiten"].exists, "Pakete im Hauptmenü")
        capture("08a-hauptmenue")
        app.tabBars.buttons["Mehr"].tap()
        XCTAssertTrue(app.buttons["GPS-Tracker"].waitForExistence(timeout: 5) || app.staticTexts["GPS-Tracker"].exists, "Verwaltung im Hauptmenü")
        capture("08b-hauptmenue-mehr")
        // Zurück in die Instanz: Zeile der eigenen Instanz antippen.
        app.tabBars.buttons["Instanzen"].tap()
        let open = app.buttons["instanz-oeffnen"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 3), "Zeile der eigenen Instanz")
        open.tap()

        // Fortbewegung im selben Lauf: Der Simulator startet die App in einem zweiten Test ohne Startargumente neu.
        app.tabBars.buttons["Lage"].tap()
        let vehicle = app.buttons["Fahrzeug"].firstMatch
        XCTAssertTrue(vehicle.waitForExistence(timeout: 5), "Fortbewegung als Dreier-Auswahl auf der Karte")
        capture("09a-fortbewegung-karte")
        vehicle.tap()
        XCTAssertTrue(app.navigationBars["Fahrzeug wählen"].waitForExistence(timeout: 3))
        capture("09-fortbewegung")

        // Kurzübersichten der Objekte zum Vergleich mit dem Neubau: Objekt auf der Karte antippen (weich, ohne Abbruch).
        if app.buttons["Schließen"].firstMatch.exists { app.buttons["Schließen"].firstMatch.tap() }
        sleep(1)
        for (name, bild) in [("Max Mustermann", "10a-kurz-zielperson"), ("Adler", "10b-kurz-fahnder"), ("P 35/24", "10c-kurz-fahrzeug"),
                             ("Wohnung Musterstraße", "10d-kurz-zielobjekt"), ("Letzte Sichtung", "10e-kurz-fahndungsraum"), ("Treffpunkt", "10f-kurz-marker")] {
            // Nur Kartensymbole (Knöpfe mit dem Namen bzw. „A-Position, Name“), nicht Lageleiste oder Listen.
            let treffer = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@", name, "A-Position, \(name)"))
                .allElementsBoundByIndex.filter { $0.isHittable && $0.frame.minY > 120 && $0.frame.maxY < app.frame.height - 160 }
            guard let e = treffer.first else {
                let alle = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).allElementsBoundByIndex.map { "\($0.label) \($0.frame)" }
                XCTContext.runActivity(named: "KURZ fehlt \(name): \(alle)") { _ in }
                print("KURZ fehlt \(name): \(alle)")
                continue
            }
            print("KURZ tippe \(e.label)")
            e.tap()
            sleep(2)
            capture(bild)
            let zu = app.buttons["Schließen"].firstMatch
            if zu.exists { zu.tap() } else { app.swipeDown() }
            sleep(1)
        }
    }

}
