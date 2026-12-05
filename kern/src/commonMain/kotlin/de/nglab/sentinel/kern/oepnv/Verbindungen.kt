package de.nglab.sentinel.kern.oepnv

import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.netz.Api
import de.nglab.sentinel.kern.protokoll.json
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.jsonObject

@Serializable
data class PlanHalt(val name: String = "", val lat: Double, val lon: Double, val time: Long = 0) {
    val punkt: GeoPunkt get() = GeoPunkt(lat, lon)
}

/** Abschnitt einer Verbindung: zu Fuß (`WALK`) oder mit einer Linie. */
@Serializable
data class PlanAbschnitt(
    val mode: String,
    val name: String = "",
    val headsign: String = "",
    val from: PlanHalt,
    val to: PlanHalt,
    val stops: Int = 0,
    val realTime: Boolean = false,
    val path: List<List<Double>> = emptyList(),
) {
    val zuFuss: Boolean get() = mode == "WALK"
    val farbe: String get() = if (zuFuss) Verbindungen.FUSS_FARBE else Linienart.farbe(Linienart.typ(mode), name)
    val weg: List<GeoPunkt> get() = path.filter { it.size >= 2 }.map { GeoPunkt(it[0], it[1]) }.ifEmpty { listOf(from.punkt, to.punkt) }
}

/** Verbindung mit Bus und Bahn (Transitous), wie sie der Server liefert. */
@Serializable
data class Oepnvverbindung(val start: Long, val end: Long, val transfers: Int = 0, val legs: List<PlanAbschnitt> = emptyList())

/** Schritt in der Navi-Leiste (siehe `Verbindungen.naviSchritte`); `linie` null heißt zu Fuß. */
data class Navischritt(val linie: String?, val mode: String, val titel: String, val ab: String, val an: String, val echtzeit: Boolean)

/** Ein Schritt der Schrittfolge: Uhrzeit, was zu tun ist, Zusatz (Halte, Dauer). */
data class Verbindungsschritt(val zeit: String, val titel: String, val zusatz: String, val linie: String?, val mode: String, val farbe: String, val bisMs: Long)

/**
 * Zu Fuß mit Bus und Bahn: Verbindungen suchen, als Schrittfolge zeigen und auf der Karte zeichnen (gleich in iOS,
 * Android und Web). Der aktuelle Schritt richtet sich nach der Uhr.
 */
object Verbindungen {
    const val FUSS_FARBE = "#8E8E93"

    @Throws(Exception::class)
    suspend fun laden(api: Api, von: GeoPunkt, nach: GeoPunkt): List<Oepnvverbindung> = runCatching {
        json.decodeFromJsonElement(ListSerializer(Oepnvverbindung.serializer()), api.oepnvVerbindung(von, nach).jsonObject["verbindungen"]!!)
    }.getOrDefault(emptyList())

    fun titel(v: Oepnvverbindung): String = "${Format.uhrzeit(v.start)} – ${Format.uhrzeit(v.end)}"

    fun untertitel(v: Oepnvverbindung): String {
        val minuten = ((v.end - v.start) / 60_000).coerceAtLeast(0)
        val umstiege = when (v.transfers) { 0 -> "ohne Umstieg"; 1 -> "1 Umstieg"; else -> "${v.transfers} Umstiege" }
        return "$minuten min, $umstiege"
    }

    /** Fahrten mit Linien (für die Linienschilder in der Liste). */
    fun linien(v: Oepnvverbindung): List<PlanAbschnitt> = v.legs.filter { !it.zuFuss }

    fun schritte(v: Oepnvverbindung): List<Verbindungsschritt> {
        val ergebnis = mutableListOf<Verbindungsschritt>()
        v.legs.forEachIndexed { i, a ->
            val minuten = ((a.to.time - a.from.time) / 60_000).coerceAtLeast(1)
            if (a.zuFuss) {
                val ziel = if (i == v.legs.lastIndex) "zum Ziel" else "zu ${a.to.name.ifBlank { "Haltestelle" }}"
                ergebnis += Verbindungsschritt(Format.uhrzeit(a.from.time), "Zu Fuß $ziel", "$minuten min", null, a.mode, a.farbe, a.to.time)
            } else {
                val richtung = if (a.headsign.isBlank()) "" else " Richtung ${a.headsign}"
                ergebnis += Verbindungsschritt(
                    Format.uhrzeit(a.from.time), "${a.name}$richtung ab ${a.from.name}",
                    "${if (a.stops == 1) "1 Halt" else "${a.stops} Halte"}, $minuten min${if (a.realTime) ", Echtzeit" else ""}", a.name, a.mode, a.farbe, a.from.time,
                )
                ergebnis += Verbindungsschritt(Format.uhrzeit(a.to.time), "Aussteigen: ${a.to.name}", "", a.name, a.mode, a.farbe, a.to.time)
            }
        }
        ergebnis += Verbindungsschritt(Format.uhrzeit(v.end), "Ankunft am Ziel", "", null, "WALK", FUSS_FARBE, Long.MAX_VALUE)
        return ergebnis
    }

    /** Dauer eines Abschnitts in ganzen Minuten (gerundet, mindestens 1) wie bisher. */
    fun minuten(a: PlanAbschnitt): Long = ((a.to.time - a.from.time + 30_000) / 60_000).coerceAtLeast(1)

    /**
     * Schritte in der Navi-Leiste wie bisher (aufgeklappte Verbindung): Fußweg „5 Min. zu Fuß bis X“ bzw. „… zum
     * Ziel“; Fahrt mit „Richtung …“, „08:12 ab X“, „08:30 an Y · 6 Halte“ und Echtzeit-Zeichen.
     */
    fun naviSchritte(v: Oepnvverbindung): List<Navischritt> = v.legs.mapIndexed { i, a ->
        if (a.zuFuss) {
            val minuten = minuten(a)
            Navischritt(null, a.mode, "$minuten Min. zu Fuß" + if (i == v.legs.lastIndex) " zum Ziel" else " bis ${a.to.name}", "", "", false)
        } else {
            Navischritt(a.name, a.mode, "Richtung ${a.headsign}", "${Format.uhrzeit(a.from.time)} ab ${a.from.name}",
                "${Format.uhrzeit(a.to.time)} an ${a.to.name} · ${a.stops} ${if (a.stops == 1) "Halt" else "Halte"}", a.realTime)
        }
    }

    /** Index des aktuellen Schritts: der erste, dessen Zeit noch nicht vorbei ist. */
    fun aktuell(schritte: List<Verbindungsschritt>, jetztMs: Long): Int =
        schritte.indexOfFirst { it.bisMs >= jetztMs }.let { if (it < 0) schritte.lastIndex else it }
}
