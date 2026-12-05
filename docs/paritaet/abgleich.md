# Abgleich alte iOS-App → neue App

Grundlage: `inventar-alt.md` (513 Bedienelemente aus `ios/Sentinel`, Chat ausgenommen: dort `Features.chat = false`).
Je Ansicht: Abweichung, Soll (alte App, Datei:Zeile), Stand.

## Lage – Kartenbildschirm (MapScreen, MapScreen+Bars, Controls)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| L1 | Notrufleiste | rot, Ecken 22, `sos.circle.fill`, „SOS: Name“ / „seit HH:MM“, Knopf „Hinführen“ (weiße Kapsel, setzt Sonderrechte); eigener Notruf „Ihr Notruf läuft“ + „Beenden“ (OperationControls:216) | rote Glas-Kapsel „NOTRUF: Name“, kein eigener Notruf | iOS behoben |
| L2 | Suchtreffer / langer Druck | Karte unten im Glas (Ecken 22): Titel, PLZ Ort, Schließen-Kreuz, „Hinführen“ + „Hier anlegen“ (grau), darunter Straßenansicht; Knopfspalte nur SOS + Kompass (CreationControls:162) | Blatt von unten, Straßenbild über den Knöpfen | iOS behoben |
| L3 | Tempo | runder Glasknopf 44, Zahl 20 pt gerundet fett, „km/h“ 9 pt; sichtbar angeheftet oder in Navigation (NavigationControls:267) | eckiges Glas, erst ab 5 km/h | iOS behoben |
| L4 | Tempolimit | 44 pt, weiß, roter Rand 5, Zahl 18 (ab 100: 15) heavy rounded, Schatten (NavigationControls:251) | 40 pt, Rand 4, Zahl 14 | iOS behoben |
| L5 | Sonderbereich-Leiste | unten statt Fortbewegung/A: lila Glas Ecken 20, Symbol `pin.fill`/`shippingbox.fill`, „Dauerhafte Orte bearbeiten“ / „Paket: Name“, darunter „Gilt in allen Instanzen“ / „Vorbereitung, kein Einsatzbetrieb“, „Fertig“ (InstanceScreens:363) | oben gelbe Kapsel, andere Texte | iOS behoben |
| L6 | Verlauf offen | Suchleiste „Ort oder Straße suchen“, Knopfspalte nur Kompass + „Ganze Spur zeigen“ | volle Knopfspalte | iOS behoben |
| L7 | SOS-Knopf | immer „SOS“ 13 pt heavy, rotes Glas, Fortschrittsring innen, 1,5 s halten, kurzer Tipp → „Gedrückt halten“, eigener Notruf → „Notruf beenden?“ (SOSButton) | Symbol, kein Hinweis | iOS behoben |
| L8 | Straßenansicht | Apple Look Around 180 pt, sonst „Keine Straßenansicht verfügbar“ (TargetDetail:156) | nur Mapillary | iOS behoben (Mapillary als Ersatz) |

## Suche (SearchSheet, ObjectTargetList)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| S1 | Titel | „Adresse“ bzw. „Zu Objekten navigieren“ | „Suchen“ | iOS behoben |
| S2 | Suchfeld | eigenes Feld (Füllung tertiär, Ecken 12, Höhe 42), „Adresse, Ort oder Kreuzung (A / B)“, Leeren-Kreuz, Mikrofon im Feld (Akzent; beim Zuhören rot `stop.circle.fill`, pulsierend) | Systemsuchfeld, Mikrofon in der Kopfleiste | iOS behoben |
| S3 | „In der Lage“ | passende Kräfte, Ziele, Markierungen, nach Entfernung, höchstens 8, Symbol je Art, „live“, Entfernung; Tippen führt hin | eigene Zeilen, Tippen öffnet Kurzübersicht | iOS behoben |
| S4 | Ortstreffer | getrennt „Anschriften“ (Lupe, Kreuzung `arrow.triangle.merge`) und „Örtlichkeiten“ (`building.2`) | ein Abschnitt ohne Titel | iOS behoben |
| S5 | Haltestellen | eigener Abschnitt mit Entfernung, immer (ab 3 Zeichen) | nur mit ÖPNV live | iOS behoben (Liniensymbole fehlen, Server liefert keine Linien) |
| S6 | Leer / Laden / Fehler | Hinweistext zu Kreuzungen und Hausnummern; „Suche …“ mit Kreisel; orange Warnung | nichts / rote Fußzeile | iOS behoben |
| S7 | Sprachbefehl | „Fahr zur A“ / Name führt direkt zum Objekt | Text wird nur eingetragen | offen |

