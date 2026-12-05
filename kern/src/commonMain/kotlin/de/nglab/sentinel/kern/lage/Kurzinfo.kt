package de.nglab.sentinel.kern.lage

import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.karte.Farben
import de.nglab.sentinel.kern.karte.Formen
import de.nglab.sentinel.kern.karte.KartenObjekt
import de.nglab.sentinel.kern.karte.Objektart
import de.nglab.sentinel.kern.karte.Symbol
import de.nglab.sentinel.kern.modell.Ausloeser
import de.nglab.sentinel.kern.modell.Form
import de.nglab.sentinel.kern.modell.Fortbewegung
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.modell.Markierung
import de.nglab.sentinel.kern.modell.Zielart
import de.nglab.sentinel.kern.oepnv.OepnvSimulation

/** Aktionen der Kurzübersicht; die Plattform zeigt sie als Knöpfe in dieser Reihenfolge. */
enum class Kurzaktion(val titel: String) {
    Hinfuehren("Hinführen"),
    Bearbeiten("Bearbeiten"),
    Verschieben("Verschieben"),
    StandortSetzen("Standort setzen"),
    Anrufen("Anrufen"),
    Verlauf("Verlauf"),
    Details("Details"),
}

/**
 * Zeile der Kurzübersicht: Bezeichnung und Wert, im benannten Abschnitt (leer: Abschnitt ohne Überschrift).
 * Ohne Bezeichnung steht der Wert als Text für sich (z. B. eine Notiz), ohne Wert die Bezeichnung als Hinweis.
 */
/** `symbol`: Symbol vor der Zeile (z. B. Ziele eines Alarmbereichs), sonst keins. */
data class Kurzzeile(val titel: String, val wert: String, val abschnitt: String = "", val symbol: Symbol? = null)

/**
 * Inhalt der Kurzübersicht eines angetippten Objekts, gemeinsam für alle Plattformen: Kopfzeile (Symbol, Farbe,
 * Titel, Untertitel), Zeilen mit Ort, Zeit und Entfernung, und die passenden Aktionen.
 */
