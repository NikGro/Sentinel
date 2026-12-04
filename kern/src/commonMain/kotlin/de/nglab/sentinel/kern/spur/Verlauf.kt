package de.nglab.sentinel.kern.spur

import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.karte.KartenObjekt
import de.nglab.sentinel.kern.karte.Objektart
import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.modell.Ebene
import de.nglab.sentinel.kern.modell.Form
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.modell.Markierung
import de.nglab.sentinel.kern.modell.SpurVerweis
import de.nglab.sentinel.kern.netz.Api
import kotlinx.serialization.json.JsonObject

/** Angetippte Stelle eines Verlaufs: Punkt, Zeit, Anteil für den Regler und Werte als Text. */
data class Spurstelle(val punkt: GeoPunkt, val zeitMs: Long, val anteil: Double, val text: String)

/** Zeitraum eines Verlaufs. */
data class Zeitraum(val titel: String, val vonMs: Long, val bisMs: Long)

/**
 * Verlauf eines Objekts (Fahnder, Fahrzeug, Ziel, Tracker) im gewählten Zeitraum, gemeinsam für alle Plattformen:
 * Laden, Darstellung, Zeitregler und Zusammenfassung. Die Plattform zeigt die Leiste unten und den Punkt zur gewählten
 * Zeit (`ort`), die Linie kommt über `geoJson` in die Quelle `s-spuren`.
 */
class Verlauf(val objekt: KartenObjekt, val titel: String, private val quelleArt: String?, private val quelleId: String) {
    constructor(objekt: KartenObjekt, titel: String) : this(objekt, titel, null, objekt.id)

    var spur: Spur? = null
        private set
    var zeitraum: Zeitraum? = null
        private set
    var fehler: String? = null
        private set

    /** Art für `GET /api/v1/spur`; `null`, wenn das Objekt keinen Verlauf hat. */
    val art: String? get() = quelleArt ?: artFuer(objekt)

    /** Art und Kennung für `GET /api/v1/spur`. */
    val quelle: Pair<String, String> get() = (art ?: "") to quelleId

    @Throws(Exception::class)
    suspend fun laden(api: Api, z: Zeitraum) {
        val a = art ?: return
        zeitraum = z
        fehler = null
        spur = runCatching { Spur.ausAntwort(a, quelleId, api.spur(a, quelleId, z.vonMs, z.bisMs)) }
            .onFailure { fehler = "Verlauf konnte nicht geladen werden." }
            .getOrNull()
    }

    /** Spur direkt setzen (Tests, schon geladene Daten). */
    internal fun setzen(s: Spur, z: Zeitraum) {
        spur = s; zeitraum = z; fehler = null
    }

    fun merkmale(): List<JsonObject> = spur?.let { Spurszene.merkmale(it, "verlauf:${objekt.schluessel}") } ?: emptyList()

    /** Ort zur Zeit des Reglers (0…1 über den Zeitraum der Spur). */
    fun zeitBei(anteil: Double): Long? {
        val p = spur?.punkte ?: return null
        if (p.isEmpty()) return null
        return p.first().zeitMs + ((p.last().zeitMs - p.first().zeitMs) * anteil.coerceIn(0.0, 1.0)).toLong()
    }

    fun ort(zeitMs: Long): GeoPunkt? = spur?.ort(zeitMs)

    /** „12,4 km · 3 Standzeiten · 214 Punkte“ bzw. Hinweis ohne Daten. */
    fun zusammenfassung(): String {
        val s = spur ?: return fehler ?: "Wird geladen …"
        if (s.punkte.size < 2) return "Keine Positionen in diesem Zeitraum."
        var meter = 0.0
        for (i in 1 until s.punkte.size) if (!s.luecke(i - 1)) meter += s.punkte[i - 1].punkt.distanz(s.punkte[i].punkt)
        val stand = s.standzeiten.size
        return listOf(Format.entfernung(meter), if (stand == 1) "1 Standzeit" else "$stand Standzeiten", "${s.punkte.size} Punkte").joinToString(" · ")
    }

    /** Rahmen aller Punkte (Süd, West, Nord, Ost) zum Einpassen der Karte. */
    fun rahmen(): DoubleArray? {
        val p = spur?.punkte?.map { it.punkt } ?: return null
        if (p.isEmpty()) return null
        return doubleArrayOf(p.minOf { it.lat }, p.minOf { it.lon }, p.maxOf { it.lat }, p.maxOf { it.lon })
    }

