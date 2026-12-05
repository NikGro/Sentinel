package de.nglab.sentinel.kern.oepnv

import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.karte.KartenObjekt
import de.nglab.sentinel.kern.karte.Objektart
import de.nglab.sentinel.kern.karte.Szene
import de.nglab.sentinel.kern.lage.Kurzaktion
import de.nglab.sentinel.kern.lage.Kurzinfo
import de.nglab.sentinel.kern.lage.Kurzzeile
import de.nglab.sentinel.kern.karte.Symbol
import de.nglab.sentinel.kern.modell.Ebene
import de.nglab.sentinel.kern.modell.Form
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.modell.Linienverweis
import de.nglab.sentinel.kern.modell.Markierung
import de.nglab.sentinel.kern.modell.OepnvEbenen
import de.nglab.sentinel.kern.modell.OepnvFahrtDaten
import de.nglab.sentinel.kern.netz.Api
import de.nglab.sentinel.kern.protokoll.json
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put

@Serializable
data class LiveHalt(val name: String, val stopId: String, val lat: Double, val lon: Double) {
    val punkt: GeoPunkt get() = GeoPunkt(lat, lon)
}

/** Linie im Live-Ausschnitt (Suchtreffer). */
data class LiveLinie(val name: String, val typ: String, val farbe: String)

/** Haltestelle aus der Suche. */
@Serializable
data class HaltTreffer(val name: String, val lat: Double, val lon: Double, val meter: Double = 0.0) {
    val punkt: GeoPunkt get() = GeoPunkt(lat, lon)
}

/** Ein fahrendes Fahrzeug auf einem Abschnitt zwischen zwei Halten (Transitous über den eigenen Server). */
@Serializable
data class LiveAbschnitt(
    val tripId: String,
    val name: String,
    val mode: String,
    val from: LiveHalt,
    val to: LiveHalt,
    val dep: Long,
    val arr: Long,
    val realTime: Boolean = false,
    val delay: Int? = null,
    val path: List<List<Double>> = emptyList(),
)

@Serializable
data class FahrtHalt(val name: String, val stopId: String, val lat: Double, val lon: Double, val arr: Long? = null, val dep: Long? = null) {
    val punkt: GeoPunkt get() = GeoPunkt(lat, lon)
}

data class Livestand(val text: String, val art: String)

@Serializable
data class Fahrt(
    val tripId: String,
    val name: String,
    val mode: String,
    val headsign: String = "",
    val color: String? = null,
    val stops: List<FahrtHalt> = emptyList(),
    val path: List<List<Double>> = emptyList(),
    val realTime: Boolean = false,
)

@Serializable
data class Abfahrt(
    val tripId: String,
    val name: String,
    val mode: String,
    val headsign: String = "",
    val time: Long,
    val scheduled: Long,
    val realTime: Boolean = false,
    val color: String? = null,
)

/** Verkehrsarten: OSM-Typ, Farbe und Symbol einer Linie (gleich auf allen Plattformen). */
object Linienart {
    /** Verkehrsart aus dem Transitous-Modus („SUBWAY“); OpenStreetMap-Arten („subway“) bleiben, wie sie sind. */
    fun typ(mode: String): String = when (mode) {
        "bus", "trolleybus", "subway", "light_rail", "train", "tram", "ferry" -> mode
        "SUBWAY" -> "subway"
        "TRAM" -> "tram"
        "FERRY" -> "ferry"
        "SUBURBAN", "REGIONAL_RAIL", "RAIL" -> "train"
        else -> "bus"
    }

    /** Farbe nach Art und Liniennummer (S-Bahn grün, U-Bahn je Linie, Busse rot …), eigene Linienfarbe zuerst. */
    fun farbe(typ: String, ref: String, eigene: String? = null): String {
        if (eigene != null && Regex("^#?[0-9A-Fa-f]{6}$").matches(eigene)) {
            val h = (if (eigene.startsWith("#")) eigene else "#$eigene").uppercase()
            return if (h == "#FFFFFF") "#E2001A" else h
        }
        val r = ref.uppercase()
        return when {
            typ == "subway" || (typ == "bus" && r.startsWith("U")) -> when (r) {
                "U1" -> "#0066B3"; "U2" -> "#E2001A"; "U3" -> "#FFDD00"; "U4" -> "#00A8A8"; "U5" -> "#7C4A9A"; else -> "#0066B3"
            }
            typ == "train" && r.startsWith("S") -> "#00A651"
            typ == "bus" && r.startsWith("S") && r.length <= 3 -> "#00A651"
            typ == "train" -> "#6B6B6B"
            typ == "tram" -> "#C8102E"
            typ == "ferry" -> "#0095DA"
            else -> "#E2001A"
        }
    }