## Kartenebenen (LayerSheet)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| E1 | Fahndungsraum-Schalter | nur sichtbar, wenn ein Fahndungsraum besteht | immer | iOS behoben |
| E2 | Ebenen | je geladene Ebene ein Schalter mit Symbol (`scope`/`pin`/`shippingbox`/`chart.bar.xaxis`), Name, „Laufender Einsatz · N Objekte“ | fehlte (nur ÖPNV live, Bestreifung) | iOS behoben (Kern: `ausgeblendeteEbenen`) |
| E3 | Lage-Ebene leeren | roter Knopf mit Papierkorb, Rückfrage „Lage-Ebene für alle leeren?“, Fußzeile | fehlte | iOS behoben |

## Standortverlauf (HistoryMode, HistoryPanel)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| V1 | Darstellung | Fenster von unten (niedrig/mittel/groß), Karte darüber bedienbar | Leiste unten im Glas | iOS behoben |
| V2 | Kopf | Uhr-Symbol, „Standortverlauf“, „1 Spur · Letzte 6 Stunden“, blaues Plus „Auf die Karte legen“, Schließen | „Verlauf Name“, Kreuz | iOS behoben |
| V3 | Mehrere Spuren | Kapseln je Spur mit Kreuz, Plus-Menü Fahnder/Ziele/Fahrzeuge/Tracker, „Spuren mit + hinzufügen“ | nur eine Spur, Auswahlliste vorab | iOS behoben (Kern: `Verlaufsfenster`) |
| V4 | Zeitraum | Von/Bis je Datum + Uhrzeit, Schnellwahl-Menü (Letzte Stunde, 6 Std., 24 Std., Heute, Letzte Nacht 18–8), Vorgabe 6 Std. | Kapseln 1 Std./4 Std./…, „Von – bis …“-Blatt | iOS behoben |
| V5 | Legende | Quellen mit Farbstrich, „Keine Daten“ gestrichelt | fehlte | iOS behoben |
| V6 | Punkt | angetippter Spurpunkt als Karte oben im Fenster mit Schließen | Text unter Zeitregler | iOS behoben |
| V7 | Zeitregler | – (gab es nicht) | Schieberegler | entfernt |
| V8 | Auf die Karte legen | ein Objekt mit allen Spuren, läuft mit, Hinweis „Standortverlauf auf der Karte“ | nur eine Spur, „Auf der Karte behalten“ | iOS behoben |
| V9 | Suche im Verlauf | aus dem Fenster, verschiebt nur die Karte | – | iOS behoben |

## Navigation unten (NavigationBottomBar)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| N1 | Tempolimit | unten links neben dem Tempo, nicht in der Leiste | in der Leiste | iOS behoben |
| N2 | Auswahl | zwei flache Segmente (Höhe 34) nebeneinander; ÖPNV-Ziel `tram.fill`/`1.circle.fill`/`2.circle.fill`/`arrow.triangle.2.circlepath`; fahrendes Ziel `scope` „Zum Ziel“/`arrow.up.forward.circle.fill`/`road.lanes` | andere Symbole | iOS behoben |
| N3 | Erklärtext | nur bei Vorlauf und Parallel | auch bei „1 Halt voraus“ usw. | iOS behoben |
| N4 | Parallel ohne Nebenstrecke | orange Warnung „Keine Nebenstrecke, Route über die Straße des Ziels“ | fehlte | iOS behoben |
| N5 | ÖPNV | Verbindungskarte in der Leiste (Zeiten, Umstiege, „Schritte“ aufklappbar, sonst „Apple Karten“) | Knopf „Bus und Bahn“ öffnet Blatt | iOS behoben |
| N6 | Zu Fuß | weder Sonderrechte noch Bus-Knopf | Knopf „Bus und Bahn“ | iOS behoben |

## Lageleiste und Lageübersicht (SituationBar, SituationSheet)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| U1 | Lageleiste | Kanal, A mit Fortbewegung, Lagename, Verbindung + Zahl | gleich | gleich |
| U2 | Lageübersicht | Titel „Lageübersicht“, „Fertig“; Abschnitte Einsatz (Lage, Funkkanal antippbar, Hinweise, „Titel und Hinweise bearbeiten“), A-Position (Name, seit, Linie und nächste Halte mit Zuweisungen), Kräfte (Bild, Name, Fortbewegung/Ruhemodus, Anrufen) | eine Textzeile, Kräfte ohne Bild, Titel = Einsatz | iOS behoben |
| U3 | Funkkanal-Editor | Ziffernfeld 1–5, „Setzen“, Fußzeile | fehlte (nur unter Mehr) | iOS behoben |
| U4 | Einsatzhinweise | Blatt „Einsatzinformationen“, Feld „Auftrag, Treffpunkt, Eigensicherung …“ | fehlte | iOS behoben |