data class Kurzinfo(
    val titel: String,
    val untertitel: String,
    val farbe: String,
    val symbol: Symbol,
    val zeilen: List<Kurzzeile>,
    val ort: GeoPunkt?,
    val aktionen: List<Kurzaktion>,
    val telefon: String? = null,
    /** Klein unter dem Inhalt, z. B. „Zuletzt geändert von …“. */
    val fusszeile: String? = null,
    /** Fußnote unter einem Abschnitt (Abschnittstitel → Text), z. B. die Datenquelle unter „Fahrt“. */
    val fussnoten: Map<String, String> = emptyMap(),
) {
    companion object {
        const val STATUS = "Status"
        /** Abschnitt ohne Überschrift mit dem Prognosefaktor einer Argus-Zelle. */
        const val PROGNOSE = "Prognose"
        const val PROGNOSEZELLE = "Prognosezelle"
        const val PROGNOSE_HINWEIS = "Wie viel wahrscheinlicher hier ein Ereignis ist als im Durchschnitt des Gebiets."
        /** Abschnitte, deren Name nur zum Gruppieren dient und nicht als Überschrift erscheint. */
        val OHNE_UEBERSCHRIFT: Set<String> = setOf(PROGNOSE)

        fun zielsymbol(art: Zielart): Symbol = when (art) {
            Zielart.Person -> Symbol.Person
            Zielart.Fahrzeug -> Symbol.Zielfahrzeug
            Zielart.Objekt -> Symbol.Objekt
        }
        /** Zeile „Hält die A-Position“ der Kraft (die Plattform zeigt sie mit dem A-Zeichen in Rot). */
        const val HAELT_A = "Hält die A-Position"
        const val KEIN_STANDORT = "Noch kein Standort bekannt."
        const val FAHRT = "Fahrt"
        /** Verlässlichkeit der Position (die Plattform zeigt sie klein mit Symbol und Farbe). */
        const val ECHTZEIT = "Position nach Echtzeit"
        const val FAHRPLAN = "Position nach Fahrplan, keine Echtzeit"
        const val GESCHAETZT = "Position geschätzt (typisches Tempo)"
        /** Zeile mit Countdown: Wert ist der Zeitpunkt in ms, die Plattform zählt sekündlich herunter ([Format.countdown]). */
        const val VERSCHWINDET = "Verschwindet in"

        /** Abschnitt „Fahrt“ einer ÖPNV-Markierung wie bisher: Abschnitt, nächster Halt, Ankunft, Verlässlichkeit, Takt, Ablauf. */
        fun fahrt(d: Markierung, jetztMs: Long): List<Kurzzeile> {
            val linie = d.linie ?: return emptyList()
            if (!d.typ.istOepnv) return emptyList()
            val z = mutableListOf<Kurzzeile>()
            val namen = d.haltNamen
            if (namen.isNotEmpty()) z += Kurzzeile("Abschnitt", "${namen.first()} → ${namen.last()} (${namen.size} Halte)", FAHRT)
            val abfahrt = d.zeit
            if ((d.typ == Form.OepnvFahrzeug || d.hatEchtesFahrzeug) && abfahrt != null) {
                val zustand = d.fahrt?.let { OepnvSimulation.zustand(d.punkte, d.weg, it.zeiten, linie.typ, jetztMs) }
                    ?: OepnvSimulation.zustand(d.punkte, d.weg, linie.typ, abfahrt, jetztMs)
                val name = zustand?.let { namen.getOrNull(it.naechsterHalt) }
                z += if (zustand != null && name != null) Kurzzeile(if (zustand.amHalt) "Hält in" else "Nächster Halt", name, FAHRT)
                else Kurzzeile("Status", if (jetztMs < abfahrt) "Abfahrt ${Format.uhrzeit(abfahrt)}" else "Angekommen", FAHRT)
                OepnvSimulation.ende(d)?.let { z += Kurzzeile("Ankunft Endhalt", Format.uhrzeit(it), FAHRT) }
                val f = d.fahrt
                z += Kurzzeile("", when {
                    f == null -> GESCHAETZT
                    f.echtzeit == true && f.stand != null && jetztMs - f.stand < 180_000 -> ECHTZEIT
                    else -> FAHRPLAN
                }, FAHRT)
            }
            if (d.typ == Form.OepnvLinie) d.takt?.let { z += Kurzzeile("Fahrzeuge im Takt", "alle $it Min.", FAHRT) }
            d.ablauf?.let { z += Kurzzeile(VERSCHWINDET, it.toString(), FAHRT) }
            return z
        }

        const val VERLAUF = "Standortverlauf"
        const val IM_VERLAUF_OEFFNEN = "Im Verlauf öffnen"

        /** Abschnitt „Standortverlauf“ eines Objekts „Verlauf …“ wie bisher: Von, Bis (oder „jetzt (läuft mit)“), Spuren. */
        fun verlauf(stand: LageStand, d: Markierung, jetztMs: Long): List<Kurzzeile> {
            if (d.typ != Form.Verlauf || d.istStandortspur) return emptyList()
            val von = d.zeitVon ?: return emptyList()
            return listOf(
                Kurzzeile("Von", Format.datumUhrzeit(von), VERLAUF),
                Kurzzeile("Bis", d.zeitBis?.let { Format.datumUhrzeit(it) } ?: "jetzt (läuft mit)", VERLAUF),
            ) + d.spuren.map { Kurzzeile("", de.nglab.sentinel.kern.spur.Verlaufsfenster.verlaufFuer(stand, it).titel, VERLAUF) }
        }

        /** `null`, wenn das Objekt nicht (mehr) in der Lage ist. `ich`: eigener Standort für die Entfernung. */
        fun fuer(stand: LageStand, objekt: KartenObjekt, jetztMs: Long, ich: GeoPunkt?): Kurzinfo? {
            // Inhalt und Abschnitte wie die Kurzübersichten der bisherigen App.
            return when (objekt.art) {
                Objektart.Kraft -> {
                    val f = stand.fahnder[objekt.id] ?: return null
                    val pos = stand.positionen[f.id]
                    val istA = stand.einsatz.a?.memberId == f.id
                    val online = stand.istOnline(f.id)
                    Kurzinfo(
                        titel = f.data.spitzname,
                        untertitel = if (f.id == stand.ichId) "Eigener Standort" else "Fahnder",
                        farbe = Farben.KRAEFTE,
                        symbol = Symbol.Person,
                        zeilen = listOfNotNull(
                            Kurzzeile("Dienst", if (!f.data.aktiv) "Ruhemodus" else if (online) "Verbunden" else "Nicht verbunden", STATUS),
                            Kurzzeile("Unterwegs", stand.fortbewegungText(f.data), STATUS),
                            Kurzzeile("Position", pos?.let { Format.vor(it.ts, jetztMs) } ?: "unbekannt", STATUS),
                            pos?.spd?.takeIf { it > 1 }?.let { Kurzzeile("Geschwindigkeit", Format.kmh(it), STATUS) },
                            Kurzzeile(HAELT_A, "", STATUS).takeIf { istA },
                            f.data.telefon.takeIf { it.isNotBlank() }?.let { Kurzzeile("Handynummer", it, STATUS) },
                        ),
                        ort = pos?.punkt,
                        aktionen = listOfNotNull(
                            Kurzaktion.Hinfuehren.takeIf { pos != null && f.id != stand.ichId },
                            Kurzaktion.Anrufen.takeIf { f.data.telefon.isNotBlank() && f.id != stand.ichId },
                            Kurzaktion.Verlauf,
                        ),
                        telefon = f.data.telefon.takeIf { it.isNotBlank() },
                    )
                }

                Objektart.Fahrzeug -> {
                    val v = stand.fahrzeuge[objekt.id] ?: return null
                    val o = stand.ortung(v)
                    val insassen = stand.insassen(v.id)
                    val tracker = v.data.trackerId?.let { stand.tracker[it] }
                    Kurzinfo(
                        titel = v.data.funkrufname,
                        untertitel = v.data.bezeichnung,
                        farbe = Farben.KRAEFTE,
                        symbol = Symbol.Fahrzeug,
                        zeilen = listOfNotNull(
                            v.data.bezeichnung.takeIf { it.isNotBlank() }?.let { Kurzzeile("", it, "Fahrzeug") },
                            v.data.kennzeichen.takeIf { it.isNotBlank() }?.let { Kurzzeile("Kennzeichen", it, "Fahrzeug") },
                            Kurzzeile("Besatzung", insassen.joinToString(", ") { it.data.spitzname }.ifBlank { "Unbesetzt" }, "Fahrzeug"),
                        ) + (if (o == null) listOf(Kurzzeile("", KEIN_STANDORT, "Standort")) else listOf(
                            Kurzzeile("Quelle", when (o.herkunft) {
                                Herkunft.Tracker -> "Tracker"
                                Herkunft.Abgestellt -> "Abgestellt"
                                Herkunft.Besatzung -> "Besatzung"
                                else -> "Von Hand"
                            }, "Standort"),
                            Kurzzeile("Stand", Format.vor(o.zeitMs, jetztMs), "Standort"),
                        )) + listOfNotNull(tracker?.let { Kurzzeile("GPS-Tracker", Trackeranzeige.titel(it.data), "Standort") }),
                        ort = o?.punkt,
                        // Wie bisher: Hinführen (blauer Knopf) und Bearbeiten; der Verlauf steht im Plus-Menü.
                        aktionen = listOfNotNull(Kurzaktion.Hinfuehren.takeIf { o != null }, Kurzaktion.Bearbeiten),
                    )
                }

                Objektart.Ziel -> {
                    val z = stand.ziele[objekt.id] ?: return null
                    val o = stand.ortung(z, jetztMs)
                    // Die Plattform zeigt darunter die ganze Zielansicht (wie bisher); hier nur Kopf und Aktionen.
                    Kurzinfo(
                        titel = z.data.anzeigename,
                        untertitel = listOfNotNull(
                            when (z.data.art) { Zielart.Person -> "Zielperson"; Zielart.Fahrzeug -> "Zielfahrzeug"; Zielart.Objekt -> "Zielobjekt" },
                            z.data.zweiteZeile,
                        ).joinToString(" · "),
                        farbe = Farben.ZIELE,
                        symbol = when (z.data.art) { Zielart.Person -> Symbol.Person; Zielart.Fahrzeug -> Symbol.Zielfahrzeug; Zielart.Objekt -> Symbol.Objekt },
                        zeilen = emptyList(),
                        ort = o?.punkt,
                        aktionen = listOfNotNull(Kurzaktion.Hinfuehren.takeIf { o != null }, Kurzaktion.Bearbeiten, Kurzaktion.Verlauf, Kurzaktion.StandortSetzen),
                        fusszeile = "Zuletzt geändert von ${stand.name(z.updatedBy)}, ${Format.vor(z.updatedAt, jetztMs)}",
                    )
                }

                Objektart.Markierung -> {
                    val m = stand.markierungen[objekt.id] ?: return null
                    val d = m.data
                    val p = stand.ortung(d, jetztMs)
                    val ebene = stand.ebenen[d.layerId]?.data?.name
                    val oepnvTitel = d.linie?.takeIf { d.typ.istOepnv && (d.titel.isBlank() || d.titel == "${it.ref} → ${it.richtung}") }?.richtung
                    val fahrt = fahrt(d, jetztMs)
                    // Argus-Prognosezelle wie bisher: eigener Titel, Faktor mit Erklärung, „Details“ statt „Notiz“, nicht bearbeitbar.
                    val zelle = d.wert != null
                    val artTitel = if (zelle) PROGNOSEZELLE else Formen.titel(d.typ)
                    val bearbeitbar = !zelle && stand.ebenen[d.layerId]?.data?.art != "argus"
                    Kurzinfo(
                        titel = oepnvTitel ?: d.titel.ifBlank { artTitel },
                        untertitel = listOfNotNull(artTitel.takeIf { d.titel.isNotBlank() }, ebene).joinToString(" · "),
                        farbe = d.farbe,
                        symbol = if (d.typ == Form.Marker) Symbol.vonGespeichert(d.symbol) else Formen.symbol(d.typ),
                        zeilen = listOfNotNull(
                            d.zeit?.takeIf { d.typ == Form.Fahndungsraum }?.let { Kurzzeile("Letzte Sichtung", "${Format.uhrzeit(it)}, ${Format.vor(it, jetztMs)}") },
                            d.radius?.takeIf { d.typ == Form.Kreis || d.typ == Form.Haltestellen }?.let { Kurzzeile("Umkreis", Format.entfernung(it)) },
                            d.trackerId?.let { Kurzzeile("Standort", "Tracker ${stand.tracker[it]?.data?.name ?: "unbekannt"}") },
                            d.ablauf?.takeIf { !d.typ.istOepnv }?.let { Kurzzeile("Löscht sich", Format.ablauf(it, jetztMs)) },
                        ) + (if (d.typ == Form.Geofence) listOfNotNull(
                            Kurzzeile("Auslöser", if (d.ausloeser == Ausloeser.Betreten) "Betreten" else "Verlassen", "Alarm"),
                            d.radius?.let { Kurzzeile("Radius", Format.entfernung(it), "Alarm") },
                        ) + d.ziele.map { id -> stand.ziele[id]?.data.let { z -> Kurzzeile(z?.anzeigename ?: "Gelöschtes Ziel", "", "Alarm", z?.let { zielsymbol(it.art) }) } } else emptyList()) +
                            fahrt + verlauf(stand, d, jetztMs) +
                            listOfNotNull(
                                d.wert?.let { Kurzzeile("Prognosefaktor", Format.dezimal(it, 1), PROGNOSE) },
                                d.notiz.takeIf { it.isNotBlank() }?.let { Kurzzeile("", it, if (zelle) "Details" else "Notiz") },
                            ),
                        ort = p,
                        aktionen = listOfNotNull(
                            Kurzaktion.Hinfuehren.takeIf { d.typ != Form.OepnvLinie || d.hatEchtesFahrzeug },
                            Kurzaktion.Bearbeiten.takeIf { bearbeitbar },
                            // Verschieben steht wie früher im Bearbeiten-Fenster, nicht in der Übersicht.
                            // Tracker: dessen Verlauf; Objekt „Verlauf …“: „Im Verlauf öffnen“ im Abschnitt Standortverlauf.
                            Kurzaktion.Verlauf.takeIf { d.trackerId != null || d.typ == Form.Verlauf },
                        ),
                        fusszeile = "Zuletzt geändert von ${stand.name(m.updatedBy)}, ${Format.vor(m.updatedAt, jetztMs)}",
                        fussnoten = buildMap {
                            if (fahrt.isNotEmpty()) put(FAHRT,
                                if (d.fahrt == null) "Positionen nach typischem Tempo geschätzt, keine Echtzeitdaten." else "Daten: Transitous (DELFI u. a.), Echtzeit wo verfügbar.")
                            if (zelle) put(PROGNOSE, PROGNOSE_HINWEIS)
                        },
                    )
                }

                // Angetippte Spur einer Spur-Markierung: wie die Markierung selbst
                Objektart.Spur -> if (stand.markierungen[objekt.id] != null) fuer(stand, KartenObjekt(Objektart.Markierung, objekt.id), jetztMs, ich) else null
                else -> null
            }
        }
    }
}