    fun titel(typ: String, ref: String): String = when (typ) {
        "subway" -> "U-Bahn $ref"
        "tram" -> "Straßenbahn $ref"
        "ferry" -> "Fähre $ref"
        "train" -> if (ref.uppercase().startsWith("S")) "S-Bahn $ref" else "Bahn $ref"
        else -> "Bus $ref"
    }

    /** Art für die Darstellung wie bisher: S-Bahn, U-Bahn, Bahn, Straßenbahn, Fähre, Bus. */
    fun art(typ: String, ref: String): String {
        val r = ref.uppercase()
        return when (typ) {
            "subway" -> "u"
            "tram" -> "tram"
            "ferry" -> "faehre"
            "train", "light_rail" -> if (r.startsWith("S")) "s" else "bahn"
            else -> if (r.startsWith("U")) "u" else if (r.startsWith("S") && r.length <= 3) "s" else "bus"
        }
    }

    /** SF Symbol des Fahrzeugs (iOS), wie in der bisherigen App. */
    fun sf(typ: String): String = when (typ) {
        "subway" -> "tram.fill.tunnel"
        "train", "light_rail" -> "train.side.front.car"
        "tram" -> "tram.fill"
        "ferry" -> "ferry.fill"
        else -> "bus.fill"
    }

    /** Material-Symbol des Fahrzeugs (Android, Web). */
    fun material(typ: String): String = when (typ) {
        "subway" -> "subway"
        "train", "light_rail" -> "train"
        "tram" -> "tram"
        "ferry" -> "directions_boat"
        else -> "directions_bus"
    }

    /** Helle Farbe (Text dann schwarz), wie die Liniennummern der bisherigen App. */
    fun hell(hex: String): Boolean {
        val h = hex.removePrefix("#")
        if (h.length != 6) return false
        val v = h.toLongOrNull(16) ?: return false
        val r = ((v shr 16) and 0xFF).toDouble(); val g = ((v shr 8) and 0xFF).toDouble(); val b = (v and 0xFF).toDouble()
        return (0.299 * r + 0.587 * g + 0.114 * b) / 255 > 0.65
    }

    /**
     * Stand eines Live-Fahrzeugs wie bisher unter der Richtung: „pünktlich (Echtzeit)“, „+3 Min. (Echtzeit)“ oder
     * „Fahrplan, keine Echtzeit“; `art` für die Farbe: "puenktlich" (grün), "verspaetet" (orange, ab 2 Min.), "fahrplan" (grau).
     */
    fun livestand(a: LiveAbschnitt): Livestand {
        if (!a.realTime) return Livestand("Fahrplan, keine Echtzeit", "fahrplan")
        val d = a.delay ?: return Livestand("Echtzeit", "puenktlich")
        val min = kotlin.math.round(d / 60.0).toInt()
        return Livestand(if (min <= 0) "pünktlich (Echtzeit)" else "+$min Min. (Echtzeit)", if (d > 120) "verspaetet" else "puenktlich")
    }

    fun verspaetung(delaySekunden: Int?, echtzeit: Boolean): String = when {
        !echtzeit -> "Fahrplan"
        delaySekunden == null -> "Echtzeit"
        delaySekunden < 60 -> "pünktlich"
        else -> "+${(delaySekunden + 30) / 60} Min."
    }
}

/**
 * ÖPNV live im Kartenausschnitt: Fahrzeuge und Haltestellen aus Transitous. Die Fahrzeuge fahren zwischen den Halten
 * flüssig über das Fahrmodell (gleich wie übernommene Strecken). Erst ab Zoom 12 (Fahrzeuge) bzw. 14 (Halte).
 */
class OepnvLive {
    var abschnitte: List<LiveAbschnitt> = emptyList()
        private set
    var halte: List<LiveHalt> = emptyList()
        private set
    /** Ausschnitt zu groß (herauszoomen zeigt keine Fahrzeuge). */
    var zuGross: Boolean = false
        private set