    /** Diesen Verlauf als Spur-Markierung in die Lage übernehmen (bleibt sichtbar, für alle). */
    fun alsMarkierung(): Markierung? {
        val a = art ?: return null
        val z = zeitraum ?: return null
        val start = spur?.punkte?.firstOrNull()?.punkt ?: return null
        return Markierung(
            layerId = Ebene.LAGE, typ = Form.Verlauf, titel = "Verlauf $titel", farbe = "#0A84FF", punkte = listOf(start),
            spuren = listOf(SpurVerweis(a, quelleId)), zeitVon = z.vonMs, zeitBis = z.bisMs,
        )
    }

    /**
     * Werte an einer angetippten Stelle der Spur: nächster Punkt (höchstens `toleranzMeter` entfernt) mit Zeit,
     * Tempo und Quelle; `null`, wenn die Stelle nicht auf der Spur liegt.
     */
    fun stelle(p: GeoPunkt, toleranzMeter: Double): Spurstelle? = spur?.let { stelleIn(it, p, toleranzMeter) }

    /** Text zur Zeit des Reglers: Uhrzeit, Tempo und Quelle des nächstliegenden Punkts. */
    fun werteBei(zeitMs: Long): String? {
        val s = spur ?: return null
        val i = s.punkte.indices.minByOrNull { kotlin.math.abs(s.punkte[it].zeitMs - zeitMs) } ?: return null
        val pt = s.punkte[i]
        return listOfNotNull(Format.uhrzeit(zeitMs), (s.tempo(i)?.first ?: pt.tempo)?.let { Format.kmh(it) }, pt.quelle.titel).joinToString(" · ")
    }

    companion object {
        /** Nächster Spurpunkt zur angetippten Stelle mit Uhrzeit, Tempo, Quelle und Standzeit; `null`, wenn zu weit weg. */
        fun stelleIn(s: Spur, p: GeoPunkt, toleranzMeter: Double): Spurstelle? {
            val i = s.punkte.indices.minByOrNull { s.punkte[it].punkt.distanz(p) } ?: return null
            val pt = s.punkte[i]
            if (pt.punkt.distanz(p) > toleranzMeter) return null
            val tempo = s.tempo(i)?.first ?: pt.tempo
            val zeilen = listOfNotNull(
                Format.datumUhrzeit(pt.zeitMs),
                tempo?.let { Format.kmh(it) },
                pt.quelle.titel,
                pt.info,
                s.standzeiten.firstOrNull { pt.zeitMs in it.vonMs..it.bisMs }?.let { "Standzeit ${Format.dauer(it.dauerMs / 1000.0)}" },
            )
            val erster = s.punkte.first().zeitMs
            val dauer = (s.punkte.last().zeitMs - erster).coerceAtLeast(1)
            return Spurstelle(pt.punkt, pt.zeitMs, ((pt.zeitMs - erster).toDouble() / dauer).coerceIn(0.0, 1.0), zeilen.joinToString(" · "))
        }

        /** Verlauf für ein angetipptes Objekt; Markierungen mit Tracker zeigen den Verlauf des Trackers. */
        fun fuer(stand: LageStand, o: KartenObjekt, titel: String): Verlauf? {
            if (o.art == Objektart.Markierung || o.art == Objektart.Spur) {
                val tracker = stand.markierungen[o.id]?.data?.trackerId ?: return null
                return Verlauf(o, titel, "tracker", tracker)
            }
            return if (artFuer(o) != null) Verlauf(o, titel) else null
        }

        /** Freier Zeitraum (von–bis), z. B. aus Datumswählern; vertauschte Angaben werden getauscht. */
        fun freierZeitraum(vonMs: Long, bisMs: Long): Zeitraum {
            val (a, b) = if (vonMs <= bisMs) vonMs to bisMs else bisMs to vonMs
            return Zeitraum("${Format.datumUhrzeit(a)} – ${Format.datumUhrzeit(b)}", a, b)
        }

        /** Wählbare Verläufe für „Standortverlauf“ im Plus-Menü, gruppiert: Kräfte, Fahrzeuge, Ziele. */
        fun auswahl(stand: LageStand): List<Pair<String, List<Verlauf>>> = listOf(
            "Kräfte" to stand.kraefte.map { Verlauf(KartenObjekt(Objektart.Kraft, it.id), it.data.spitzname) },
            "Fahrzeuge" to stand.fahrzeugeSortiert.map { Verlauf(KartenObjekt(Objektart.Fahrzeug, it.id), it.data.funkrufname) },
            "Ziele" to stand.zieleSortiert.map { Verlauf(KartenObjekt(Objektart.Ziel, it.id), it.data.anzeigename) },
        ).filter { it.second.isNotEmpty() }

        fun artFuer(o: KartenObjekt): String? = when (o.art) {
            Objektart.Kraft -> "member"
            Objektart.Fahrzeug -> "vehicle"
            Objektart.Ziel -> "target"
            else -> null
        }

        /** Vorgaben für den Zeitraum (bis jetzt); „Heute“ ab Mitternacht (`mitternachtMs` von der Plattform). */
        fun zeitraeume(jetztMs: Long, mitternachtMs: Long): List<Zeitraum> = listOf(
            Zeitraum("1 Std.", jetztMs - 3_600_000, jetztMs),
            Zeitraum("4 Std.", jetztMs - 4 * 3_600_000, jetztMs),
            Zeitraum("Heute", mitternachtMs, jetztMs),
            Zeitraum("24 Std.", jetztMs - 24 * 3_600_000, jetztMs),
            Zeitraum("7 Tage", jetztMs - 7 * 24 * 3_600_000, jetztMs),
        )

        /**
         * Standortspur (Pinsel): zeigt ab jetzt den eigenen Weg als Objekt auf der Karte, läuft mit, bis jemand sie
         * löscht; standardmäßig nach Häufigkeit eingefärbt.
         */
        fun standortspur(stand: LageStand, ort: GeoPunkt, jetztMs: Long): Markierung? {
            val ich = stand.ich ?: return null
            return Markierung(
                layerId = Ebene.LAGE, typ = Form.Verlauf, titel = "Standortspur ${stand.beschriftung(ich.data)}", farbe = "#FF375F",
                punkte = listOf(ort), spuren = listOf(SpurVerweis("member", ich.id)), zeitVon = jetztMs, zeitBis = null,
                symbol = Markierung.STANDORTSPUR_HAEUFIGKEIT,
            )
        }
    }
}

