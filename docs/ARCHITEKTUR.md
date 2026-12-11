# Architektur

```
 iPhone (SwiftUI)  ──┐                      ┌── SinoTrack-Tracker (H02 über TCP 5013)
 iPhone (SwiftUI)  ──┼─ HTTPS / WebSocket ──┤
 Kommandozentrale  ──┘   Reverse Proxy      ├── PAJ-Portal (Abruf alle 20 s)
                              │             ├── Valhalla (Wegenetz, nur intern)
                        Sentinel-Server ────┴── Argus Predict (Rechenkern `argus/`, nur intern)
                              │
                           SQLite
```

## Grundsätze

- **Nur iOS, Apple Karten.** Entschieden am 10.12.: Android wird nicht weiterverfolgt (der Neubau samt Android liegt
  nur im Zweig `archiv/neubau-0.51`). Die Karte bleibt Apple Karten (MapKit). Wo MapKit etwas nicht direkt kann, ist
  die Behelfslösung gewollt. Ziel ist, diese Lösungen so sauber wie möglich zu bauen: gekapselt, getestet und
  dokumentiert. Ein Wechsel auf eine andere Kartenbibliothek ist kein Ziel (siehe „Bewusste Umwege“).

- **Der Server ist die einzige Quelle der Wahrheit.** Clients schicken Änderungswünsche, der Server prüft sie gegen
  das Schema (`server/src/schemas.ts`), speichert und verteilt das Ergebnis an alle. Auch der Absender übernimmt
  erst die Antwort des Servers.
- **Eine Lage je Server** (`server/src/lage.ts`). Vorbereitete Inhalte sind Ebenen im Status `entwurf`; sie werden
  nur an die Kommandozentrale verteilt, bis sie geladen werden.
- **Objekte und Kommandos.** Gemeinsame Objekte (Profil, Fahrzeug, Markierung, Zielperson, Tracker, Ebene, Nachricht)
  werden als Ganzes geschrieben, es gilt der letzte Stand. Alles mit Fachlogik (Moduswechsel, A-Position,
  Ein-/Aussteigen, letzter Standort, Zurücksetzen) läuft über Kommandos, die nur der Server ausführt.
- **Rückgängig/Wiederholen** führt jeder Client für die eigenen Schritte an Markierungen (`UndoStack`).

## Server (`server/src`)

| Datei | Aufgabe |
| --- | --- |
| `schemas.ts` | Datenmodell und Eingabeprüfung |
| `lage.ts` | Fachlogik der Lage, Moduswechsel, Bestreifung |
| `hub.ts` | WebSocket-Verteiler, Sichtbarkeit von Entwürfen |
| `auth.ts`, `security.ts` | Geräte, Sitzungen, Hashes, Ratenbegrenzung, Tresor |
| `http/` | Routen: öffentlich, Geräte, Kommandozentrale |
| `reach/reach.ts` | Weg-Zeit-Flächen (Valhalla, sonst Näherungsmodell) |
| `trackers/` | H02-Empfang (SinoTrack), PAJ-Abruf |
| `argus.ts` | Anbindung an den Argus-Predict-Rechenkern (HTTP, nur im Docker-Netz) |
| `voraussicht.ts` | Lagevoraussicht: wertet bei Argus aus, zeichnet die Kacheln als Flächen, frischt sie täglich auf |
| `release.ts` | App-Versionen und SideStore-Quelle |

### Protokoll (WebSocket `/api/v1/ws`, JSON)

Client → Server: `put {kind,id,data}`, `del {kind,id}`, `pos {p}`, `cmd {name,args}`, `ping`
Server → Client: `snapshot`, `put`, `del`, `operation`, `pos`, `tpos`, `online`, `bestreifungReset`, `ack`, `err`

## iOS-App (`ios/Sentinel`)