    private val szene = Szene()

    /** Nur die Fahrzeuge dieser Linie zeigen (Suche „Alle Fahrzeuge der Linie …“); Haltestellen dann ausgeblendet. */
    var linienFilter: String? = null

    private fun passt(a: LiveAbschnitt): Boolean = linienFilter?.let { a.name.equals(it, ignoreCase = true) } ?: true

    /** Linien im Ausschnitt, deren Name mit dem Text beginnt (höchstens 12, natürlich sortiert). */
    fun linienTreffer(text: String): List<LiveLinie> {
        val q = text.trim().lowercase()
        if (q.isEmpty()) return emptyList()
        return abschnitte.filter { it.name.lowercase().startsWith(q) }.distinctBy { it.name.lowercase() }
            .map { LiveLinie(it.name, Linienart.typ(it.mode), Linienart.farbe(Linienart.typ(it.mode), it.name)) }
            .sortedWith(compareBy<LiveLinie> { it.name.length }.thenBy { it.name })
            .take(12)
    }

    /** Alle Punkte der Fahrzeuge einer Linie im Ausschnitt (zum Hinzoomen). */
    fun linienPunkte(name: String): List<GeoPunkt> =
        abschnitte.filter { it.name.equals(name, ignoreCase = true) }.flatMap { weg(it).ifEmpty { listOf(it.from.punkt, it.to.punkt) } }

    /** Daten für den Kartenausschnitt laden. Fehler lassen den letzten Stand stehen. */
    @Throws(Exception::class)
    suspend fun laden(api: Api, sued: Double, west: Double, nord: Double, ost: Double, zoom: Double) {
        if (zoom < MIN_ZOOM_FAHRZEUGE) {
            abschnitte = emptyList(); halte = emptyList(); zuGross = false
            return
        }
        runCatching {
            val e = api.oepnvLive(sued, west, nord, ost, zoom.toInt()).jsonObject
            zuGross = e["zuGross"]?.jsonPrimitive?.boolean ?: false
            abschnitte = json.decodeFromJsonElement(ListSerializer(LiveAbschnitt.serializer()), e["fahrzeuge"]!!)
        }
        halte = if (zoom >= MIN_ZOOM_HALTE) runCatching {
            json.decodeFromJsonElement(ListSerializer(LiveHalt.serializer()), api.oepnvHaltestellenLive(sued, west, nord, ost).jsonObject["haltestellen"]!!)
        }.getOrDefault(halte) else emptyList()
    }

    internal fun setzen(a: List<LiveAbschnitt>) { abschnitte = a }

    /**
     * Antworten des Servers übernehmen, wenn die Plattform selbst lädt (Sentinel Web): `fahrzeuge` aus
     * `/api/v1/oepnv/live`, `halte` aus `/api/v1/oepnv/live/haltestellen` (oder `null` unterhalb von Zoom 14).
     */
    fun uebernehmen(fahrzeuge: kotlinx.serialization.json.JsonElement?, halteAntwort: kotlinx.serialization.json.JsonElement?) {
        fahrzeuge?.let { f ->
            runCatching {
                val e = f.jsonObject
                zuGross = e["zuGross"]?.jsonPrimitive?.boolean ?: false
                abschnitte = json.decodeFromJsonElement(ListSerializer(LiveAbschnitt.serializer()), e["fahrzeuge"]!!)
            }
        } ?: run { abschnitte = emptyList(); zuGross = false }
        halte = halteAntwort?.let { h ->
            runCatching { json.decodeFromJsonElement(ListSerializer(LiveHalt.serializer()), h.jsonObject["haltestellen"]!!) }.getOrDefault(halte)
        } ?: emptyList()
    }

    fun leeren() {
        abschnitte = emptyList(); halte = emptyList(); zuGross = false
    }

    private fun weg(a: LiveAbschnitt): List<GeoPunkt> = a.path.filter { it.size >= 2 }.map { GeoPunkt(it[0], it[1]) }

