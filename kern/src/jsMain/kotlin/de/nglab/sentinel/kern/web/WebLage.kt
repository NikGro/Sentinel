@file:OptIn(kotlin.js.ExperimentalJsExport::class)

package de.nglab.sentinel.kern.web

import de.nglab.sentinel.kern.karte.Anzeige
import de.nglab.sentinel.kern.karte.KartenObjekt
import de.nglab.sentinel.kern.karte.Quellen
import de.nglab.sentinel.kern.karte.Symbol
import de.nglab.sentinel.kern.karte.Szene
import de.nglab.sentinel.kern.lage.Kurzinfo
import de.nglab.sentinel.kern.lage.Lage
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.modell.Markierung
import de.nglab.sentinel.kern.oepnv.OsmLinie
import de.nglab.sentinel.kern.oepnv.Streckenentwurf
import de.nglab.sentinel.kern.oepnv.Streckeneditor
import de.nglab.sentinel.kern.protokoll.json
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/**
 * Brücke für Sentinel Web: Das Web reicht jede Nachricht seiner Server-Verbindung unverändert hierher und erhält
 * dieselben Kartenquellen (GeoJSON für den gemeinsamen Stil) und Kurzübersichten wie die Apps. So zeigt das Web die
 * Lage genau wie iOS und Android, ohne die Regeln ein zweites Mal zu schreiben.
 */
@JsExport
class WebLage {
    private val lage = Lage()
    private val szene = Szene()

    /** Eine Nachricht vom Server (Schnappschuss, Änderung, Position …). */
    fun empfangen(text: String) {
        lage.empfangen(text)
    }

    private fun anzeige(ebenen: Array<String>, zielarten: Array<String>, gruppen: Array<String>) = Anzeige(
        ausgeblendeteEbenen = ebenen.toSet(),
        ausgeblendeteZielarten = de.nglab.sentinel.kern.modell.Zielart.entries.filter { it.name.lowercase() in zielarten }.toSet(),
        ausgeblendeteGruppen = gruppen.toSet(),
    )

    /**
     * Alle Kartenquellen als JSON-Objekt { "s-symbole": "<GeoJSON>", … }. Ausgeblendet: Ebenen, Zielarten
     * („person“, „fahrzeug“, „objekt“) und Zielgruppen.
     */
    fun quellen(jetztMs: Double, zoom: Double, ausgeblendeteEbenen: Array<String>, ausgeblendeteZielarten: Array<String>, ausgeblendeteGruppen: Array<String>): String = buildJsonObject {
        for ((id, json) in szene.aufbauen(lage.stand.value, jetztMs.toLong(), anzeige(ausgeblendeteEbenen, ausgeblendeteZielarten, ausgeblendeteGruppen), zoom)) put(id, json)
    }.toString()

    /** ÖPNV-Fahrzeuge zur Zeit `jetztMs` (für den schnellen Takt, Quelle `s-oepnv-fahrzeuge`). */
    fun oepnvFahrzeuge(jetztMs: Double, ausgeblendeteEbenen: Array<String>): String =
        szene.oepnvFahrzeuge(lage.stand.value, jetztMs.toLong(), Anzeige(ausgeblendeteEbenen.toSet()), if (liveAn) live else null)

    // ── ÖPNV live (wie in den Apps): das Web lädt selbst und reicht die Antworten hierher ──

    private val live = de.nglab.sentinel.kern.oepnv.OepnvLive()
    private var liveAn = false

    val liveMinZoomFahrzeuge: Double get() = de.nglab.sentinel.kern.oepnv.OepnvLive.MIN_ZOOM_FAHRZEUGE
    val liveMinZoomHalte: Double get() = de.nglab.sentinel.kern.oepnv.OepnvLive.MIN_ZOOM_HALTE
    val liveAktualisierenMs: Double get() = de.nglab.sentinel.kern.oepnv.OepnvLive.AKTUALISIEREN_MS.toDouble()

    /** Antworten übernehmen; `null` für „nicht geladen“ (zu weit herausgezoomt). */
    fun liveUebernehmen(fahrzeugeJson: String?, halteJson: String?) {
        liveAn = true
        live.uebernehmen(fahrzeugeJson?.let { json.parseToJsonElement(it) }, halteJson?.let { json.parseToJsonElement(it) })
    }

    fun liveAus() {
        liveAn = false
        live.leeren()
        live.linienFilter = null
    }

    val liveZuGross: Boolean get() = live.zuGross

    fun liveHalteGeoJson(): String = if (liveAn) live.halteGeoJson() else "{\"type\":\"FeatureCollection\",\"features\":[]}"

