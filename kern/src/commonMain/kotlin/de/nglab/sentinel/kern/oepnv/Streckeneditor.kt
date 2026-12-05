package de.nglab.sentinel.kern.oepnv

import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.modell.Form
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.modell.Linienverweis
import de.nglab.sentinel.kern.modell.Markierung
import de.nglab.sentinel.kern.modell.OepnvEbenen
import de.nglab.sentinel.kern.netz.Api
import de.nglab.sentinel.kern.protokoll.json
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.jsonObject

/** Treffer der Liniensuche im eigenen Bereich (OpenStreetMap); jede Fahrtrichtung ist ein eigener Treffer. */
@Serializable
data class LinienTreffer(
    val id: String,
    val ref: String,
    val typ: String,
    val richtung: String,
    val farbe: String? = null,
    val meter: Double? = null,
) {
    val titel: String get() = "$ref → $richtung"
    val untertitel: String get() = listOfNotNull(Streckeneditor.artName(typ), meter?.let { Format.entfernung(it) }).joinToString(", ")
}

@Serializable
data class LinienHalt(val name: String, val lat: Double, val lon: Double) {
    val punkt: GeoPunkt get() = GeoPunkt(lat, lon)
}

/** Linie an einer Haltestelle (Nummer, Verkehrsmittel, Farbe aus OpenStreetMap). */
@Serializable
data class HaltLinie(val ref: String, val typ: String, val farbe: String? = null)

/** Bekannte Haltestelle in der Nähe eines Punkts, nächste zuerst. */
@Serializable
data class NaherHalt(val name: String, val lat: Double, val lon: Double, val meter: Double = 0.0, val linien: List<HaltLinie> = emptyList()) {
    val punkt: GeoPunkt get() = GeoPunkt(lat, lon)

    companion object {
        /** Echte Haltestellen im Umkreis (eigene Daten); höchstens acht. */
        @Throws(Exception::class)
        suspend fun laden(api: Api, punkt: GeoPunkt, radius: Double = 400.0): List<NaherHalt> = runCatching {
            json.decodeFromJsonElement(ListSerializer(serializer()), api.oepnvHaltestellenNahe(punkt, radius).jsonObject["haltestellen"]!!).take(8)
        }.getOrDefault(emptyList())
    }
}

/** Linie mit allen Halten einer Richtung und dem Fahrweg. */
@Serializable
data class OsmLinie(
    val id: String,
    val ref: String,
    val typ: String,
    val von: String = "",
    val nach: String = "",
    val halte: List<LinienHalt> = emptyList(),
    val farbe: String? = null,
    val weg: List<List<Double>> = emptyList(),
)

/** Entwurf einer ÖPNV-Strecke im Editor: Abschnitt von Start- bis Endhalt, Abfahrt am Start, optional im Takt. */
data class Streckenentwurf(
    val linie: OsmLinie,
    val start: Int,
    val ende: Int,
    val abfahrtMs: Long,
    val takt: Int?,
    val fahrzeug: Boolean = true,
    val strecke: Boolean = true,
    val halte: Boolean = true,
)

/**
 * ÖPNV-Strecke im Editor anlegen (Apps und Web gleich): Linie suchen, Richtung wählen, Start- und Endhalt, Abfahrt,
 * Takt. Ergebnis ist eine Markierung `oepnv-linie`, deren Fahrzeug(e) das Fahrmodell (`OepnvSimulation`) bewegt.
 */
object Streckeneditor {
    /** Takt-Auswahl in Minuten; 0 heißt: nur eine Fahrt. */
    val takte: List<Int> = listOf(0, 5, 10, 15, 20, 30, 60)

    fun taktText(minuten: Int): String = if (minuten <= 0) "Einzelfahrt" else "alle $minuten min"

    /** Gewählter Takt in Minuten (0 = Einzelfahrt). */
    fun takt(e: Streckenentwurf): Int = e.takt ?: 0

    fun artName(typ: String): String = when (typ) {
        "subway" -> "U-Bahn"
        "light_rail" -> "Stadtbahn"
        "train" -> "Zug"
        "tram" -> "Straßenbahn"
        "ferry" -> "Fähre"
        "trolleybus" -> "O-Bus"
        else -> "Bus"
    }

    @Throws(Exception::class)
    suspend fun suchen(api: Api, text: String, nahe: GeoPunkt?): List<LinienTreffer> = runCatching {
        json.decodeFromJsonElement(ListSerializer(LinienTreffer.serializer()), api.oepnvLinien(text.trim(), nahe).jsonObject["linien"]!!)
    }.getOrDefault(emptyList())