## Markierungs-Editor (MapObjectEditor, TransitObjectSection)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| M1 | Standortspur | Abschnitt „Standortspur“, „Farbe nach“ Alter/Häufigkeit (segmentiert), Fußzeile je Wahl; ohne Farbabschnitt | fehlte | iOS behoben |
| M2 | Fotos und Dateien | Raster mit „Hinzufügen“ bei allem außer Text, Haltestellen, Fahndungsraum, Geofence, Verlauf | fehlte | iOS behoben (Kern: `zeigtAnhaenge`, `Anhaenge.mit/ohne`) |
| M3 | Ebene | immer sichtbar, Ebenen mit Symbol (ohne Argus; dauerhafte Orte nur im Bereich „Dauerhafte Orte“), Fußzeile „Dauerhafte Orte bleiben erhalten …“ | nur bei mehr als einer Ebene, ohne Symbol und Fußzeile | iOS behoben |
| M4 | Radius | Haltestellen: Regler 100–3000 m (50er-Schritte) + Feld „Meter“ + „m“; Kreis: „Radius in Metern“ als Zahlenfeld; Geofence: Feld im Abschnitt „Alarm“ | nur Regler | iOS behoben |
| M5 | Geofence | Abschnitt „Alarm“ mit Fußzeile je Auslöser; „Überwachte Ziele“ mit Symbol je Zielart, Häkchen in Akzentfarbe, „Noch keine Ziele angelegt.“, Fußzeile | ohne Fußzeilen und Symbole | iOS behoben |
| M6 | Fußzeile | „Zuletzt geändert von X, vor …“ | ohne Zeit | iOS behoben |
| M7 | Sichtungsknöpfe | Akzentfarbe | grau | iOS behoben |
| M8 | Notiz | 1–5 Zeilen | 2–6 | iOS behoben |
| M9 | ÖPNV echte Fahrt | „Echte Fahrt“ (Schild, Richtung, Strecke, Transitous-Hinweis), bei Strecken „Auf der Karte zeigen“ als Pillen (mind. eine) | fehlte | iOS behoben |
| M10 | ÖPNV simuliert | „Linie“, „Strecke“ (ganze Linie, Halte), Takt (Schalter, Stepper 2–60, Abfahrt) bzw. Fahrzeug (Abfahrt + „Jetzt“, Ankunft Endhalt) | fehlte | iOS behoben; „Andere Linie“ entfällt, neue Strecken entstehen über „ÖPNV-Strecke“ |
| M11 | Haltestelle | „Echte Haltestelle zuordnen“: bis 8 Halte im Umkreis von 400 m mit H-Zeichen, Linienschildern, Entfernung, Häkchen | fehlte | iOS behoben (Kern: `NaherHalt`) |
| M12 | Gesperrt | dauerhafte Orte außerhalb ihres Bereichs ohne Bearbeiten; Hinweis mit Schloss | Kurzübersicht zeigt Schloss-Hinweis, kein Bearbeiten | gleichwertig |

## ÖPNV-Karte (TransitExplorer)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| T1 | Suchfeld | direkt auf der Karte: „Linie oder Haltestelle, z. B. 4, U3, S1, Hauptbahnhof“, Liste darunter („Alle Fahrzeuge der Linie …“, Haltestellen mit H), Zurücksetzen hebt den Linienfilter auf | Suchleiste öffnet Suchblatt, Filter als eigene Kapsel | iOS behoben |
| T2 | Teile wählen | Kapseln mit Symbol (Bus, Strecke, H) und Kreuz, Plus-Menü für die übrigen | Textschalter nebeneinander | iOS behoben |
| T3 | Einsteigen lassen | Knopf „Einsteigen“ | „Einsteigen lassen“ | iOS behoben |
| T4 | Zu großer Ausschnitt | Karte unten „Zum Anzeigen der Fahrzeuge näher heranzoomen.“ mit Quelle | nur Quelle | iOS behoben |
| T5 | Fahrzeug-/Haltkarte | Schild, Richtung, Echtzeitstand, Schließen 36, Abfahrten (8), „Übernehmen“/„Haltestelle übernehmen“ | gleich | gleich |

## Übersicht einer Markierung (MapObjectInfo)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| I1 | Standortverlauf | Abschnitt „Standortverlauf“: Von, Bis bzw. „jetzt (läuft mit)“, Spuren, „Im Verlauf öffnen“ | fehlte | iOS behoben (Kern: `Kurzinfo.verlauf`, `Verlaufsfenster.ausMarkierung`) |
| I2 | Fotos und Dateien | zum Ansehen unter dem Inhalt | fehlte | iOS behoben |
| I3 | Kopf, Sichtung, Umkreis, Tracker, Löscht sich, Alarm, Fahrt, Notiz, Gesperrt, Zuletzt geändert | wie bisher | gleich | gleich |