| Ordner | Inhalt |
| --- | --- |
| `App/` | Einstieg, Zusammenbau der Dienste (`AppModel`), Hauptnavigation |
| `Core/Domain` | Datenmodell, Funkrufname, Rückgängig-Verlauf (reine Logik, getestet) |
| `Core/Networking` | HTTP-Zugriff, WebSocket mit Wiederaufbau, Protokoll |
| `Core/Persistence` | Schlüsselbund, Geräteeinstellungen |
| `Core/Navigation` | Routenführung (`RouteFollower`), Netzwerkschicht des Navigationskerns, Apples Verkehrsvorgabe, Lage auf der Route |
| `Core/Services` | Lage (`LageStore`), Standort, Fotos, Fahndungsdaten, App-Sperre |
| `Features/` | Ansichten je Bereich: Karte, Ziele, Team, Chat, Lageübersicht, Einstellungen |
| `Shared/` | Wiederverwendete Bausteine und Gestaltung |

Die Ansichten lesen ausschließlich aus beobachtbaren Diensten (`@Observable`) und rufen deren Methoden auf.
Navigation: fünf Tabs (Lage, Ziele, Team, Chat, Mehr), darüber die Lageleiste als Tab-Zubehör.

## Bewusste Umwege (Prüfung 0.43, gekapselt 0.44)

Stellen, an denen SENTINEL nicht den direkten Weg geht, mit Entscheidung. „Behalten“ heißt: Es gibt heute keinen
direkten Weg, der dasselbe leistet. Seit 0.44 steckt jeder Umweg in einer eigenen Einheit mit klarer Schnittstelle;
die reine Rechnung darin ist ohne Karte und Netz getestet (`MapWorkaroundTests`, `RouteProjectionTests`,
`server/test/avoid.test.ts`).

| Stelle | Wo | Entscheidung | Begründung |
| --- | --- | --- | --- |
| Apples Route als Durchfahrtspunkte für Valhalla (Staus ohne Sonderrechte) | `Core/Navigation/TrafficGuide.swift` (`make`, `vias`, Prüfregel `accepts`), Antwort-Auswertung `OSRMRoute.swift`; Ablauf in `NaviRequestLoader` | Behalten | MapKit liefert Verkehr nur als Route, nicht je Abschnitt. `accepts` verwirft Schleifen und unnötige Umwege. Seit 0.43 zeigt die Karte Staus zusätzlich aus TomTom an. |
| Eigene Kartensteuerung mit eigenen Gesten | `Features/Map/Controls/MapEngine.swift` (Befehle, Nachführen), `MapEngine+Gestures.swift`, `MapEngineHelper.swift` (UIKit), `EngineCamera.swift` (`CameraMath`) | Behalten | Sie trägt die weiche Fahrt beim Anheften. Mit SwiftUIs Kameraposition steuerten zwei Stellen dieselbe Kamera. |
| Versetzte Kameramitte (Pfeil höher) | `PuckLift` in `EngineCamera.swift` | Behalten | MapKit kennt keinen Versatz der Kameramitte; der Versatz wird je Bild aus der Karte nachgemessen. |
| Routenlinie aus Lot und Vorlauf statt aus dem Fortschritt des Navigationskerns | `RouteProjection.remaining` in `Core/Navigation/RouteProjection.swift`; gezeichnet von `LiveRouteLayer` | Behalten | Der Kern meldet den Fortschritt zu selten für eine Linie, die unter dem Pfeil beginnt. |
| Sperrungen als Meidepunkte statt Flächen | `server/src/reach/avoid.ts` (Zusammenführen, Höchstzahl), Punkte je Quelle in `incidents.ts` und `closures.ts` | Behalten | Valhalla nimmt Flächen nur begrenzt an. Die Punkte liegen alle 80 m mit Fahrtrichtung. |
| Parallel-Modus über Meidepunkte, Rückfall bei großem Umweg | `meidepunkteFuerNavigation` in `avoid.ts`, Rückfall in `RouteService.navigation` | Behalten | Es ist der einzige Weg, Valhalla eine Straße meiden zu lassen. |
| Wenden-Variante als zusätzliche Route | `lockererStart` in `server/src/reach/route.ts` | Behalten | Sie ist nötig, solange Valhalla die Startrichtung hart gewichtet. |
| Straße am eigenen Punkt: Server-Verzeichnis, Apples Umkehrsuche als Rückfall | `Core/Services/LocationContext.swift` | Behalten | Die Umkehrsuche lag an Ecken daneben. Der Rückfall greift nur ohne Verzeichnis. |
| Vorlauf/Kreuzungen: Apples Umkehrsuche für die Straße des Ziels | `Core/Services/LeadPlanner.swift` | Behalten | Sie wird nur genutzt, wenn das Ziel keine Straße im Verzeichnis trifft. |

