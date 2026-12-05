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
data class Spurstelle(
    val punkt: GeoPunkt, val zeitMs: Long, val anteil: Double, val text: String,
    /** Zeilen der Punktkarte wie bisher: Zeit, Geschwindigkeit, Quelle, Stand hier. */
    val zeilen: List<Stellenzeile> = emptyList(),
    val quelle: SpurQuelle = SpurQuelle.Gps,
)

data class Stellenzeile(val titel: String, val wert: String)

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
            val geschaetzt = pt.tempo == null && tempo != null
            val stand = s.standzeiten.firstOrNull { pt.zeitMs in it.vonMs..it.bisMs }
            val karte = listOfNotNull(
                Stellenzeile("Zeit", Format.datumUhrzeit(pt.zeitMs)),
                tempo?.let { Stellenzeile("Geschwindigkeit", Format.kmh(it) + if (geschaetzt) " (geschätzt)" else "") },
                Stellenzeile("Quelle", listOfNotNull(pt.quelle.titel, pt.info).joinToString(" · ")),
                stand?.let { Stellenzeile("Stand hier", "${Format.uhrzeit(it.vonMs)}–${Format.uhrzeit(it.bisMs)} (${Format.dauer(it.dauerMs / 1000.0)})") },
            )
            return Spurstelle(pt.punkt, pt.zeitMs, ((pt.zeitMs - erster).toDouble() / dauer).coerceIn(0.0, 1.0), zeilen.joinToString(" · "), karte, pt.quelle)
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

        /** Wählbare Verläufe für „Standortverlauf“ (Plus-Menü wie bisher): Fahnder, Ziele, Fahrzeuge, Tracker. */
        fun auswahl(stand: LageStand): List<Pair<String, List<Verlauf>>> = listOf(
            "Fahnder" to stand.kraefte.map { Verlauf(KartenObjekt(Objektart.Kraft, it.id), stand.beschriftung(it.data)) },
            "Ziele" to stand.zieleSortiert.map { Verlauf(KartenObjekt(Objektart.Ziel, it.id), it.data.anzeigename) },
            "Fahrzeuge" to stand.fahrzeugeSortiert.map { Verlauf(KartenObjekt(Objektart.Fahrzeug, it.id), it.data.funkrufname) },
            "Tracker" to stand.tracker.values.sortedBy { it.data.name.lowercase() }
                .map { Verlauf(KartenObjekt(Objektart.Markierung, it.id), it.data.name, "tracker", it.id) },
        ).filter { it.second.isNotEmpty() }

        fun artFuer(o: KartenObjekt): String? = when (o.art) {
            Objektart.Kraft -> "member"
            Objektart.Fahrzeug -> "vehicle"
            Objektart.Ziel -> "target"
            else -> null
        }

        /**
         * Vorgaben für den Zeitraum wie bisher; „Heute“ ab Mitternacht, „Letzte Nacht“ gestern 18 Uhr bis heute 8 Uhr
         * (vor 8 Uhr bis jetzt). `mitternachtMs` kommt von der Plattform (Ortszeit). Index 1 ist die Vorgabe.
         */
        fun zeitraeume(jetztMs: Long, mitternachtMs: Long): List<Zeitraum> = listOf(
            Zeitraum("Letzte Stunde", jetztMs - 3_600_000, jetztMs),
            Zeitraum("Letzte 6 Stunden", jetztMs - 6 * 3_600_000, jetztMs),
            Zeitraum("Letzte 24 Stunden", jetztMs - 24 * 3_600_000, jetztMs),
            Zeitraum("Heute", mitternachtMs, jetztMs),
            Zeitraum("Letzte Nacht (18–8 Uhr)", mitternachtMs - 6 * 3_600_000, minOf(jetztMs, mitternachtMs + 8 * 3_600_000)),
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
 * Standortverlauf wie bisher: mehrere Spuren (Fahnder, Ziele, Fahrzeuge, Tracker) im selben Zeitraum, darüber Kopf
 * „Standortverlauf“, „1 Spur · Letzte 6 Stunden“, Von/Bis, Legende der Quellen; „Auf die Karte legen“ speichert alles
 * als ein Objekt. Gleich für iOS und Android.
 */
class Verlaufsfenster(erster: Verlauf? = null, var zeitraum: Zeitraum) {
    private val liste: MutableList<Verlauf> = erster?.let { mutableListOf(it) } ?: mutableListOf()
    val verlaeufe: List<Verlauf> get() = liste.toList()
    /** Eigener Zeitraum (aus den Datumsfeldern) statt einer Vorgabe. */
    var eigener: Boolean = false
        private set
    var laedt: Boolean = false
        private set

    val titel: String get() = TITEL
    val leer: Boolean get() = verlaeufe.all { (it.spur?.punkte?.size ?: 0) < 2 }

    /** „Spur über das Plus wählen“ bzw. „2 Spuren · Letzte 6 Stunden“. */
    val untertitel: String get() {
        val n = verlaeufe.size
        if (n == 0) return "Spur über das Plus wählen"
        return "${if (n == 1) "1 Spur" else "$n Spuren"} · ${if (eigener) "Eigener Zeitraum" else zeitraum.titel}"
    }

    /** Hinweis ohne Daten (`null`, wenn es etwas zu zeigen gibt oder noch geladen wird). */
    val hinweis: String? get() = if (verlaeufe.isEmpty() || laedt || !leer) null
        else verlaeufe.firstNotNullOfOrNull { it.fehler } ?: "Keine Aufzeichnung in diesem Zeitraum."

    /** Legende: Quellen, die in den gezeigten Spuren vorkommen (Titel, Farbe). */
    val quellen: List<SpurQuelle> get() = verlaeufe.flatMap { v -> v.spur?.punkte?.map { it.quelle } ?: emptyList() }.distinct().sortedBy { it.ordinal }

    fun enthaelt(v: Verlauf): Boolean = verlaeufe.any { it.quelle == v.quelle }

    fun hinzufuegen(v: Verlauf): Boolean {
        if (enthaelt(v)) return false
        liste += v
        return true
    }

    fun entfernen(index: Int) { if (index in liste.indices) liste.removeAt(index) }

    fun vorgabe(z: Zeitraum) { zeitraum = z; eigener = false }
    fun eigenerZeitraum(vonMs: Long, bisMs: Long) {
        val (a, b) = if (vonMs <= bisMs) vonMs to bisMs else bisMs to vonMs
        zeitraum = Zeitraum("Eigener Zeitraum", a, b); eigener = true
    }

    /** Lädt alle Spuren im aktuellen Zeitraum (nur fehlende bzw. mit anderem Zeitraum). */
    @Throws(Exception::class)
    suspend fun laden(api: Api) {
        laedt = true
        try {
            for (v in verlaeufe.toList()) if (v.zeitraum != zeitraum || v.spur == null) v.laden(api, zeitraum)
        } finally { laedt = false }
    }

    fun merkmale(): List<JsonObject> = verlaeufe.flatMap { it.merkmale() }

    fun rahmen(): DoubleArray? {
        val r = verlaeufe.mapNotNull { it.rahmen() }
        if (r.isEmpty()) return null
        return doubleArrayOf(r.minOf { it[0] }, r.minOf { it[1] }, r.maxOf { it[2] }, r.maxOf { it[3] })
    }

    /** Angetippte Stelle auf einer der Spuren: Titel der Spur und Werte. */
    fun stelle(p: GeoPunkt, toleranzMeter: Double): Pair<String, Spurstelle>? {
        var best: Pair<String, Spurstelle>? = null
        var bestMeter = Double.MAX_VALUE
        for (v in verlaeufe) {
            val st = v.stelle(p, toleranzMeter) ?: continue
            val d = st.punkt.distanz(p)
            if (d < bestMeter) { bestMeter = d; best = v.titel to st }
        }
        return best
    }

    /**
     * Gezeigte Spuren als Objekt „Verlauf …“ speichern. Vorgaben bis jetzt laufen mit (ohne Ende), ein fester
     * Zeitraum bleibt fest.
     */
    fun alsMarkierung(jetztMs: Long, ebeneId: String = Ebene.LAGE): Markierung? {
        if (leer) return null
        val anker = verlaeufe.firstNotNullOfOrNull { it.spur?.punkte?.lastOrNull()?.punkt } ?: return null
        val live = jetztMs - zeitraum.bisMs < 120_000
        val namen = verlaeufe.joinToString(", ") { it.titel }
        return Markierung(
            layerId = ebeneId, typ = Form.Verlauf, titel = "Verlauf $namen".take(80), farbe = "#5E5CE6", punkte = listOf(anker),
            spuren = verlaeufe.mapNotNull { v -> v.art?.let { SpurVerweis(it, v.quelle.second) } },
            zeitVon = zeitraum.vonMs, zeitBis = if (live) null else zeitraum.bisMs,
        )
    }

    companion object {
        /** Verlauf zu einem Verweis einer Spur-Markierung, mit Namen aus der Lage. */
        fun verlaufFuer(stand: LageStand, r: SpurVerweis): Verlauf = when (r.art) {
            "member" -> Verlauf(KartenObjekt(Objektart.Kraft, r.id), stand.fahnder[r.id]?.data?.let { stand.beschriftung(it) } ?: "Fahnder")
            "vehicle" -> Verlauf(KartenObjekt(Objektart.Fahrzeug, r.id), stand.fahrzeuge[r.id]?.data?.funkrufname ?: "Fahrzeug")
            "target" -> Verlauf(KartenObjekt(Objektart.Ziel, r.id), stand.ziele[r.id]?.data?.anzeigename ?: "Gelöschtes Ziel")
            else -> Verlauf(KartenObjekt(Objektart.Markierung, r.id), stand.tracker[r.id]?.data?.name ?: "Tracker", "tracker", r.id)
        }

        /** „Im Verlauf öffnen“ wie bisher: Fenster mit allen Spuren und dem Zeitraum eines Objekts „Verlauf …“. */
        fun ausMarkierung(stand: LageStand, m: Markierung, jetztMs: Long): Verlaufsfenster {
            val von = m.zeitVon ?: (jetztMs - 6 * 3_600_000)
            val f = Verlaufsfenster(null, Zeitraum("Seit ${Format.uhrzeit(von)}", von, m.zeitBis ?: jetztMs))
            if (m.zeitBis != null) f.eigenerZeitraum(von, m.zeitBis)
            m.spuren.forEach { f.hinzufuegen(verlaufFuer(stand, it)) }
            return f
        }

        const val TITEL = "Standortverlauf"
        const val UEBERNOMMEN = "Standortverlauf auf der Karte"
        const val UEBERNOMMEN_TEXT = "Für alle in der Instanz sichtbar; löschen über das Objekt."
    }
}

/**
 * Lädt die Spuren aller Spur-Markierungen der Lage (Verlauf, Standortspur) und hält sie aktuell: laufende Spuren
 * (ohne Ende) alle 30 s, feste einmal. Ergebnis als Merkmale für `s-spuren`.
 */
class Spurenlader {
    /** Geladene Spuren einer Markierung (eine je Verweis, z. B. Fahnder und Zielperson im selben Verlauf). */
    private data class Eintrag(val spuren: List<Spur>, val geladenMs: Long, val schluessel: String)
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
            val schluessel = d.spuren.joinToString("|") { "${it.art}:${it.id}" } + ":${d.zeitVon}:${d.zeitBis}"
            val alt = geladen[m.id]
            val laufend = d.zeitBis == null
            if (alt != null && alt.schluessel == schluessel && (!laufend || jetztMs - alt.geladenMs < AKTUALISIEREN_MS)) continue
            val von = d.zeitVon ?: (jetztMs - 3_600_000)
            val bis = d.zeitBis ?: jetztMs
            val spuren = d.spuren.mapNotNull { ref -> runCatching { Spur.ausAntwort(ref.art, ref.id, api.spur(ref.art, ref.id, von, bis)) }.getOrNull() }
            if (spuren.isNotEmpty()) {
                geladen[m.id] = Eintrag(spuren, jetztMs, schluessel)
                geaendert = true
            }
        }
        return geaendert
    }

    /** Werte an der angetippten Stelle einer Spur-Markierung (geladene Spuren, nächstgelegene). */
    fun stelle(markierungId: String, p: GeoPunkt, toleranzMeter: Double): Spurstelle? =
        geladen[markierungId]?.spuren?.mapNotNull { Verlauf.stelleIn(it, p, toleranzMeter) }?.minByOrNull { it.punkt.distanz(p) }

    fun merkmale(stand: LageStand): List<JsonObject> = geladen.flatMap { (id, e) ->
        val d = stand.markierungen[id]?.data ?: return@flatMap emptyList()
        e.spuren.flatMap { spur ->
            val haeufigkeit = if (d.standortspurNachHaeufigkeit) Haeufigkeit.durchfahrten(spur.punkte.map { it.punkt }) else null
            Spurszene.merkmale(spur, id, standortspur = d.istStandortspur, haeufigkeit = haeufigkeit)
        }
    }

    /** Spuren und ein offener Verlauf zusammen als GeoJSON für `s-spuren`. */
    fun geoJson(stand: LageStand, verlauf: Verlauf?): String = Spurszene.sammlung(merkmale(stand) + (verlauf?.merkmale() ?: emptyList()))

    /** Spuren und das offene Fenster „Standortverlauf“ zusammen als GeoJSON für `s-spuren`. */
    fun geoJsonMit(stand: LageStand, fenster: Verlaufsfenster?): String = Spurszene.sammlung(merkmale(stand) + (fenster?.merkmale() ?: emptyList()))

    companion object {
        const val AKTUALISIEREN_MS = 30_000L
    }
}
