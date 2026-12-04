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
import de.nglab.sentinel.kern.modell.Zielart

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
data class Kurzzeile(val titel: String, val wert: String, val abschnitt: String = "")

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
) {
    companion object {
        const val STATUS = "Status"
        /** Zeile „Hält die A-Position“ der Kraft (die Plattform zeigt sie mit dem A-Zeichen in Rot). */
        const val HAELT_A = "Hält die A-Position"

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
                        ) + (if (o == null) listOf(Kurzzeile("", "Noch kein Standort bekannt.", "Standort")) else listOf(
                            Kurzzeile("Quelle", when (o.herkunft) {
                                Herkunft.Tracker -> "Tracker"
                                Herkunft.Abgestellt -> "Abgestellt"
                                Herkunft.Besatzung -> "Besatzung"
                                else -> "Von Hand"
                            }, "Standort"),
                            Kurzzeile("Stand", Format.vor(o.zeitMs, jetztMs), "Standort"),
                        )) + listOfNotNull(tracker?.let { Kurzzeile("GPS-Tracker", it.data.name, "Standort") }),
                        ort = o?.punkt,
                        aktionen = listOfNotNull(Kurzaktion.Hinfuehren.takeIf { o != null }, Kurzaktion.Verlauf),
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
                    Kurzinfo(
                        titel = d.titel.ifBlank { Formen.titel(d.typ) },
                        untertitel = listOfNotNull(Formen.titel(d.typ), ebene).joinToString(" · "),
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
                        ) + d.ziele.map { Kurzzeile(stand.ziele[it]?.data?.anzeigename ?: "Gelöschtes Ziel", "", "Alarm") } else emptyList()) +
                            listOfNotNull(d.notiz.takeIf { it.isNotBlank() }?.let { Kurzzeile("", it, "Notiz") }),
                        ort = p,
                        aktionen = listOfNotNull(
                            Kurzaktion.Hinfuehren.takeIf { !(d.typ == Form.OepnvLinie && d.fahrt == null) },
                            Kurzaktion.Bearbeiten,
                            // Verschieben steht wie früher im Bearbeiten-Fenster, nicht in der Übersicht.
                            Kurzaktion.Verlauf.takeIf { d.trackerId != null },
                        ),
                        fusszeile = "Zuletzt geändert von ${stand.name(m.updatedBy)}, ${Format.vor(m.updatedAt, jetztMs)}",
                    )
                }

                // Angetippte Spur einer Spur-Markierung: wie die Markierung selbst
                Objektart.Spur -> if (stand.markierungen[objekt.id] != null) fuer(stand, KartenObjekt(Objektart.Markierung, objekt.id), jetztMs, ich) else null
                else -> null
            }
        }
    }
}
