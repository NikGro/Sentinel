package de.nglab.sentinel.kern.navi

import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.netz.Api
import de.nglab.sentinel.kern.oepnv.OepnvSimulation
import de.nglab.sentinel.kern.protokoll.json
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.jsonObject
import kotlin.math.PI
import kotlin.math.cos

/** Querstraße an der Route: Name und Kreuzungspunkt. */
@Serializable
data class Querstrasse(val name: String, val lat: Double, val lon: Double) {
    val punkt: GeoPunkt get() = GeoPunkt(lat, lon)
}

/** Querstraße voraus mit Entfernung entlang der restlichen Route. */
data class QuerstrasseVoraus(val name: String, val punkt: GeoPunkt, val meter: Double)

/**
 * Querstraßen während der Navigation als Sprechblasen an der Route (gleich in iOS, Android und Web): einmal je Route
 * vom Server geladen, angezeigt werden nur die nächsten voraus.
 */
class Querstrassen {
    private var geladenFuer: List<GeoPunkt>? = null
    var liste: List<Querstrasse> = emptyList()
        private set

    /**
     * Für eine neue Route laden. Neuberechnungen auf derselben Strecke (Anfang und Ende kaum verschoben) laden nicht
     * erneut. `true`, wenn sich die Liste geändert hat.
     */
    @Throws(Exception::class)
    suspend fun aktualisieren(api: Api, route: List<GeoPunkt>): Boolean {
        if (route.size < 2) {
            val war = liste.isNotEmpty()
            liste = emptyList(); geladenFuer = null
            return war
        }
        val alt = geladenFuer
        if (alt != null && gleicheStrecke(alt, route)) return false
        geladenFuer = route
        val neu = runCatching {
            json.decodeFromJsonElement(ListSerializer(Querstrasse.serializer()), api.routeQuerstrassen(ausduennen(route, 600)).jsonObject["strassen"]!!)
        }.getOrDefault(emptyList())
        liste = neu
        return true
    }

    fun zuruecksetzen() {
        liste = emptyList(); geladenFuer = null
    }

    /** Die nächsten Querstraßen voraus auf der restlichen Route (je Name nur die nächste). */
    fun voraus(rest: List<GeoPunkt>, bisMeter: Double = 900.0, hoechstens: Int = 3): List<QuerstrasseVoraus> =
        Companion.voraus(liste, rest, bisMeter, hoechstens)

    companion object {
        /** Ab so viel Abstand zur Route gilt eine Kreuzung nicht mehr als auf ihr. */
        const val AUF_ROUTE_M = 20.0
        /** Kreuzungen näher als das sind gerade erreicht und werden nicht mehr angezeigt. */
        const val SCHON_DA_M = 25.0

        fun gleicheStrecke(a: List<GeoPunkt>, b: List<GeoPunkt>): Boolean =
            OepnvSimulation.meter(a.last(), b.last()) < 30 && b.any { OepnvSimulation.meter(it, a.first()) < 60 } ||
                OepnvSimulation.meter(a.last(), b.last()) < 30 && a.any { OepnvSimulation.meter(it, b.first()) < 60 }

        fun ausduennen(punkte: List<GeoPunkt>, hoechstens: Int): List<GeoPunkt> {
            if (punkte.size <= hoechstens) return punkte
            val schritt = (punkte.size - 1).toDouble() / (hoechstens - 1)
            return (0 until hoechstens).map { punkte[(it * schritt).toInt().coerceAtMost(punkte.lastIndex)] }
        }

        fun voraus(alle: List<Querstrasse>, rest: List<GeoPunkt>, bisMeter: Double, hoechstens: Int): List<QuerstrasseVoraus> {
            if (rest.size < 2 || alle.isEmpty()) return emptyList()
            val treffer = alle.mapNotNull { q ->
                entlang(rest, q.punkt)?.takeIf { it in SCHON_DA_M..bisMeter }?.let { QuerstrasseVoraus(q.name, q.punkt, it) }
            }
            return treffer.sortedBy { it.meter }.distinctBy { it.name }.take(hoechstens)
        }

        /** Meter entlang der Linie bis zum Lotpunkt von `p`, wenn `p` nah an ihr liegt; sonst `null`. */
        fun entlang(linie: List<GeoPunkt>, p: GeoPunkt): Double? = entlang(linie, p, AUF_ROUTE_M)

        /** Wie [entlang], mit eigener Toleranz (z. B. für einen Fingertipp). */
        fun entlang(linie: List<GeoPunkt>, p: GeoPunkt, toleranzMeter: Double): Double? {
            var summe = 0.0
            var bester: Double? = null
            var besterAbstand = toleranzMeter
            for (i in 0 until linie.lastIndex) {
                val a = linie[i]; val b = linie[i + 1]
                val k = cos(a.lat * PI / 180) * 111_320.0
                val bx = (b.lon - a.lon) * k; val by = (b.lat - a.lat) * 110_540.0
                val px = (p.lon - a.lon) * k; val py = (p.lat - a.lat) * 110_540.0
                val laenge2 = bx * bx + by * by
                val t = if (laenge2 > 0) ((px * bx + py * by) / laenge2).coerceIn(0.0, 1.0) else 0.0
                val dx = px - t * bx; val dy = py - t * by
                val abstand = kotlin.math.sqrt(dx * dx + dy * dy)
                val laenge = kotlin.math.sqrt(laenge2)
                if (abstand <= besterAbstand) {
                    besterAbstand = abstand
                    bester = summe + t * laenge
                }
                summe += laenge
            }
            return bester
        }
    }
}