## Argus Predict (`argus/`)

Rechenkern der Lagevoraussicht (Python, LightGBM) im Container `Sentinel-Argus`, ohne veröffentlichten Port. Er hält
Projekte, Falldaten, Modelle und Vorhersagen im eigenen Datenordner (`ARGUS_DATA_DIR`, nie im Repo) und rechnet
Training, Vorhersage und Rückblick-Test als Hintergrundauftrag (einer zur Zeit). Die Vorhersage für die nächsten
10 Tage hält er selbst aktuell (täglich, nach jedem Training und sobald neue Fälle aufbereitet sind). Zurückliegende Tage bleiben 4 Wochen in der
Vorhersagedatei (Ringspeicher), damit man auch eine vergangene Schicht auswerten kann. Weitertrainieren übernimmt den
neuesten Datenbestand immer (mindestens 10 Runden, solange der Prüfwert höchstens 1 % schlechter wird).

**Importprüfung.** Jede Falldatei läuft vor der Übernahme durch `hwe/pruefung.py`. Harte Fehler (unlesbar, falsches
Trennzeichen, fehlende Pflichtspalten, kein lesbares Datum) lehnen die Datei mit Erklärung ab (HTTP 422, `fehlerliste`).
Sonst gleicht sie bekannte Spaltennamen an, vereinheitlicht Datum, Uhrzeit, Koordinaten und Straßenschreibweise und
meldet Hinweise: Lücken zum Bestand (über 14 Tage) und im Bestand, Doppelte (per Aktenzeichen, sonst über die
vereinheitlichten Pflichtspalten), nachgetragene Tatzeit-Enden, Orte außerhalb Hamburgs oder vertauschte Koordinaten,
Zeiten in der Zukunft. Das Ergebnis des letzten Imports steht in `faelle/import_pruefung.json` und als
`letzterImport` in der Projektansicht (App und Web).

**Gebiet.** Jedes Projekt rechnet auf 500-m-Kacheln mit festen Raummerkmalen (Zensus, Bodenrichtwerte, OSM,
HVV-Fahrplan). Beim ersten Training („Neu trainieren“) legen die äußersten Fälle das Gebiet fest: alle Hamburger
Kacheln, die die konvexe Hülle der Fallorte berühren (`projekt/gebiet/`). Grundlage ist der Hamburg-Satz (OSM aus dem Geofabrik-Extrakt Hamburg) unter
`statisch/hamburg/`, einmalig gebaut mit `docker exec Sentinel-Argus python -m hwe.gebiet` (10–30 Minuten, setzt nach
Abbruch fort). Projekte ohne eigenes Gebiet nutzen den alten PK-35-Satz in `statisch/`. Bundesweit geht es nicht,
weil Bodenrichtwerte (Geodienste Hamburg), Ferien/Feiertage und der Wetterpunkt nur für Hamburg vorliegen; das
Zensus-Gitter (Destatis) und OSM wären bundesweit verfügbar.

- `hwe/api.py`: interne HTTP-Schnittstelle (`/status`, `/projekte/…`, `/projekte/<p>/auswertung`).
- `hwe/gebiet.py`: Hamburg-Satz bauen, Projektgebiet aus den Fällen festlegen.
- `hwe/auswertung.py`: wählt für Zeitraum, Uhrzeit und Ansicht (Durchschnitt, Spitzenstunden) die Kacheln und
  schreibt Titel und Notiz wie die frühere Weboberfläche.

Der Sentinel-Server reicht die Verwaltung durch (`/api/v1/admin/argus/…`, App und Kommandozentrale) und legt zu jeder
Lagevoraussicht (Kartenobjekt `lagevoraussicht`) je Kachel eine Fläche mit `vorlageId` an. Kacheln sind nur über ihre
Lagevoraussicht änderbar und verschwinden mit ihr.
