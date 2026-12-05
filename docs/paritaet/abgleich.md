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
