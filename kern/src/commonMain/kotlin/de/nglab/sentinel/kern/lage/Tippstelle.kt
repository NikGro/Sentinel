package de.nglab.sentinel.kern.lage

import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.karte.KartenObjekt
import de.nglab.sentinel.kern.karte.Objektart
import de.nglab.sentinel.kern.modell.Form
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.navi.Querstrassen
import de.nglab.sentinel.kern.spur.Spurenlader

/**
 * Wert an der angetippten Stelle einer Linie bzw. Spur (gleich in iOS, Android und Web): Linien und Pfeile zeigen den
 * Weg vom Anfang und bis zum Ende, Spur-Markierungen Uhrzeit, Tempo und Quelle des nächsten Spurpunkts.
 */
object Tippstelle {
    /** So weit darf der Tipp neben der Linie liegen (die Engine wählt mit 24 pt Umkreis aus). */
    const val TOLERANZ_M = 250.0

    fun zeile(stand: LageStand, objekt: KartenObjekt, tipp: GeoPunkt?, spuren: Spurenlader?): Kurzzeile? {
        if (tipp == null || (objekt.art != Objektart.Markierung && objekt.art != Objektart.Spur)) return null
        val m = stand.markierungen[objekt.id]?.data ?: return null
        return when (m.typ) {
            Form.Linie, Form.Pfeil -> {
                if (m.punkte.size < 2) return null
                val bis = Querstrassen.entlang(m.punkte, tipp, TOLERANZ_M) ?: return null
                val gesamt = laenge(m.punkte)
                Kurzzeile("An der Stelle", "${Format.entfernung(bis)} vom Anfang, ${Format.entfernung((gesamt - bis).coerceAtLeast(0.0))} bis zum Ende")
            }
            Form.Verlauf -> spuren?.stelle(objekt.id, tipp, TOLERANZ_M)?.let { Kurzzeile("An der Stelle", it.text) }
            else -> null
        }
    }

    /** Kurzübersicht um die Zeile an der angetippten Stelle ergänzt (oben). */
    fun ergaenzen(info: Kurzinfo, stand: LageStand, objekt: KartenObjekt, tipp: GeoPunkt?, spuren: Spurenlader?): Kurzinfo =
        zeile(stand, objekt, tipp, spuren)?.let { info.copy(zeilen = listOf(it) + info.zeilen) } ?: info

    fun laenge(punkte: List<GeoPunkt>): Double = punkte.zipWithNext { a, b -> a.distanz(b) }.sum()
}