    /** Linien im Ausschnitt zum Text: [{ name, typ, farbe }]. */
    fun liveLinien(text: String): String = buildJsonArray {
        live.linienTreffer(text).forEach { add(buildJsonObject { put("name", it.name); put("typ", it.typ); put("farbe", it.farbe) }) }
    }.toString()

    fun liveFilter(name: String?) { live.linienFilter = name }

    /** Mitte der Fahrzeuge einer Linie als [lat, lon] oder `null`. */
    fun liveLinienMitte(name: String): Array<Double>? {
        val p = live.linienPunkte(name).ifEmpty { return null }
        return arrayOf(p.map { it.lat }.average(), p.map { it.lon }.average())
    }

    /** Stiladresse (relativ zum Server) für Grundkarte („standard“, „satellit“), hell/dunkel und 3D. */
    fun stilAdresse(grundkarte: String, dunkel: Boolean, dreiD: Boolean): String =
        de.nglab.sentinel.kern.karte.Kartenebenen(grundkarte = grundkarte, dreiD = dreiD).stilAdresse("", dunkel)

    private val tippfolge = de.nglab.sentinel.kern.karte.Tippfolge()

    /** Getroffene Objekte (oberstes zuerst) → gewähltes; mehrfaches Tippen schaltet durch. */
    fun tippen(treffer: Array<String>, jetztMs: Double): String? = tippfolge.waehlen(treffer.toList(), jetztMs.toLong())?.schluessel

    /** Name der Quelle für ÖPNV-Fahrzeuge (damit das Web keine festen Namen braucht). */
    val quelleOepnvFahrzeuge: String get() = Quellen.OEPNV_FAHRZEUGE

    /**
     * Kurzübersicht eines angetippten Objekts (`schluessel` = „art:kennung“ aus dem Merkmal) als JSON:
     * { titel, untertitel, farbe, symbol (Material-Name), zeilen: [[titel, wert]], ort: [lat, lon] | null }.
     */
    fun kurzinfo(schluessel: String, jetztMs: Double): String? {
        val o = KartenObjekt.von(schluessel) ?: return null
        val k = live.kurzinfo(o, jetztMs.toLong()) ?: Kurzinfo.fuer(lage.stand.value, o, jetztMs.toLong(), null) ?: return null
        return buildJsonObject {
            put("titel", k.titel)
            put("untertitel", k.untertitel)
            put("farbe", k.farbe)
            put("symbol", k.symbol.material)
            put("zeilen", buildJsonArray { k.zeilen.forEach { z -> add(buildJsonArray { add(JsonPrimitive(z.titel)); add(JsonPrimitive(z.wert)) }) } })
            put("ort", k.ort?.let { buildJsonArray { add(JsonPrimitive(it.lat)); add(JsonPrimitive(it.lon)) } } ?: kotlinx.serialization.json.JsonNull)
        }.toString()
    }

    /**
     * Objekte der Lage für die Suche (wie in den Apps) als JSON-Liste:
     * [{ schluessel, titel, art, live, ort: [lat, lon] | null }].
     */
    fun objektsuche(text: String, jetztMs: Double): String = kotlinx.serialization.json.buildJsonArray {
        de.nglab.sentinel.kern.lage.Objektsuche.treffer(lage.stand.value, text, jetztMs.toLong()).forEach { t ->
            add(buildJsonObject {
                put("schluessel", t.objekt.schluessel)
                put("titel", t.titel)
                put("art", t.art)
                put("live", t.live)
                put("ort", t.punkt?.let { buildJsonArray { add(JsonPrimitive(it.lat)); add(JsonPrimitive(it.lon)) } } ?: kotlinx.serialization.json.JsonNull)
            })
        }
    }.toString()

    /** Wert an der angeklickten Stelle einer Linie (wie in den Apps); leer, wenn es dort keinen gibt. */
    fun tippstelle(markierungId: String, lat: Double, lon: Double): String =
        de.nglab.sentinel.kern.lage.Tippstelle.zeile(
            lage.stand.value, KartenObjekt(de.nglab.sentinel.kern.karte.Objektart.Markierung, markierungId), GeoPunkt(lat, lon), null,
        )?.wert ?: ""

    // ── Tracker (wie in den Apps): das Web lädt /api/v1/trackers/:id/status selbst und reicht `status` hierher ──

    private val ta = de.nglab.sentinel.kern.tracker.Trackeransicht