    /** Position eines Fahrzeugs jetzt; `null` außerhalb seines Abschnitts. */
    fun position(a: LiveAbschnitt, jetztMs: Long): GeoPunkt? {
        if (jetztMs < a.dep - 30_000 || jetztMs > a.arr + 30_000) return null
        val typ = Linienart.typ(a.mode)
        val modell = Fahrmodell.abschnitt(a.from.punkt, a.to.punkt, weg(a), a.dep, a.arr, typ)
        // Das Fahrmodell rechnet nach Fahrplan in Sekunden seit 1970 (nicht seit der Abfahrt).
        return modell?.zustand(jetztMs / 1000.0)?.punkt ?: a.from.punkt
    }

    /** Merkmale der Fahrzeuge (für `s-oepnv-fahrzeuge`, gleiche Eigenschaften wie übernommene Fahrzeuge). */
    fun fahrzeugMerkmale(jetztMs: Long): List<JsonObject> = abschnitte.filter { passt(it) }.mapNotNull { a ->
        val p = position(a, jetztMs) ?: return@mapNotNull null
        val typ = Linienart.typ(a.mode)
        szene.merkmal(szene.punkt(p), buildJsonObject {
            put("id", "${Objektart.OepnvLive.schluessel}:${a.tripId}")
            put("art", Objektart.OepnvLive.schluessel)
            put("titel", a.name)
            put("farbe", Linienart.farbe(typ, a.name))
            put("typ", typ)
            put("bild", Fahrzeugbild.name(Fahrzeugstil.Schild, typ, Linienart.farbe(typ, a.name), a.name))
        })
    }

    /** Haltestellen als GeoJSON (Quelle `s-oepnv-live-halte`). */
    fun halteGeoJson(): String = szene.sammlung(halte.filter { linienFilter == null }.map { h ->
        szene.merkmal(szene.punkt(h.punkt), buildJsonObject {
            put("id", "${Objektart.HaltLive.schluessel}:${h.stopId}")
            put("art", Objektart.HaltLive.schluessel)
            put("titel", h.name)
        })
    })

    fun abschnitt(tripId: String): LiveAbschnitt? = abschnitte.firstOrNull { it.tripId == tripId }
    fun halt(stopId: String): LiveHalt? = halte.firstOrNull { it.stopId == stopId }

    /** Kurzübersicht eines Live-Fahrzeugs bzw. einer Haltestelle. */
    fun kurzinfo(objekt: KartenObjekt, jetztMs: Long): Kurzinfo? = when (objekt.art) {
        Objektart.OepnvLive -> abschnitt(objekt.id)?.let { a ->
            val typ = Linienart.typ(a.mode)
            Kurzinfo(
                titel = Linienart.titel(typ, a.name),
                untertitel = "${a.from.name} → ${a.to.name}",
                farbe = Linienart.farbe(typ, a.name),
                symbol = Symbol.Bahn,
                zeilen = listOf(
                    Kurzzeile("Abfahrt", Format.uhrzeit(a.dep)),
                    Kurzzeile("Ankunft", "${Format.uhrzeit(a.arr)} in ${a.to.name}"),
                    Kurzzeile("Stand", Linienart.verspaetung(a.delay, a.realTime)),
                ),
                ort = position(a, jetztMs),
                aktionen = listOf(Kurzaktion.Details, Kurzaktion.Hinfuehren),
            )
        }
        Objektart.HaltLive -> halt(objekt.id)?.let { h ->
            Kurzinfo(
                titel = h.name, untertitel = "Haltestelle", farbe = "#1E7A3C", symbol = Symbol.Haltestelle,
                zeilen = emptyList(), ort = h.punkt, aktionen = listOf(Kurzaktion.Details, Kurzaktion.Hinfuehren),
            )
        }
        else -> null
    }