    @Throws(Exception::class)
    suspend fun linie(api: Api, id: String): OsmLinie? =
        runCatching { json.decodeFromJsonElement(OsmLinie.serializer(), api.oepnvLinie(id)) }.getOrNull()

    /** Andere Richtungen derselben Linie (gleiche Nummer und Art) aus den Treffern. */
    fun richtungen(treffer: List<LinienTreffer>, gewaehlt: LinienTreffer): List<LinienTreffer> =
        treffer.filter { it.ref == gewaehlt.ref && it.typ == gewaehlt.typ }

    /** Neuer Entwurf: Start am nächstgelegenen Halt, Ende am Endhalt, Abfahrt zur nächsten vollen Minute. */
    fun neu(linie: OsmLinie, nahe: GeoPunkt?, jetztMs: Long): Streckenentwurf {
        val start = if (nahe == null || linie.halte.size < 2) 0
        else linie.halte.indices.take(linie.halte.size - 1).minBy { OepnvSimulation.meter(linie.halte[it].punkt, nahe) }
        return Streckenentwurf(linie, start, linie.halte.lastIndex, naechsteMinute(jetztMs), null)
    }

    fun naechsteMinute(jetztMs: Long): Long = (jetztMs / 60_000 + 1) * 60_000

    fun haltNamen(e: Streckenentwurf): List<String> = e.linie.halte.map { it.name }

    /** Start setzen; das Ende bleibt hinter dem Start. */
    fun mitStart(e: Streckenentwurf, i: Int): Streckenentwurf {
        val s = i.coerceIn(0, (e.linie.halte.size - 2).coerceAtLeast(0))
        return e.copy(start = s, ende = maxOf(e.ende, s + 1).coerceAtMost(e.linie.halte.lastIndex))
    }

    /** Ende setzen; der Start bleibt vor dem Ende. */
    fun mitEnde(e: Streckenentwurf, i: Int): Streckenentwurf {
        val n = i.coerceIn(1.coerceAtMost(e.linie.halte.lastIndex), e.linie.halte.lastIndex)
        return e.copy(ende = n, start = minOf(e.start, n - 1).coerceAtLeast(0))
    }

    /** Wählbare Start- bzw. Endhalte (Index, Name). */
    fun startHalte(e: Streckenentwurf): List<Pair<Int, String>> = e.linie.halte.withIndex().filter { it.index < e.linie.halte.lastIndex }.map { it.index to it.value.name }
    fun endHalte(e: Streckenentwurf): List<Pair<Int, String>> = e.linie.halte.withIndex().filter { it.index > 0 }.map { it.index to it.value.name }

    fun mitAbfahrt(e: Streckenentwurf, ms: Long): Streckenentwurf = e.copy(abfahrtMs = ms)
    fun mitTakt(e: Streckenentwurf, minuten: Int): Streckenentwurf = e.copy(takt = minuten.takeIf { it > 0 })
    fun mitEbenen(e: Streckenentwurf, fahrzeug: Boolean, strecke: Boolean, halte: Boolean): Streckenentwurf =
        e.copy(fahrzeug = fahrzeug, strecke = strecke, halte = halte)

    /** Was noch fehlt, oder `null`. */
    fun fehlt(e: Streckenentwurf): String? = when {
        e.linie.halte.size < 2 -> "Die Linie hat keine Halte."
        e.ende <= e.start -> "Endhalt muss nach dem Starthalt liegen."
        !e.fahrzeug && !e.strecke && !e.halte -> "Mindestens Fahrzeug, Strecke oder Halte anzeigen."
        else -> null
    }

    /** Kurzbeschreibung des Abschnitts, z. B. „U3 Hauptbahnhof → Ostpark, 7 Halte, ca. 12 min“. */
    fun zusammenfassung(e: Streckenentwurf): String {
        val m = markierung(e, "", e.abfahrtMs)
        val dauer = OepnvSimulation.dauer(m.punkte, m.weg, e.linie.typ)
        return "${e.linie.ref} ${e.linie.halte[e.start].name} → ${e.linie.halte[e.ende].name}, ${e.ende - e.start + 1} Halte, ca. ${((dauer + 59) / 60).toInt()} min"
    }

