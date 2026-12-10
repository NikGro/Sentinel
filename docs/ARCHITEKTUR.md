# Architektur

```
 iPhone (SwiftUI)  ──┐                      ┌── SinoTrack-Tracker (H02 über TCP 5013)
 iPhone (SwiftUI)  ──┼─ HTTPS / WebSocket ──┤
 Kommandozentrale  ──┘   Reverse Proxy      ├── PAJ-Portal (Abruf alle 20 s)
                              │             ├── Valhalla (Wegenetz, nur intern)
                        Sentinel-Server ────┴── Argus Predict (Datenordner, nur lesend)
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
| `argus.ts` | Import von Argus-Predict-Prognosen |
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
| `Core/Services` | Lage (`LageStore`), Standort, Fotos, Routenführung, Fahndungsdaten, App-Sperre |
| `Features/` | Ansichten je Bereich: Karte, Ziele, Team, Chat, Lageübersicht, Einstellungen |
| `Shared/` | Wiederverwendete Bausteine und Gestaltung |

Die Ansichten lesen ausschließlich aus beobachtbaren Diensten (`@Observable`) und rufen deren Methoden auf.
Navigation: fünf Tabs (Lage, Ziele, Team, Chat, Mehr), darüber die Lageleiste als Tab-Zubehör.

## Bewusste Umwege (Prüfung 0.43)

Stellen, an denen SENTINEL nicht den direkten Weg geht, mit Entscheidung. „Behalten“ heißt: Es gibt heute keinen
direkten Weg, der dasselbe leistet.

| Stelle | Entscheidung | Begründung |
| --- | --- | --- |
| Apples Route als Durchfahrtspunkte für Valhalla (Staus ohne Sonderrechte) | Behalten | MapKit liefert Verkehr nur als Route, nicht je Abschnitt. Die Prüfung `isPlausible` verwirft schlechte Ergebnisse. Seit 0.43 zeigt die Karte Staus zusätzlich aus TomTom an. |
| Eigene Kartensteuerung (`MapEngine`) mit eigenen Gesten, versetzte Kameramitte | Behalten | Sie trägt die weiche Fahrt und den hohen Pfeil. Die MapKit-Bedienung kann beides nicht. Aufteilen der Datei folgt im Code-Review. |
| Routenlinie aus Lot und Vorlauf statt aus dem Fortschritt des Navigationskerns | Behalten | Der Kern meldet den Fortschritt zu selten für eine Linie, die unter dem Pfeil beginnt. |
| Sperrungen als Meidepunkte statt Flächen | Behalten | Valhalla nimmt Flächen nur begrenzt an. Die Punkte liegen alle 80 m mit Fahrtrichtung. |
| Parallel-Modus über Meidepunkte, Rückfall bei großem Umweg | Behalten | Es ist der einzige Weg, Valhalla eine Straße meiden zu lassen. |
| Wenden-Variante als zusätzliche Route | Behalten | Sie ist nötig, solange Valhalla die Startrichtung hart gewichtet. |
| Straße am eigenen Punkt: Server-Verzeichnis, Apples Umkehrsuche als Rückfall | Behalten | Die Umkehrsuche lag an Ecken daneben. Der Rückfall greift nur ohne Verzeichnis. |
| Vorlauf/Kreuzungen: Apples Umkehrsuche für die Straße des Ziels | Behalten | Sie wird nur genutzt, wenn das Ziel keine Straße im Verzeichnis trifft. |