## Ziele-Tab (TargetListScreen, TargetGroupScreen, TargetGroupEditor)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| Z1 | Gruppen | Abschnitt „Gruppen“ (Ordner) oben, je Gruppe eine Zeile: Symbol auf Farbe (44), Name, „3 Ziele“, Kartenschalter, ausgeblendet blasser; Antippen öffnet die Gruppe | Gruppen als Abschnitte mit Stift | iOS behoben |
| Z2 | Gruppenseite | „Gruppe auf der Karte“ mit Fußzeile, Ziele nach Art, Plus (Ziel in dieser Gruppe anlegen), „…“ mit „Gruppe bearbeiten“/„Gruppe auflösen“ (Rückfrage) | fehlte | iOS behoben |
| Z3 | Abschnitte | Zielfahrzeuge, Zielpersonen, Zielobjekte (ohne Gruppe), leer „Keine Zielpersonen.“, Suche „Kein Treffer.“ | nach Gruppen | iOS behoben |
| Z4 | Zeile | Bild/Symbol 44, Name, „40 Jahre“, zweite Zeile (Kennzeichen monospaced bzw. Fahrzeug), Kartenschalter, Pfeil | 40, Unterzeile anders | iOS behoben |
| Z5 | Auswahl | gedrückt halten; Zeile „2 Ziele ausgewählt“ mit blauen Kapseln „Optionen“ (Alle auswählen, Zur Gruppe hinzufügen ▸ Gruppen mit Symbol / Neue Gruppe …, Aus Gruppe entfernen, Fertig) und „Fertig“; Häkchenkreise | Bearbeitungsmodus der Liste | iOS behoben |
| Z6 | Löschen | Wischen „Löschen“ | fehlte | iOS behoben |
| Z7 | Gruppen-Editor | „Name, z. B. Verfahren Nord“, Farbe (Palette), Symbol (16 im Raster), „Neue Gruppe“/„Gruppe bearbeiten“, Sichern | Name, 8 Farben, Löschen | iOS behoben |

## Zielansicht und Beziehungen (TargetDetail, RelationsSection, RelationEditor)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| B1 | Beziehungszeile | Symbol in Zielfarbe (28), Name fett, darunter „Halter · Zielfahrzeug“ (ohne Bezeichnung „Verbunden“); beendet blass und durchgestrichen; in der Ansicht Antippen öffnet das Ziel | Name links, Bezeichnung rechts | iOS behoben (Kern: `Beziehungen.details`) |
| B2 | Editor-Abschnitt | „Nicht zugeordnet“, Zeilen mit Pfeil (Antippen öffnet die Beziehung), „Beziehung hinzufügen“, Fußzeile | Zeilen mit „Lösen“ | iOS behoben |
| B3 | Beziehung anlegen | „Neue Beziehung“: Suche „Suchen: Name, Kennzeichen, Anschrift“, „Neu anlegen und verbinden“ (Neu: Zielperson/Zielfahrzeug/Zielobjekt), Ziele nach Art mit zweiter Zeile; danach „Verbunden mit“ mit „Ändern“ und „Art der Beziehung“ | Auswahlliste „Mit“ und Vorschlagskapseln | iOS behoben (Kern: `Beziehungen.auswahl`, `sichern`) |
| B4 | Beziehung bearbeiten | „Beziehung“, Art ändern, „Beziehung löschen“ mit Rückfrage „Beziehung löschen?“ | fehlte | iOS behoben |
| B5 | Schluss der Ansicht | nur „Zuletzt geändert von …“ als kleine Zeile; kein Kartenschalter (der sitzt in der Liste) | zusätzlicher Schalter „Auf der Karte zeigen“ | iOS behoben |
| B6 | Zielobjekt ohne Ort | Hinweis „Noch kein Standort …“ unter der Karte | über der Karte | iOS behoben |

## Ziel-Editor (TargetEditor)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| E1 | Neues Ziel | derselbe Editor, Titel „Neu: Zielperson“, Beziehungen „Nach dem Sichern lassen sich …“, kein Löschen, „Sichern“ erst mit einer Angabe | eigenes kurzes Formular | iOS behoben (Kern: `Zieleditor.editorTitel`, `leer`, `neu`) |
| E2 | Plus im Ziele-Tab / in einer Gruppe | Zielfahrzeug, Zielperson, Zielobjekt öffnen den Editor direkt (ohne Karte), in der Gruppe gleich mit Gruppe | wechselte zur Karte | iOS behoben |
| E3 | Felder | Person: Vorname, Nachname, Geburtsdatum (Alter bzw. rot „Datum prüfen“), Geburtsort, Staatsangehörigkeit; Fahrzeug: „Fahrzeug, z. B. …“, dann Kennzeichen; Objekt: Bezeichnung, „Anschrift oder Firma suchen“ | Person mit Bezeichnung, Fahrzeug Kennzeichen zuerst, Fehlerzeile oben | iOS behoben |
| E4 | Frühere Angaben | Person (an Fahrzeug/Objekt), Anschrift (an Person/Fahrzeug), Genutztes Fahrzeug (an Person); „Frühere Angaben entfernen“ | nur Anschrift der Person | iOS behoben (Kern: `fruehereAngaben`) |
| E5 | Insassen, Standort aufzeichnen | nicht im Editor (Insassen in der Ansicht) | zusätzlich im Editor | iOS entfernt |
| E6 | Ziel löschen | Rückfrage „Ziel für alle löschen?“ mit Abbrechen/Löschen | Aktionsblatt „Ziel löschen?“ | iOS behoben |
| E7 | Gruppe, Fotos und Dateien, Notizen mit Hinweis je Art, Standort-Menü | wie bisher | gleich | gleich |
| E8 | Einsteigen (BoardingSheet) | „Fahrzeug wählen“/„Gebäude wählen“, Abschnitt „Zielfahrzeuge“/„Zielobjekte“ nach Entfernung, Zeile mit Name fett, „Darin: …“ bzw. Kennzeichen, Entfernung, Haken; „Sonstiges: Anderes Fahrzeug“; leer „Noch kein Zielfahrzeug angelegt.“; „Schließen“ | einfache Liste, „Abbrechen“ | iOS behoben (Kern: `Zieleditor.einstiegsKandidaten`) |
| E9 | Unterwegs, Insassen mit rotem Aussteigen-Knopf, Standortquelle als drei Kacheln | wie bisher | gleich | gleich |

