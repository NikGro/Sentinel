# Bedienkonzept

Gleiche Aufgabe im gleichen Zusammenhang sieht überall gleich aus und bedient sich gleich. Für jede Aufgabe gibt es
genau ein Bauteil. Vor jedem neuen Bedienelement: im Code nach dem passenden Bauteil suchen (`ios/Sentinel/Shared/`)
und es verwenden oder erweitern, statt etwas Ähnliches neu zu bauen.

Prüfung: `python3 tools/bedienkonzept_pruefen.py` (läuft in der iOS-Pipeline vor Test und Archiv). Begründete
Abweichungen werden mit `// bedienkonzept: ausnahme (Grund)` in derselben oder der Zeile darüber markiert.

## Bauteile je Aufgabe

| Aufgabe | Bauteil | Datei |
|---|---|---|
| Ziel, Fahnder, Fahrzeug oder Tracker aus einer Liste wählen (einfach oder mehrfach) | `ChoiceSheet` mit `ChoiceMode.single` bzw. `.multiple` | `Shared/ChoiceList.swift` |
| Eine Zeile in einer Auswahlliste | `ChoiceRow` | `Shared/ChoiceList.swift` |
| Gewählte Einträge in einem Formular zeigen | `ChoicePills` + `ChoicePlusButton` | `Shared/ChoiceList.swift` |
| Tracker zuordnen | `TrackerChoiceSheet` (mit „Kein Tracker“) | `Shared/ChoiceList.swift` |
| Mehrfachauswahl in einer Liste | `SelectionHeader` oben, `SelectionActionBar` unten (wie Mail) | `Shared/SelectionBars.swift` |
| Runder Knopf (Karte, Kopfzeile, Leisten) | `GlassCircleButton` `.regular` (44), `.card` (44 wie `.regular`, Kopf von Karten und Kurzübersicht, Symbol links ebenso 44) oder `.small` (32, neben Pillen); Hauptaktion `prominent` | `Shared/GlassCircleButton.swift` |
| Hauptaktion in einer Glasleiste („Fertig“, „Start“) | `.buttonStyle(.glassProminent)` | – |
| Löschen | `.confirmsDeletion(…)`, Titel „„Name“ für alle löschen?“ | `Shared/DeleteConfirmation.swift` |
| Verlassen / Aussteigen | `GetOutButtonStyle`: nur Text, rote Kapsel | `Features/Targets/TargetMovementSection.swift` |
| Kopfzeile eines Tabs | `TabHeader` | `Shared/` |
| Suche in Auswahllisten | `ChoiceSearchField` | `Shared/ChoiceList.swift` |

## Regeln

- **Löschen** fragt immer nach, auch beim Wischen und im Menü. Im Editor unten ein roter Knopf „<Art> löschen“ mit
  Mülleimer. Text der Rückfrage: „„Name“ für alle löschen?“, darunter, was zusätzlich verschwindet.
- **Werkzeugleisten:** Ansichten schließen mit `xmark` und `role: .close` („Schließen“). Editoren: links `xmark` mit
  `role: .cancel` („Abbrechen“), rechts `checkmark` mit `role: .confirm` („Sichern“). „Fertig“: `checkmark`,
  `role: .confirm`.
- **Keine gefüllten Systemknöpfe** (`.borderedProminent`) – Glas (`.glass`, `.glassProminent`) oder Listenzeilen.
- **Keine Abhaklisten von Hand** (`Image(systemName: "checkmark")` in eigener Zeile): Auswahl über `ChoiceSheet`.
- **Keine langen Aufklappmenüs** für Ziele oder Kräfte (`ForEach(lage.sortedTargets)` in einem `Menu`).
- **Kopfzeilen-Knöpfe** (TabHeader und Navigationsleiste) zeigen ihr Symbol in Primärfarbe (weiß bzw. schwarz), nie
  blau; blau gefüllt ist nur die Hauptaktion (`prominent`).
- **Unterseiten einer Liste** (z. B. eine Ziele-Gruppe) haben dasselbe Suchfeld (`SearchField`) wie die Hauptseite.
- **Werkzeugleisten-Knöpfe** in `.confirmationAction`/`.cancellationAction` immer mit Symbol und Rolle (wird geprüft).
- **Editor-Titel:** beim Anlegen „Neu: <Art>“ (bzw. „Neues Fahrzeug“, „Neue Gruppe“), beim Ändern „<Art> bearbeiten“
  (wird geprüft).
- **Blätter über der Karte** öffnen mit `presentationDetents([.medium, .large])`, damit die Karte sichtbar bleibt
  (Ausnahmen: Suche knapp volle Höhe, Kurzübersicht mit eigener niedriger Stufe, in der sie immer öffnet). **Lange Formulare** (Ziel, Kraft,
  Fahrzeug, Instanz, Paket) öffnen in voller Höhe, **kurze Eingaben** (Funkkanal) mit fester Höhe.
- **Leere Zustände:** in Listen eine Zeile mit kurzem sekundärem Text, der sagt, wie man etwas anlegt; ist eine ganze
  Ansicht leer oder ihr Gegenstand entfernt, `ContentUnavailableView`.
- **Farben:** Rot nur für Löschen, Verlassen/Aussteigen, Notfall und Sonderrechte, Fehlermeldungen sowie Stecknadeln
  auf der Karte (Suchtreffer, Navigationsziel, wie in Apple Karten); Akzent über `.tint`, nicht von Hand.
- **Schrift:** Textstile (`.headline`, `.caption` …); feste Größen nur für Symbole in Knöpfen und Kartensymbole.

## Erlaubte Abweichungen

- Kartenleiste: ToA- und SOS-Knopf in `Theme.barHeight`, SOS rot.
- Tachoanzeige auf der Karte (Glaskreis, aber kein Knopf).
- Weißer „Öffnen“-Knopf auf farbigen Hinweisbannern.
- Kleine feste Mengen (Zeitraum, Fortbewegung, Kartenstil): `PillPicker` oder `Menu` statt Auswahlliste.
- Haltestellen-Zuordnung mit Linienabzeichen und Entfernung.
- Reine Anzeigen von Kräften oder Zielen (keine Auswahl) dürfen über die Lage iterieren.

## Sichtkontrolle

Der UI-Rundgang (`ios/SentinelUITests/RundgangTests.swift`) legt Bildschirmfotos der wichtigsten Ansichten ab. Neue
oder geänderte Bedienmuster bekommen dort ein eigenes Foto.