/**
 * Lädt die Spuren aller Spur-Markierungen der Lage (Verlauf, Standortspur) und hält sie aktuell: laufende Spuren
 * (ohne Ende) alle 30 s, feste einmal. Ergebnis als Merkmale für `s-spuren`.
 */
class Spurenlader {
    private data class Eintrag(val spur: Spur, val geladenMs: Long, val schluessel: String)
    private val geladen = HashMap<String, Eintrag>()

    /** Lädt nach, was fehlt oder veraltet ist. Gibt `true` zurück, wenn sich etwas geändert hat. */
    @Throws(Exception::class)
    suspend fun aktualisieren(api: Api, stand: LageStand, jetztMs: Long): Boolean {
        var geaendert = false
        val markierungen = stand.sichtbareMarkierungen(jetztMs).filter { it.data.typ == Form.Verlauf && it.data.spuren.isNotEmpty() }
        val ids = markierungen.map { it.id }.toSet()
        if (geladen.keys.retainAll(ids)) geaendert = true
        for (m in markierungen) {
            val d = m.data
            val ref = d.spuren.first()
            val schluessel = "${ref.art}:${ref.id}:${d.zeitVon}:${d.zeitBis}"
            val alt = geladen[m.id]
            val laufend = d.zeitBis == null
            if (alt != null && alt.schluessel == schluessel && (!laufend || jetztMs - alt.geladenMs < AKTUALISIEREN_MS)) continue
            val von = d.zeitVon ?: (jetztMs - 3_600_000)
            val bis = d.zeitBis ?: jetztMs
            runCatching { Spur.ausAntwort(ref.art, ref.id, api.spur(ref.art, ref.id, von, bis)) }.onSuccess {
                geladen[m.id] = Eintrag(it, jetztMs, schluessel)
                geaendert = true
            }
        }
        return geaendert
    }

    /** Werte an der angetippten Stelle einer Spur-Markierung (geladene Spur). */
    fun stelle(markierungId: String, p: GeoPunkt, toleranzMeter: Double): Spurstelle? =
        geladen[markierungId]?.let { Verlauf.stelleIn(it.spur, p, toleranzMeter) }

    fun merkmale(stand: LageStand): List<JsonObject> = geladen.flatMap { (id, e) ->
        val d = stand.markierungen[id]?.data ?: return@flatMap emptyList()
        val haeufigkeit = if (d.standortspurNachHaeufigkeit) Haeufigkeit.durchfahrten(e.spur.punkte.map { it.punkt }) else null
        Spurszene.merkmale(e.spur, id, standortspur = d.istStandortspur, haeufigkeit = haeufigkeit)
    }

    /** Spuren und ein offener Verlauf zusammen als GeoJSON für `s-spuren`. */
    fun geoJson(stand: LageStand, verlauf: Verlauf?): String = Spurszene.sammlung(merkmale(stand) + (verlauf?.merkmale() ?: emptyList()))

    companion object {
        const val AKTUALISIEREN_MS = 30_000L
    }
}