    /**
     * Bestehende ÖPNV-Markierung (nach Fahrplan) auf eine Linie setzen wie bisher im Editor: neue Linie ab dem Halt
     * nahe dem bisherigen Start (Linie: ganze Linie), Fahrzeug immer bis zum Endhalt. Titel bleibt, außer er war leer.
     */
    fun mitLinie(m: Markierung, linie: OsmLinie, neu: Boolean): Markierung {
        val n = linie.halte.size
        if (n < 2) return m
        val (start, ende) = if (neu) {
            val anker = m.punkte.firstOrNull()
            val s = if (m.typ == Form.OepnvFahrzeug && anker != null)
                linie.halte.indices.minBy { OepnvSimulation.meter(linie.halte[it].punkt, anker) } else 0
            s.coerceAtMost(n - 2) to n - 1
        } else abschnitt(m, linie)
        return mitAbschnitt(m, linie, start, ende)
    }

    /** Bisheriger Abschnitt einer Markierung in der geladenen Linie (Start- und Endindex). */
    fun abschnitt(m: Markierung, linie: OsmLinie): Pair<Int, Int> {
        val n = linie.halte.size
        val erster = m.punkte.firstOrNull()
        val letzter = m.punkte.lastOrNull()
        val s = erster?.let { p -> linie.halte.indexOfFirst { OepnvSimulation.meter(it.punkt, p) < 30 } }?.takeIf { it >= 0 } ?: 0
        val e = letzter?.let { p -> linie.halte.indexOfLast { OepnvSimulation.meter(it.punkt, p) < 30 } }?.takeIf { it >= 0 } ?: (n - 1)
        val start = minOf(s, e).coerceIn(0, (n - 2).coerceAtLeast(0))
        return start to maxOf(e, start + 1).coerceAtMost(n - 1)
    }

    /** Für Swift: Start- bzw. Endindex des bisherigen Abschnitts. */
    fun startIndex(m: Markierung, linie: OsmLinie): Int = abschnitt(m, linie).first
    fun endIndex(m: Markierung, linie: OsmLinie): Int = abschnitt(m, linie).second

    /** Halt antippen wie bisher: ein Fahrzeug fährt ab dort bis zum Endhalt. */
    fun mitStarthalt(m: Markierung, linie: OsmLinie, i: Int): Markierung =
        mitAbschnitt(m, linie, i.coerceIn(0, (linie.halte.size - 2).coerceAtLeast(0)), linie.halte.size - 1)

    private fun mitAbschnitt(m: Markierung, linie: OsmLinie, start: Int, ende: Int): Markierung {
        val v = markierung(Streckenentwurf(linie, start, ende, m.zeit ?: 0, m.takt), m.layerId, 0)
        val r = m.copy(
            punkte = v.punkte, haltNamen = v.haltNamen, weg = v.weg, linie = v.linie, farbe = v.farbe,
            titel = m.titel.ifBlank { "${linie.ref} → ${linie.nach}" },
        )
        // Fahrzeug: löscht sich fünf Minuten nach der geschätzten Ankunft.
        return if (m.typ == Form.OepnvFahrzeug && r.zeit != null)
            r.copy(ablauf = r.zeit + (OepnvSimulation.dauer(r.punkte, r.weg, linie.typ) * 1000).toLong() + 300_000) else r
    }

    /** Markierung für die Lage (oder die Zielebene im Sonderbereich). */
    fun markierung(e: Streckenentwurf, layerId: String, jetztMs: Long): Markierung {
        val halte = e.linie.halte.subList(e.start, e.ende + 1)
        val ganzerWeg = e.linie.weg.filter { it.size >= 2 }.map { GeoPunkt(it[0], it[1]) }
        val weg = OepnvSimulation.haltIndizes(e.linie.halte.map { it.punkt }, ganzerWeg)
            ?.let { idx -> ganzerWeg.subList(idx[e.start], idx[e.ende] + 1) }
            ?.takeIf { it.size >= 2 }
            ?: emptyList()
        return Markierung(
            layerId = layerId,
            typ = Form.OepnvLinie,
            titel = "${e.linie.ref} → ${halte.last().name}",
            farbe = Linienart.farbe(e.linie.typ, e.linie.ref, e.linie.farbe),
            punkte = halte.map { it.punkt },
            zeit = e.abfahrtMs,
            linie = Linienverweis(id = e.linie.id, ref = e.linie.ref, typ = e.linie.typ, richtung = e.linie.nach, farbe = e.linie.farbe),
            haltNamen = halte.map { it.name },
            weg = weg,
            takt = e.takt,
            ebenen = OepnvEbenen(fahrzeug = e.fahrzeug, strecke = e.strecke, halte = e.halte),
            ablauf = if (e.takt == null && e.fahrzeug && !e.strecke && !e.halte) jetztMs.coerceAtLeast(e.abfahrtMs) + 4 * 3_600_000 else null,
        )
    }
}