    /** Zustand als JSON-Liste [{ titel, wert, warnung }]; `[]` für unbekannte Tracker. */
    fun trackerZeilen(id: String, statusJson: String, jetztMs: Double): String {
        val t = lage.stand.value.tracker[id]?.data ?: return "[]"
        val z = runCatching { json.decodeFromString(de.nglab.sentinel.kern.tracker.TrackerZustand.serializer(), statusJson) }.getOrNull() ?: return "[]"
        return buildJsonArray {
            ta.zeilen(t, z, jetztMs.toLong()).forEach { add(buildJsonObject { put("titel", it.titel); put("wert", it.wert); put("warnung", it.warnung) }) }
        }.toString()
    }

    /** Zuordnungen als JSON-Liste [{ art, name, id }]. */
    fun trackerZuordnungen(id: String): String = buildJsonArray {
        ta.zuordnungen(lage.stand.value, id).forEach { add(buildJsonObject { put("art", it.art); put("name", it.name); put("id", it.id) }) }
    }.toString()

    fun trackerKurzstand(id: String, jetztMs: Double): String =
        lage.stand.value.tracker[id]?.let { ta.kurzstand(lage.stand.value, it, jetztMs.toLong()) } ?: ""

    fun trackerAktiv(id: String, jetztMs: Double): Boolean = ta.aktiv(lage.stand.value, id, jetztMs.toLong())

    fun trackerBefehlGueltig(id: String, text: String): Boolean =
        lage.stand.value.tracker[id]?.let { ta.eigenerBefehlGueltig(it.data, text) } ?: false

    fun trackerBefehlVorlage(id: String): String = lage.stand.value.tracker[id]?.let { ta.befehlVorlage(it.data) } ?: ""

    fun trackerZustandHinweis(id: String): String = lage.stand.value.tracker[id]?.let { ta.zustandHinweis(it.data) } ?: ""

    fun trackerBefehlHinweis(empfang: Boolean): String = ta.befehlHinweis(empfang)

    fun trackerNachrichtTitel(ts: Double, richtung: String): String =
        ta.nachrichtTitel(de.nglab.sentinel.kern.tracker.TrackerNachricht(ts.toLong(), "", richtung))

    fun trackerIntervalle(): Array<Int> = ta.intervalle.toTypedArray()

    fun trackerIntervallText(sekunden: Int): String = ta.intervallText(sekunden)

    // ── Verlauf (wie in den Apps): das Web lädt /api/v1/spur selbst und reicht die Antwort hierher ──

    private var verlauf: de.nglab.sentinel.kern.spur.Verlauf? = null

    /** Verlauf für ein angeklicktes Objekt beginnen; JSON { art, id, titel } für die Anfrage oder `null` ohne Verlauf. */
    fun verlaufBeginnen(schluessel: String, titel: String): String? {
        val o = KartenObjekt.von(schluessel) ?: return null
        val v = de.nglab.sentinel.kern.spur.Verlauf.fuer(lage.stand.value, o, titel) ?: return null
        verlauf = v
        val (art, id) = v.quelle
        return buildJsonObject { put("art", art); put("id", id); put("titel", v.titel) }.toString()
    }

    /** Zeitraum-Vorgaben als JSON [{ titel, von, bis }]. */
    fun verlaufZeitraeume(jetztMs: Double, mitternachtMs: Double): String = kotlinx.serialization.json.buildJsonArray {
        de.nglab.sentinel.kern.spur.Verlauf.zeitraeume(jetztMs.toLong(), mitternachtMs.toLong()).forEach { z ->
            add(buildJsonObject { put("titel", z.titel); put("von", z.vonMs); put("bis", z.bisMs) })
        }
    }.toString()

    /** Antwort von /api/v1/spur übernehmen; `frei` = eigener Zeitraum von–bis. */
    fun verlaufGeladen(antwort: String, titel: String, vonMs: Double, bisMs: Double, frei: Boolean) {
        val v = verlauf ?: return
        val (art, id) = v.quelle
        val z = if (frei) de.nglab.sentinel.kern.spur.Verlauf.freierZeitraum(vonMs.toLong(), bisMs.toLong())
        else de.nglab.sentinel.kern.spur.Zeitraum(titel, vonMs.toLong(), bisMs.toLong())
        v.setzen(de.nglab.sentinel.kern.spur.Spur.ausAntwort(art, id, json.parseToJsonElement(antwort)), z)
    }