## Kräfte-Tab (ForcesScreen, MemberQuickLook, VehicleDetail, VehicleEditor)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| K1 | Abschnitte | „Fahnder“ immer (leer „Noch keine Fahnder.“, Suche „Kein Treffer.“), „Fahrzeuge“ immer (Suche „Kein Treffer.“), je mit Fußzeile | leere Abschnitte ausgeblendet, Such-Platzhalter über der Liste | iOS behoben |
| K2 | Fahnderzeile | Bild 44, Spitzname, rote Kapsel „A“, „Sie“; „Name, Dienststelle“ (klein, einzeilig); Fortbewegung bzw. „Ruhemodus“ mit Mond; Ruhemodus blasser | rundes A, kein Ruhemodus, keine Blässe | iOS behoben (Kern: `Kraefteansicht.unterwegsZeile`, `nameZeile`) |
| K3 | Fahrzeugzeile | Bild 44 bzw. Auto in Kräftefarbe, Funkrufname, „Besetzt: …“/„Unbesetzt“/„Nicht im Einsatz“; nicht im Einsatz blasser; Einsatzschalter; Wischen „Löschen“ | 40, Indigo, keine Blässe | iOS behoben |
| K4 | Fahnderansicht | Anrufen, Profil 72, Status (Dienst, Unterwegs, Position, Geschwindigkeit, A, Handynummer), Abschnitt „Fahrzeug“ mit Fahrzeugzeile, antippbar | zusätzlich „Auf der Karte“, Fahrzeug nicht antippbar | iOS behoben (auch auf der Karte öffnet die Fahrzeugzeile die Fahrzeugansicht) |
| K5 | Fahrzeugansicht, Fahrzeug-Editor | Hinführen, Bild 190, „Im heutigen Einsatz“, Fahrzeug, Standort; Editor mit Funkrufname/Kennzeichen/Beschreibung/Fahrzeugbild, Einsatz, GPS-Tracker, Löschen mit Rückfrage | gleich | gleich |

## Mehr im Dienst (SettingsScreen, SituationAdminScreen)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| H1 | Hauptmenü-Zeile | „Im Dienst · Geöffnet: X“ bzw. „Paket: X“ / „Dauerhafte Orte bearbeiten“; bei verweigertem Standort orange „Standortzugriff in den Einstellungen erlauben“ | nur „Geöffnet“, kein Standorthinweis | iOS behoben |
| H2 | Funkkanal und Einsatzinformationen | eigene Seite „Einsatz“: Funkkanal (Kanal bzw. „nicht gesetzt“, antippen öffnet die Eingabe), Einsatzinformationen mit „Für alle übernehmen“ und Fußzeile | Blatt mit drei Feldern | iOS behoben |

## Hauptmenü: Instanzen und Pakete (InstancesScreen, PackagesScreen)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| P1 | Instanzen, Weitere Instanzen, Sonderbereiche | Zeilen, Wischen, Kontextmenü, Rückfrage, Texte | gleich | gleich |
| P2 | Paketzeile | Paket-Symbol in Lila, Name fett, Beschreibung, „In Bearbeitung“; Kapseln „Bearbeiten“ und „In „X“ übernehmen“ | Menü je Zeile | iOS behoben |
| P3 | Übernehmen | Rückfrage „„P“ übernehmen?“ mit Erklärung; aus einem offenen Paket zuerst zurück in den Einsatz | sofort ohne Rückfrage | iOS behoben |
| P4 | Wischen, Leer, Fußzeile | Wischen „Löschen“ (Rückfrage mit Hinweis) und „Umbenennen“ („Paket bearbeiten“); „Noch keine Pakete.“; Fußzeile zur Bibliothek | fehlte bzw. Aktionsblatt | iOS behoben |
| P5 | Namensfenster | Name und Beschreibung mit Löschen-Knopf, Beschreibung zwei bis fünf Zeilen | einzeilig | iOS behoben |