    companion object {
        const val MIN_ZOOM_FAHRZEUGE = 12.0
        const val MIN_ZOOM_HALTE = 14.0
        /** Neu laden spätestens nach dieser Zeit (Fahrzeuge erreichen ihre nächsten Halte). */
        const val AKTUALISIEREN_MS = 20_000L

        /** Haltestellen zum Text (eigene Daten, sonst Transitous), nächstgelegene zuerst. */
        @Throws(Exception::class)
        suspend fun haltestellen(api: Api, text: String, nahe: GeoPunkt?): List<HaltTreffer> {
            if (text.trim().length < 3) return emptyList()
            return runCatching {
                json.decodeFromJsonElement(ListSerializer(HaltTreffer.serializer()), api.oepnvHaltestellenSuche(text.trim(), nahe).jsonObject["haltestellen"]!!)
            }.getOrDefault(emptyList())
        }

        @Throws(Exception::class)
        suspend fun fahrt(api: Api, tripId: String): Fahrt? = runCatching { json.decodeFromJsonElement(Fahrt.serializer(), api.oepnvFahrt(tripId)) }.getOrNull()

        @Throws(Exception::class)
        suspend fun abfahrten(api: Api, stopId: String): List<Abfahrt> = runCatching {
            json.decodeFromJsonElement(ListSerializer(Abfahrt.serializer()), api.oepnvAbfahrten(stopId).jsonObject["abfahrten"]!!)
        }.getOrDefault(emptyList())

        /**
         * Fahrt als ÖPNV-Strecke in die Lage übernehmen: Fahrzeug fährt nach echtem Fahrplan (der Server führt
         * Verspätungen nach); Strecke und Halte sind einzeln zuschaltbar. Nur das Fahrzeug: verschwindet nach Ankunft.
         */
        fun alsStrecke(f: Fahrt, fahrzeug: Boolean, strecke: Boolean, halte: Boolean, jetztMs: Long): Markierung? {
            if (f.stops.size < 2) return null
            val typ = Linienart.typ(f.mode)
            val zeiten = f.stops.map { it.dep ?: it.arr }
            return Markierung(
                layerId = Ebene.LAGE,
                typ = Form.OepnvLinie,
                titel = if (f.headsign.isBlank()) f.name else "${f.name} → ${f.headsign}",
                farbe = Linienart.farbe(typ, f.name, f.color),
                punkte = f.stops.map { it.punkt },
                zeit = zeiten.firstNotNullOfOrNull { it },
                linie = Linienverweis(id = f.tripId, ref = f.name, typ = typ, richtung = f.headsign),
                haltNamen = f.stops.map { it.name },
                weg = f.path.filter { it.size >= 2 }.map { GeoPunkt(it[0], it[1]) },
                fahrt = OepnvFahrtDaten(id = f.tripId, zeiten = zeiten, haltIds = f.stops.map { it.stopId }, echtzeit = f.realTime, stand = jetztMs),
                ebenen = OepnvEbenen(fahrzeug = fahrzeug, strecke = strecke, halte = halte),
                ablauf = if (fahrzeug && !strecke && !halte) zeiten.lastOrNull { it != null }?.plus(300_000) else null,
            )
        }

        fun alsHaltestelle(h: LiveHalt): Markierung =
            Markierung(layerId = Ebene.LAGE, typ = Form.Haltestelle, titel = h.name, farbe = "#0A84FF", punkte = listOf(h.punkt))
    }
}

/** Einsteigen in eine ÖPNV-Fahrt: selbst (Fortbewegung) oder eine Zielperson (Bindung an das Fahrzeug in der Lage). */
object Einsteigen {
    /** Eigene Fortbewegung „ÖPNV“ für diese Fahrt. */
    fun eigeneFahrt(f: Fahrt): de.nglab.sentinel.kern.modell.OepnvFahrt =
        de.nglab.sentinel.kern.modell.OepnvFahrt(linienId = f.tripId, linie = f.name, richtung = f.headsign)

    /** Zielpersonen, die einsteigen können. */
    fun personen(stand: de.nglab.sentinel.kern.lage.LageStand): List<de.nglab.sentinel.kern.modell.Versioniert<de.nglab.sentinel.kern.modell.Ziel>> =
        stand.zieleSortiert.filter { it.data.art == de.nglab.sentinel.kern.modell.Zielart.Person }

    /** Bereits übernommenes Fahrzeug derselben Fahrt (sonst wird es zum Einsteigen angelegt). */
    fun vorhandenesFahrzeug(stand: de.nglab.sentinel.kern.lage.LageStand, tripId: String): String? =
        stand.markierungen.entries.firstOrNull { it.value.data.typ.istOepnv && it.value.data.fahrt?.id == tripId }?.key

    /** Zielperson an das Fahrzeug binden (rückt mit, Symbol am Fahrzeug). */
    fun zielBinden(z: de.nglab.sentinel.kern.modell.Ziel, markierungId: String): de.nglab.sentinel.kern.modell.Ziel =
        z.copy(bindung = de.nglab.sentinel.kern.modell.Bindung(de.nglab.sentinel.kern.modell.BindungsArt.Oepnv, markierungId))

