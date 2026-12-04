package de.nglab.sentinel.kern.lage

import de.nglab.sentinel.kern.karte.Formen
import de.nglab.sentinel.kern.karte.KartenObjekt
import de.nglab.sentinel.kern.karte.Objektart
import de.nglab.sentinel.kern.karte.Symbol
import de.nglab.sentinel.kern.modell.Form
import de.nglab.sentinel.kern.modell.Fortbewegung
import de.nglab.sentinel.kern.modell.Zielart
import de.nglab.sentinel.kern.navi.Naviziel
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.oepnv.OepnvSimulation

/** Objekt der Lage als Suchtreffer; `live` = bewegt sich und wird laufend nachgeführt. */
data class Objekttreffer(val objekt: KartenObjekt, val punkt: GeoPunkt?, val titel: String, val art: String, val live: Boolean)

/**
 * Objekte der Lage in der Suche (iOS, Android, Web gleich): A-Position zuerst, dann Kräfte, Ziele, Markierungen.
 * Bewegte Treffer (frische Position von Gerät, Tracker oder Besatzung, ÖPNV-Fahrzeug unterwegs) tragen „live“.
 */
object Objektsuche {
    /** Eine Position ist „live“, solange sie nicht älter ist als das. */
    const val LIVE_MS = 120_000L
    const val LIVE_TEXT = "live"

    fun treffer(stand: LageStand, text: String, jetztMs: Long, hoechstens: Int = 8): List<Objekttreffer> {
        val t = text.trim().lowercase()
        val ergebnis = ArrayList<Objekttreffer>()
        fun kraftLive(id: String) = stand.istOnline(id) && (stand.positionen[id]?.let { jetztMs - it.ts <= LIVE_MS } ?: false)
        stand.aHalter?.let { a ->
            if (t.isEmpty() || "a-position".contains(t) || a.data.spitzname.lowercase().contains(t)) {
                ergebnis += Objekttreffer(KartenObjekt(Objektart.Kraft, a.id), stand.positionen[a.id]?.punkt, "A-Position (${a.data.spitzname})", "Fahnder", kraftLive(a.id))
            }
        }
        if (t.isEmpty()) return ergebnis
        // Wie bisher: Wer in einem Fahrzeug sitzt, wird über das Fahrzeug gefunden (Besatzung im Untertitel).
        for (f in stand.aktiveKraefte) if (f.id != stand.einsatz.a?.memberId && stand.fahrzeugVon(f.data) == null && f.data.spitzname.lowercase().contains(t)) {
            ergebnis += Objekttreffer(KartenObjekt(Objektart.Kraft, f.id), stand.positionen[f.id]?.punkt, f.data.spitzname, "Fahnder", kraftLive(f.id))
        }
        // Funkrufnamen auch ohne Leer- und Trennzeichen („p3524“ findet „P 35/24“).
        fun kern(x: String) = x.lowercase().filter { it.isLetterOrDigit() }
        val ohneLeer = kern(t)
        for (v in stand.fahrzeugeSortiert) if (stand.imEinsatz(v)) {
            val o = stand.ortung(v) ?: continue
            val besatzung = stand.insassen(v.id).map { it.data.spitzname }
            if ((ohneLeer.isEmpty() || !kern(v.data.funkrufname).contains(ohneLeer)) && besatzung.none { it.lowercase().contains(t) }) continue
            ergebnis += Objekttreffer(KartenObjekt(Objektart.Fahrzeug, v.id), o.punkt, v.data.funkrufname,
                besatzung.joinToString(", ").ifEmpty { "Fahrzeug" }, o.herkunft != Herkunft.Abgestellt && jetztMs - o.zeitMs <= LIVE_MS)
        }
        for (z in stand.zieleSortiert) if (z.data.anzeigename.lowercase().contains(t) || z.data.kennzeichen.lowercase().contains(t)) {
            val o = stand.ortung(z, jetztMs, 0)
            val live = o != null && o.herkunft !in setOf(Herkunft.Hand, Herkunft.Abgestellt) && jetztMs - o.zeitMs <= LIVE_MS
            ergebnis += Objekttreffer(KartenObjekt(Objektart.Ziel, z.id), o?.punkt, z.data.anzeigename, "Ziel", live)
        }
        for (m in stand.sichtbareMarkierungen(jetztMs, emptySet())) if (m.data.titel.isNotBlank() && m.data.titel.lowercase().contains(t)) {
            val d = m.data
            val live = when {
                d.typ.istOepnv -> d.zeigtFahrzeug && (OepnvSimulation.fahrzeugSichtbar(d, jetztMs) || OepnvSimulation.taktFahrzeuge(d, jetztMs).isNotEmpty())
                d.trackerId != null -> stand.trackerPositionen[d.trackerId]?.let { jetztMs - it.ts <= LIVE_MS } ?: false
                else -> false
            }
            ergebnis += Objekttreffer(KartenObjekt(Objektart.Markierung, m.id), stand.ortung(d, jetztMs), d.titel, "Markierung", live)
        }
        return ergebnis.take(hoechstens)
    }
}

/** Eintrag der Liste „Zu Objekten navigieren“. */
data class Objekteintrag(
    val ziel: Naviziel,
    val titel: String,
    val untertitel: String,
    val symbol: Symbol,
    val live: Boolean,
    /** Entfernung vom eigenen Standort in Metern, wenn bekannt. */
    val meter: Double?,
)

data class Objektabschnitt(val titel: String, val eintraege: List<Objekteintrag>, val fusszeile: String? = null)

/**
 * Liste „Zu Objekten navigieren“ (iOS, Android gleich): oben die A-Position und, wenn die A Bus oder Bahn fährt,
 * „Zur Linie der A“; darunter Kräfte, Ziele, Fahndungsräume und Marker, jeweils nach Entfernung.
 */