## Hauptmenü: Mehr und Profil (HomeMoreScreen, ProfileEditor)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| G1 | Tab-Symbol Instanzen | `square.stack.3d.up` (ohne Füllung) | gefüllt | iOS behoben |
| G2 | Profilzeile | Unterseite (Pfeil des Systems), Bild 56, Spitzname fett, „Name, Dienststelle“ | Blatt, Bild 52, halbfett | iOS behoben |
| G3 | Profil | Unterseite ohne Abbrechen; „Sichern“ erst mit Name, Spitzname und Dienststelle | Blatt mit Abbrechen, nur Spitzname Pflicht | iOS behoben (Kern: `Verwaltung.profilVollstaendig`) |
| G4 | Verwaltung | „Geräte und Zugangscode“ mit `iphone.gen3`, GPS-Tracker, Argus Predict | Symbol `iphone` | iOS behoben |
| G5 | Sicherheit | nur Schalter „App-Sperre“ mit Fußzeile | zusätzlich Auswahl „Sperren nach“ | iOS entfernt |
| G6 | Abmelden | Rückfrage „Dieses Gerät vom Server abmelden?“ mit „Für eine erneute Anmeldung wird der Zugangscode benötigt.“ | Aktionsblatt „Abmelden?“ | iOS behoben |
| G7 | Verbindung: „Weg-Zeit und Sonderrechte“ (Wegenetz/Näherungsmodell), Entwickler (Kamerawerte) | vorhanden | fehlt (neue App rechnet anders, keine Kamerawerte-Anzeige) | offen, bewusst nicht übernommen |

## Einrichtung (OnboardingView, ConnectingView, ProfileEditor .create)

| # | Element | Soll (alt) | Neu vorher | Stand |
|---|---|---|---|---|
| O1 | Anmeldung | Server vorbelegt, Abschnitt „Anmeldung“ mit Fußzeile, Code in Festbreitenschrift, Weiter/Los auf der Tastatur, Fehler als rote Zeile mit Warnsymbol, Knopf „Verbinden“ | leerer Server, „Anmelden“ als großer Glasknopf | iOS behoben |
| O2 | Verbinde | Servername darunter, „Abmelden“ mit Rückfrage | ohne Server, ohne Rückfrage | iOS behoben |
| O3 | Profil anlegen | „Schon ein Profil?“ oben (Bild, Spitzname, Name/Dienststelle, „Übernehmen“, Fußzeile), Pflichtangaben, Optional (Profilbild, Handynummer, Kontakte), „Fertig“, „Abmelden“ mit Rückfrage | vier Felder, Übernehmen unten mit Rückfrage | iOS behoben |

## Hinweis-Banner (AlertBanner)

| Nr | Alt | Neu vorher | Jetzt |
|---|---|---|---|
| A1 | Volle Farbe nach Stufe (grün/gelb/rot), Symbol checkmark.circle / exclamationmark.triangle / exclamationmark.octagon, Text schwarz auf Gelb | Glas, ohne Symbol | wie alt |
| A2 | „Öffnen“ bei Hinweisen aus anderer Instanz | fehlte | wie alt (`Meldungen.instanz`) |
| A3 | Antippen oder nach oben wischen schließt | nur Antippen | wie alt |
| A4 | Dauer 3,5 / 6 / 12 s, Dringenderes verdrängt, Rest wartet | 4 / 8 s / Alarm bleibt | wie alt |
| A5 | Texte („A übernommen“, „A ist frei“, „SOS: Name“, „SOS in …“, „A in …“, Geofence-Satz) | eigene Texte | wie alt (Kern) |
| A6 | Vibration je Stufe, Systemmitteilung nur im Hintergrund | nur dringende | wie alt |
| A7 | Fremder Notruf startet sofort Hinführen mit Sonderrechten | fehlte | wie alt |

## Kräfte-Tab in Sonderbereichen

| Nr | Alt | Jetzt |
|---|---|---|
| R1 | Kräfte-Tab in dauerhaften Orten und Paketen ausgeblendet, zurück zur Lage | wie alt (`einsatzbetrieb`) |

## Verwaltung (Geräte, GPS-Tracker, Argus, Ebenen und Pakete)

