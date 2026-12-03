# Abgleich Neubau gegen die Funktionsliste (REVIEW-NEUBAU.md, Abschnitt 2)

Stand: 28.11.2026. Geprüft wurde der Code der neuen Apps (`android/`, `apple/`), des Kerns (`kern/`) und des Webs.
„Fertig“ heißt: gebaut, auf beiden Plattformen in CI grün (Build und Starttest), Regeln im Kern mit Tests. Durch
Bedienung geprüft ist noch nichts davon; dafür braucht es den Server mit den neuen Diensten.

## Fertig (beide Plattformen gleich)

- Einrichtung, Anmeldung (Schlüssel im Keystore bzw. Schlüsselbund), Abmelden, Profil anlegen, Wiederverbinden,
  Entzug des Zugangs.
- App-Sperre (Fingerabdruck/Face ID bzw. Gerätecode, Frist wählbar).
- Hauptmenü: Instanzen öffnen, anlegen, umbenennen, löschen, beitreten, verlassen; Pakete bearbeiten, übernehmen.
- Karte: eigene Kacheln, hell/dunkel, 3D-Gebäude, Verkehr und Sperrungen, Kameraführung (Anheften, Norden, lösen
  durch Gesten), Cluster, Auffächern, Lebensdauer, Flächenbeschriftung, Antippen über die Engine.
- Ebenen-Auswahl: Verkehr, ÖPNV live, Bestreifung, Weg-Zeit (Fuß/Kfz/ÖPNV).
- Plus-Menü, Setzen-Modus mit gelber Leiste, Vorschau, Mehrpunkt mit „Fertig“, Markierung verschieben, Standortspur.
- Editoren: Markierung (Farbe, Symbol, Radius, Geofence-Ziele, Ebene, Lebensdauer), neues Ziel.
- Kurzübersicht je Art mit Aktionen (Hinführen, Bearbeiten, Verschieben, Standort setzen, Anrufen, Details, Verlauf),
  Straßenbild bei Zielen und Markierungen.
- Suche: Anschriften, Kreuzungen, Orte, Einrichtungen (eigene Ortssuche), Objekte der Lage (A zuerst).
- Navigation: Ferrostar 0.59 auf beiden Plattformen, Verkehrsführung über TomTom, Sonderrechte, Sperrungen,
  Nachführung bewegter Ziele, Vorlauf, Parallel, Tempolimit, Navi-Leisten oben und unten, Verkehrsfaktor.
- ÖPNV live: Fahrzeuge, Haltestellen, Abfahrten, Fahrtverlauf, als Strecke bzw. Haltestelle übernehmen.
- Ziele: Liste nach Gruppen, Ansicht mit allen Angaben, Geburtsdatum/Alter, Standortquelle (Hand, Tracker, A),
  Unterwegs (zu Fuß, Fahrzeug, Gebäude, ÖPNV), Gruppe, Sichtbarkeit, Beziehungen, Fotos (Titelbild) und Dateien.
- Kräfte: Liste mit Status, Kraftansicht (Anrufen, Karte), eigenes Fahrzeug wählen, Fahrzeuge in den Einsatz nehmen.
- Verlauf je Kraft, Fahrzeug, Ziel (Zeiträume, Zeitregler, Standzeiten, behalten); Spur-Markierungen laufend.
- Meldungen (Notruf, Geofence, A-Wechsel) als Banner und Systemmitteilung; SOS erst nach 1,5 s Halten.
- Daueranzeige im Dienst (Live-Aktivität, Android-Benachrichtigung) mit Statuszeile aus dem Kern.
- Mehr: Profil, Funkkanal und Lage, Version, Abmelden.
- Web: eigene Karte mit gemeinsamem Stil, Lage über den gemeinsamen Kern; Apple Maps entfernt.
- Lange drücken auf die Karte (Umkehrsuche, Hinführen, Hier anlegen); Notruf-Leiste; Versionsabgleich mit
  Sperrbildschirm; Sichtschutz im App-Umschalter; Lageübersicht; Tempo und Tempolimit ohne Navigation.
- ÖPNV als Fortbewegung, selbst bzw. Zielperson einsteigen; Navigation zu Zielen im ÖPNV mit 1–2 Halten voraus.
- Ziele: Suche, Gruppen anlegen/bearbeiten/löschen, Auswahlmodus, Insassen, Anschrift mit Vorschlägen,
  Aufzeichnung je Ziel. Kräfte: Suche, Fahrzeugflotte bearbeiten. Profil übernehmen bei der Einrichtung.
- Karte: Grundkarte Satellit (TomTom-Luftbild über den eigenen Server), 3D an/aus, Zielarten und Gruppen
  ausblenden (Android, iOS, Web); mehrfach tippen schaltet durch; Fahndungsraum verschieben mit Rückfrage
  zum Sichtungszeitpunkt. Sonderbereiche „Dauerhafte Orte bearbeiten“ und „Paket vorbereiten“ mit gelber Leiste
  und „Fertig“; dort kein Einsatzbetrieb, dauerhafte Orte außerhalb gesperrt (Web: Entsperren unter Lage).
- Tracker unter Mehr (Web: Tracker, „Zustand und Befehle“): Liste mit Kurzstand, Zustand (Verbindung, Akku, GPS,
  Mobilfunk, Satelliten, Zündung, Strom, Alarm), Umbenennen, Zuordnungen, Befehle über die Datenverbindung
  (Intervall, Alarm scharf/unscharf, eigener H02-Befehl), letzte Nachrichten, Löschen. Markierungen lassen sich
  einem Tracker zuordnen. SMS-Befehle bleiben weg (in 0.18 auf Wunsch entfernt).
- Antippen einer Linie bzw. Spur zeigt den Wert an der Stelle (Weg vom Anfang/bis zum Ende bzw. Uhrzeit, Tempo,
  Quelle) in der Kurzübersicht; im Web im Markierungs-Editor. Tipps auf die Karte erreichen jetzt auch außerhalb des
  Platzierungsmodus die Ansicht (vorher wirkte die Stelle im Verlauf nicht).
- Verwaltung unter Mehr: Zugangscode (anzeigen, erneuern), Geräte (sperren), Tracker übernehmen (unbekannte
  SinoTrack, PAJ-Konto verbinden/entfernen, Geräte abrufen), Ebenen (laden, zurückziehen, löschen), Argus-Import
  als Paket, Bestreifung bzw. Lage zurücksetzen.
- Suche nach Linien und Haltestellen (Bus und Bahn): Linien im Live-Ausschnitt filtern die Fahrzeuge (Chip zum
  Aufheben), Haltestellen springen auf der Karte hin. Sentinel Web hat jetzt ebenfalls „ÖPNV live“ unter Karte.
- Navigation zu einem Ziel im ÖPNV: zum Fahrzeug, ein oder zwei Halte voraus oder „Überschlagend“ (der Server
  verteilt die kommenden Halte auf alle Teilnehmer; die Navi-Leiste zeigt den eigenen Halt). Beenden bzw. Wechsel
  des Modus tritt wieder aus.

## Offen (nach Wichtigkeit)

Keine Punkte mehr offen.

**Bewusst nicht**
- Chat (in der alten App ausgeblendet), Demo-Lage, Entwickler-Kamera-Overlay.