object Objektliste {
    const val TITEL = "Zu Objekten navigieren"
    const val ZUR_A = "Zur A-Position"
    const val ZUR_LINIE_DER_A = "Zur Linie der A: nächste Haltestelle"
    const val A_FUSSZEILE = "Wechselt die A, führt die Route automatisch zur neuen A."

    fun abschnitte(stand: LageStand, jetztMs: Long, ich: GeoPunkt?, filter: String = ""): List<Objektabschnitt> {
        val f = filter.trim().lowercase()
        fun passt(vararg t: String) = f.isEmpty() || t.any { it.lowercase().contains(f) }
        fun meter(p: GeoPunkt?) = if (p != null && ich != null) ich.distanz(p) else null
        fun frisch(ts: Long?) = ts != null && jetztMs - ts <= Objektsuche.LIVE_MS
        val ergebnis = ArrayList<Objektabschnitt>()
        val a = stand.aHalter
        if (a != null && !stand.haeltA && passt(ZUR_A, a.data.spitzname)) {
            val eintraege = arrayListOf(Objekteintrag(Naviziel.APosition, ZUR_A, "${stand.beschriftung(a.data)}, ${stand.fortbewegungText(a.data)}",
                Symbol.Mensch, true, meter(stand.aPosition?.punkt)))
            if (stand.aImOepnv) {
                val linie = a.data.oepnv
                val naechster = stand.einsatz.ueberschlagen.naechste.firstOrNull()?.name
                val hinweis = listOfNotNull(linie?.let { "${it.linie} Richtung ${it.richtung}" }, naechster?.let { "nächster Halt $it" }).joinToString(", ")
                eintraege += Objekteintrag(Naviziel.Ueberschlagend(Naviziel.APosition), ZUR_LINIE_DER_A, hinweis,
                    Symbol.Bahn, true, null)
            }
            ergebnis += Objektabschnitt("", eintraege, A_FUSSZEILE)
        }
        fun ziel(art: Objektart, id: String) = Naviziel.Objekt(KartenObjekt(art, id))
        val kraefte = ArrayList<Objekteintrag>()
        for (k in stand.aktiveKraefte) if (k.id != stand.ichId && stand.fahrzeugVon(k.data) == null && passt(k.data.spitzname)) {
            val pos = stand.positionen[k.id]
            kraefte += Objekteintrag(ziel(Objektart.Kraft, k.id), k.data.spitzname, stand.fortbewegungText(k.data),
                when (k.data.fortbewegung) { Fortbewegung.Fahrzeug -> Symbol.Fahrzeug; Fortbewegung.Oepnv -> Symbol.Oepnv; else -> Symbol.Fuss },
                stand.istOnline(k.id) && frisch(pos?.ts), meter(pos?.punkt))
        }
        for (v in stand.fahrzeugeSortiert) if (stand.imEinsatz(v)) {
            val o = stand.ortung(v) ?: continue
            val besatzung = stand.insassen(v.id).joinToString(", ") { it.data.spitzname }
            if (!passt(v.data.funkrufname, besatzung)) continue
            kraefte += Objekteintrag(ziel(Objektart.Fahrzeug, v.id), v.data.funkrufname, besatzung.ifEmpty { if (o.herkunft == Herkunft.Abgestellt) "Abgestellt" else v.data.bezeichnung },
                Symbol.Fahrzeug, o.herkunft != Herkunft.Abgestellt && frisch(o.zeitMs), meter(o.punkt))
        }
        val ziele = ArrayList<Objekteintrag>()
        for (z in stand.zieleSortiert) if (stand.zielSichtbar(z.id) && passt(z.data.anzeigename, z.data.kennzeichen)) {
            val o = stand.ortung(z, jetztMs, 0) ?: continue
            val (art, sym) = when (z.data.art) {
                Zielart.Person -> "Zielperson" to Symbol.Person
                Zielart.Fahrzeug -> "Zielfahrzeug" to Symbol.Zielfahrzeug
                Zielart.Objekt -> "Zielobjekt" to Symbol.Objekt
            }
            ziele += Objekteintrag(ziel(Objektart.Ziel, z.id), z.data.anzeigename, art, sym,
                o.herkunft !in setOf(Herkunft.Hand, Herkunft.Abgestellt) && frisch(o.zeitMs), meter(o.punkt))
        }
        val marker = ArrayList<Objekteintrag>()
        for (m in stand.sichtbareMarkierungen(jetztMs)) {
            val d = m.data
            if (d.typ != Form.Fahndungsraum && d.typ != Form.Marker || d.abgelaufen(jetztMs)) continue
            val art = Formen.titel(d.typ)
            val titel = d.titel.ifBlank { art }
            if (!passt(titel)) continue
            marker += Objekteintrag(ziel(Objektart.Markierung, m.id), titel, art, Formen.symbol(d.typ),
                d.trackerId != null && frisch(stand.trackerPositionen[d.trackerId]?.ts), meter(stand.ortung(d, jetztMs)))
        }
        val reihenfolge = compareBy<Objekteintrag> { it.meter ?: Double.MAX_VALUE }
        if (kraefte.isNotEmpty()) ergebnis += Objektabschnitt("Kräfte", kraefte.sortedWith(reihenfolge))
        if (ziele.isNotEmpty()) ergebnis += Objektabschnitt("Ziele", ziele.sortedWith(reihenfolge))
        if (marker.isNotEmpty()) ergebnis += Objektabschnitt("Fahndungsräume und Marker", marker.sortedWith(reihenfolge))
        return ergebnis
    }
}