| Nr | Alt | Neu vorher | Jetzt |
|---|---|---|---|
| V1 | Geräte: Code verdeckt mit Anzeigen/Verbergen, „Neuen Zugangscode erzeugen“, angemeldete Geräte mit Spitzname, „Dieses Gerät“, Sperren-Kapsel mit Rückfrage, App-Verteilung | Code offen, alle Geräte, Tracker-Übernahme gemischt | wie alt |
| V2 | GPS-Tracker: Zeilen mit Kennung, letzter Position, Zustandszeile (Verbindung, Akku, GPS, Alarm), Menü Bearbeiten/Umbenennen/Löschen, Antippen öffnet | einfache Liste „Tracker“ | wie alt |
| V3 | Tracker anlegen (SinoTrack direkt, PAJ mit Kontoprüfung), SinoTrack direkt mit unbekannten Geräten, PAJ-Portal | fehlte bzw. unter Geräte | wie alt |
| V4 | Tracker-Detail: Name sichert mit Eingabe, Zuordnungen mit Symbol, „Marker“ | Liste mit Art-Text | wie alt |
| V5 | Ebenen: Symbol je Art, „n Objekte, Entwurf“, Menü „Ebene leeren“, Kapsel Laden/Zurückziehen, Wischen Löschen/Leeren, Rückfrage | Knöpfe ohne Kapsel, Papierkorb, „Lage abschließen“ | wie alt („Lage abschließen“ nur noch in Sentinel Web) |
| V6 | Pakete aus der Bibliothek importieren mit Rückfrage | fehlte | wie alt |
| V7 | Argus: Stepper Von/Bis/Zellen, „Als Paket anlegen“, Meldung „Paket angelegt“ | Auswahllisten, „Importieren“ | wie alt |

## Lageleiste, Sperre, Sichtschutz, Version

| Nr | Alt | Jetzt |
|---|---|---|
| L1 | Lageleiste: Bedienhilfe mit Fortbewegung der A und Verbindungszahl | wie alt |
| L2 | Einsatzhinweise-Feld mit Löschen-Knopf | wie alt |
| L3 | Sichtschutz und Sperre: gleiches Schild (Akzentfarbe, 64 pt, „SENTINEL“), gesperrt mit „Entsperren“ (Face ID) | wie alt (vorher rotes Schild bzw. Schloss mit „SENTINEL ist gesperrt“) |
| L4 | Version passt nicht: ContentUnavailableView mit Text, Zusatzsatz und „Abmelden“ (bordered) | wie alt, Texte im Kern wie alt |

## Kartenebenen und Suche

| Nr | Alt | Jetzt |
|---|---|---|
| C1 | Kartenebenen: Ziele nach Art, Fahndungsraum, geladene Ebenen, Lage-Ebene leeren; keine Gruppen-, „ÖPNV live“- oder Bestreifungsschalter | wie alt (Zusatzschalter entfernt) |
| C2 | Verkehrslage bei Satellit gesperrt | wie alt |
| C3 | Auswahl (Stil, 3D, Verkehr, Weg-Zeit, ausgeblendete Zielarten und Ebenen) bleibt auf dem Gerät gemerkt | wie alt (`Kartenebenen.alsText/ausText`) |
| C4 | Suche: Eingabetaste wählt nur bei genau einem Treffer direkt | wie alt |
| C5 | Haltestellen-Treffer mit Haltestellenzeichen (grünes H) und Entfernung | wie alt |
| C6 (S7) | Gesprochenes Ziel: A-Position, Kraft, Fahrzeug oder Ziel direkt ansteuern, sonst Adresse | wie alt (`Sprachziel`) |

## ÖPNV-Karte und Kurzübersicht

| Nr | Alt | Jetzt |
|---|---|---|
| Q1 | ÖPNV-Karte unten: Fahrzeug mit Linienschild, Richtung, Echtzeitstand, Pillen Fahrzeug/Strecke/Haltestellen, „Einsteigen“ (tram.fill) bzw. „Übernehmen“ (checkmark); Haltestelle mit 8 Abfahrten, „+N“ orange, „Haltestelle übernehmen“ (checkmark) | wie alt (geprüft) |
| Q2 | Kurzübersicht Kraft: „A abgeben“ im Abschnitt Status direkt unter „Hält die A-Position“, schließt danach | wie alt (vorher eigener Abschnitt oben) |
| Q3 | Untertitel einer Markierung: Art nur bei eigenem Titel, dahinter die Ebene | wie alt |
| Q4 | Argus-Prognosezelle: Titel „Prognosezelle“, Prognosefaktor mit Erklärung, „Details“ statt „Notiz“, nicht bearbeitbar | wie alt (fehlte) |
| Q5 | Alarmbereich: Ziele mit Symbol ihrer Art, gelöschte mit Fragezeichen | wie alt (vorher ohne Symbol) |

## Markierungs-Editor und ÖPNV nach Fahrplan