    /**
     * Zielperson in diese Fahrt einsteigen lassen: an das schon übernommene Fahrzeug der Fahrt binden, sonst das
     * Fahrzeug (mit den gewählten Teilen) anlegen. `false`, wenn die Person oder die Fahrt nicht passt.
     */
    fun zielEinsteigen(lage: de.nglab.sentinel.kern.lage.Lage, stand: de.nglab.sentinel.kern.lage.LageStand, f: Fahrt, zielId: String,
                       strecke: Boolean = false, halte: Boolean = false, jetztMs: Long): Boolean {
        val z = stand.ziele[zielId]?.data ?: return false
        val fahrzeugId = vorhandenesFahrzeug(stand, f.tripId) ?: run {
            val m = OepnvLive.alsStrecke(f, fahrzeug = true, strecke = strecke, halte = halte, jetztMs = jetztMs) ?: return false
            de.nglab.sentinel.kern.lage.Lage.neueId().also { lage.markierungSichern(m, it) }
        }
        return lage.setzen(de.nglab.sentinel.kern.modell.Art.Ziel, zielId, zielBinden(z, fahrzeugId))
    }
}

/**
 * Wozu die ÖPNV-Karte geöffnet ist (wie in der früheren App): Fahrzeug, Strecke oder Haltestellen übernehmen
 * (Plus-Menü), selbst einsteigen (Fortbewegung ÖPNV) oder eine Zielperson einsteigen lassen (Zielansicht, Unterwegs).
 */
sealed interface OepnvZweck {
    val hinweis: String
    data object Uebernehmen : OepnvZweck { override val hinweis get() = "Fahrzeug oder Haltestelle antippen" }
    data object Einsteigen : OepnvZweck { override val hinweis get() = "Fahrzeug antippen, in das Sie einsteigen" }
    data class Zielperson(val zielId: String) : OepnvZweck { override val hinweis get() = "Fahrzeug antippen, in das die Person einsteigt" }

    companion object {
        /** Teile, die beim Übernehmen bzw. Einsteigen zusätzlich auf die Lagekarte kommen (früher Pillen). */
        val teile = listOf("fahrzeug" to "Fahrzeug", "strecke" to "Strecke", "halte" to "Haltestellen")
        const val QUELLE = "Daten: Transitous · DELFI u. a. · Echtzeit, wo verfügbar"
    }
}

/**
 * Bild eines ÖPNV-Fahrzeugs auf der Karte, wie in der bisherigen App. Der Stil fordert es mit seinem Namen an
 * (`fz|stil|typ|#farbe|nummer`), jede Plattform zeichnet es selbst:
 * - Kapsel: übernommenes Fahrzeug auf der Lagekarte, Fahrzeugsymbol und Nummer in Weiß auf der Linienfarbe,
 *   weißer Rand (gestrichelt, wenn es nur im Takt geschätzt ist), Schatten; 24 pt hoch.
 * - Schild: fahrendes Fahrzeug in der ÖPNV-Karte als Liniennummer im HVV-Stil (S-Bahn rund, sonst eckig).
 */
enum class Fahrzeugstil(val schluessel: String) { Kapsel("k"), Takt("t"), Schild("s") }

/** Zerlegter Bildname eines ÖPNV-Fahrzeugs (siehe [Fahrzeugbild]). */
data class Fahrzeugteile(val stil: Fahrzeugstil, val typ: String, val farbe: String, val nummer: String) {
    val art: String get() = Linienart.art(typ, nummer)
    val sf: String get() = Linienart.sf(typ)
    val material: String get() = Linienart.material(typ)
    val hell: Boolean get() = Linienart.hell(farbe)
    val rund: Boolean get() = art == "s"
}

object Fahrzeugbild {
    fun name(stil: Fahrzeugstil, typ: String, farbe: String, nummer: String): String =
        "fz|${stil.schluessel}|$typ|$farbe|${nummer.replace("|", "/")}"

    fun zerlegen(name: String): Fahrzeugteile? {
        if (!name.startsWith("fz|")) return null
        val t = name.split("|", limit = 5)
        if (t.size < 5) return null
        val stil = Fahrzeugstil.entries.firstOrNull { it.schluessel == t[1] } ?: return null
        return Fahrzeugteile(stil, t[2], t[3], t[4])
    }
}