    fun verlaufBeenden() { verlauf = null }
    fun verlaufZusammenfassung(): String = verlauf?.zusammenfassung() ?: ""
    fun verlaufZeitraum(): String = verlauf?.zeitraum?.titel ?: ""
    /** Linie des Verlaufs für die Quelle `s-spuren`. */
    fun verlaufGeoJson(): String = de.nglab.sentinel.kern.spur.Spurszene.sammlung(verlauf?.merkmale() ?: emptyList())
    /** Zeit, Ort [lat, lon] und Werte zum Reglerstand: JSON { zeit, ort, text } oder `null`. */
    fun verlaufBei(anteil: Double): String? {
        val v = verlauf ?: return null
        val t = v.zeitBei(anteil) ?: return null
        val o = v.ort(t)
        return buildJsonObject {
            put("zeit", t)
            put("ort", o?.let { buildJsonArray { add(JsonPrimitive(it.lat)); add(JsonPrimitive(it.lon)) } } ?: kotlinx.serialization.json.JsonNull)
            put("text", v.werteBei(t) ?: "")
        }.toString()
    }
    /** Angeklickte Stelle der Spur: JSON { anteil, ort, text } oder `null`, wenn nicht auf der Spur. */
    fun verlaufStelle(lat: Double, lon: Double, toleranzMeter: Double): String? {
        val st = verlauf?.stelle(GeoPunkt(lat, lon), toleranzMeter) ?: return null
        return buildJsonObject {
            put("anteil", st.anteil)
            put("ort", buildJsonArray { add(JsonPrimitive(st.punkt.lat)); add(JsonPrimitive(st.punkt.lon)) })
            put("text", st.text)
        }.toString()
    }
    /** Rahmen [süd, west, nord, ost] zum Einpassen. */
    fun verlaufRahmen(): Array<Double>? = verlauf?.rahmen()?.toTypedArray()

    /** Takt-Auswahl des Streckeneditors (Minuten, 0 = Einzelfahrt) und ihre Beschriftung. */
    val streckenTakte: Array<Int> get() = Streckeneditor.takte.toTypedArray()
    fun streckenTaktText(minuten: Int): String = Streckeneditor.taktText(minuten)

    /** Starthalt für eine neu gewählte Linie (`linie` = JSON von /oepnv/linien/:id): nächster Halt zum Ort. */
    fun streckenStart(linie: String, lat: Double, lon: Double, mitOrt: Boolean): Int =
        Streckeneditor.neu(json.decodeFromString(OsmLinie.serializer(), linie), if (mitOrt) GeoPunkt(lat, lon) else null, 0).start

    /**
     * Streckenentwurf auswerten wie in den Apps (Start/Ende werden geordnet): JSON
     * { start, ende, fehlt, zusammenfassung, markierung } – `markierung` ist die fertige Markierung zum Speichern.
     */
    fun strecke(
        linie: String, start: Int, ende: Int, abfahrtMs: Double, takt: Int,
        fahrzeug: Boolean, strecke: Boolean, halte: Boolean, layerId: String, jetztMs: Double,
    ): String {
        val l = json.decodeFromString(OsmLinie.serializer(), linie)
        var e = Streckenentwurf(l, 0, l.halte.lastIndex.coerceAtLeast(0), abfahrtMs.toLong(), null)
        e = Streckeneditor.mitEnde(Streckeneditor.mitStart(e, start), ende)
        e = Streckeneditor.mitEbenen(Streckeneditor.mitTakt(e, takt), fahrzeug, strecke, halte)
        val fehlt = Streckeneditor.fehlt(e)
        return buildJsonObject {
            put("start", e.start)
            put("ende", e.ende)
            put("fehlt", fehlt)
            put("zusammenfassung", if (fehlt == null) Streckeneditor.zusammenfassung(e) else "")
            if (fehlt == null) put("markierung", json.encodeToJsonElement(Markierung.serializer(), Streckeneditor.markierung(e, layerId, jetztMs.toLong())))
        }.toString()
    }

    /** Material-Symbolname zu einem Kartenbild `sym-<schlüssel>` (für die Bilder, die der Stil anfordert). */
    fun symbolFuerBild(bildname: String): String? = Symbol.entries.firstOrNull { it.bildname == bildname }?.material

    /** ÖPNV-Fahrzeugbild `fz|…` zerlegt: [stil (k, t, s), Material-Symbol, Farbe, Nummer, hell (1/0), rund (1/0)]. */
    fun fahrzeugBild(bildname: String): Array<String>? = de.nglab.sentinel.kern.oepnv.Fahrzeugbild.zerlegen(bildname)?.let {
        arrayOf(it.stil.schluessel, it.material, it.farbe, it.nummer, if (it.hell) "1" else "0", if (it.rund) "1" else "0")
    }
}