| Nr | Alt | Jetzt |
|---|---|---|
| E1 | Bezeichnung, Notiz, Radius und Meter mit Löschen-Knopf | wie alt (fehlte) |
| E2 | Kein Fehlhinweis unter den Feldern, „Sichern“ nur gesperrt | wie alt |
| E3 | Keine Tracker-Auswahl im Editor (Zuordnung bleibt erhalten) | wie alt (Auswahl entfernt) |
| E4 | „Echte Haltestelle zuordnen“: höchstens 8 Vorschläge | wie alt |
| E5 | ÖPNV nach Fahrplan: Kapsel „Andere Linie“, Liniensuche „Linien in der Nähe“/„Linien“ mit Richtung und Entfernung | wie alt (fehlte) |
| E6 | ÖPNV-Fahrzeug: „Halte (n gewählt)“, Halt antippen setzt Start, fährt bis zum Endhalt | wie alt (fehlte) |
| E7 | Fahrzeug im Takt antippen: Rückfrage „369 Richtung …“, „Als ÖPNV-Fahrzeug anlegen“, „Hinführen“, Hinweis mit Abfahrtszeit | wie alt (vorher „Nicht mehr vorhanden“) |
| E8 | Offen: „Strecke nach Fahrplan“ in der ÖPNV-Leiste gab es früher nicht | bleibt bis zur Entscheidung |

## Navigation

| Nr | Alt | Jetzt |
|---|---|---|
| N1 | Fahrspuren immer (auch eine), 26 pt, nutzbare weiß, übrige gedämpft | wie alt (vorher erst ab zwei, weiß hinterlegt) |
| N2 | Sonderrechte-Schalter auch im ÖPNV-Modus, gesperrt ohne Routing auf dem Server | wie alt |
| N3 | Keine Zusatzzeilen „Umfährt Stau oder Sperrung“ und Überschlag-Hinweis | wie alt (entfernt) |
| N4 | Verbindung aufgeklappt: „5 Min. zu Fuß bis X“/„zum Ziel“, Fahrt mit „Richtung …“, „08:12 ab X“, „08:30 an Y · 6 Halte“, Echtzeit | wie alt (`Verbindungen.naviSchritte`) |
| N5 | Ortswahl: einheitliches Suchfeld (grau, Ecken 12, Höhe 38), Eingabetaste nimmt den ersten Vorschlag, sonst „Adresse nicht gefunden.“ | wie alt (vorher Glaskapsel, Fehlertext des Servers) |

## Fotos und Dateien (AttachmentsSection, MediaSheets, PhotoField)

| # | Element | Alt | Neu vorher | Stand |
|---|---|---|---|---|
| F1 | Kopf | „Fotos und Dateien (n)“, Fußnote zum Titelbild nur im Ziel-Editor | ohne Anzahl, keine Fußnote | iOS behoben (Kern: `Anhaenge.ueberschrift`, `TITELBILD_HINWEIS`) |
| F2 | Raster | Fotos und Dateien als Kacheln 84 pt (Datei: `doc.fill`/`waveform` + Name), Titelbild vorn mit Kapsel „Titelbild“ unten links | nur Fotos im Raster, Dateien als Zeilen, Stern oben rechts | iOS behoben (Kern: `geordnet`, `beschriftung`) |
| F3 | Hinzufügen | Auswahlblatt: „Foto aufnehmen“, „Fotos aus Mediathek“ (bis 30), „Datei“; bis 100 Anhänge, Dateien bis 15 MB | nur ein Foto aus der Mediathek | iOS behoben |
| F4 | Antippen | Auswahlblatt: Ansehen, „Als Titelbild verwenden“, Ersetzen, Entfernen; ohne Bearbeiten direkt ansehen | Vollbild, Kontextmenü | iOS behoben (Kern: `ersetzen`) |
| F5 | Fotoansicht | Vollbild mit Titel, „Schließen“, Teilen, Zoom per Fingern und Doppeltipp | schwarzer Hintergrund, Tippen schließt | iOS behoben (`Fotoansicht`) |
| F6 | Dateien ansehen | Systemvorschau (QuickLook) | – | iOS behoben |
| F7 | Fehler | orangefarbenes Dreieck mit Text im Abschnitt | roter Text | iOS behoben |
| F8 | Einzelfoto (Profilbild, Fahrzeugbild) | Zeile 64 pt, Auswahlblatt Aufnehmen/Mediathek/Entfernen | gleich | – |
| F9 | Verläufe unter „Mehr“ (HistoryScreens) | in der alten App nicht erreichbar (kein Aufrufer) | – | entfällt |
| F10 | Anschrift im Ziel-Editor (AddressCompletionField) | bis 3 Zeilen, Löschknopf beim Tippen, Vorschläge nur bei aktivem Feld, Titel + Ort ohne Symbol, nahe dem eigenen Standort | einzeilig, Vorschläge mit Stecknadel, ohne Ortsbezug | iOS behoben |
| F11 | Standortquelle, Unterwegs, Insassen, Tracker wählen (TargetMovementSection) | siehe E9 | gleich | – |
| F12 | Sonderbereich-Leiste (SpecialAreaBar) „Fertig“ | verlässt den Bereich und öffnet das Hauptmenü (Instanzen) | blieb auf der Karte | iOS behoben (`AppModell.hauptmenueOffen`) |
| F13 | Anlegen-Knöpfe auf der Karte (CreationControls) | siehe L2 und Plus-Tab | gleich | – |
