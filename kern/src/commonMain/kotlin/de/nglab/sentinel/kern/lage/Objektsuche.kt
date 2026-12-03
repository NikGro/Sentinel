package de.nglab.sentinel.kern.lage

import de.nglab.sentinel.kern.karte.KartenObjekt
import de.nglab.sentinel.kern.karte.Objektart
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
        for (f in stand.aktiveKraefte) if (f.id != stand.einsatz.a?.memberId && f.data.spitzname.lowercase().contains(t)) {
            ergebnis += Objekttreffer(KartenObjekt(Objektart.Kraft, f.id), stand.positionen[f.id]?.punkt, f.data.spitzname, "Fahnder", kraftLive(f.id))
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
