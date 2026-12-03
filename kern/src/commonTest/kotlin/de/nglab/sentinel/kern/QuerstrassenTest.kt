package de.nglab.sentinel.kern

import de.nglab.sentinel.kern.karte.Szene
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.navi.Querstrasse
import de.nglab.sentinel.kern.navi.Querstrassen
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class QuerstrassenTest {
    // Route nach Norden, etwa 1,1 km lang
    private val route = (0..10).map { GeoPunkt(53.55 + it * 0.001, 10.0) }

    @Test
    fun nurVorausUndNahAnDerRoute() {
        val alle = listOf(
            Querstrasse("Hinten", 53.5495, 10.0),
            Querstrasse("Gleich da", 53.5501, 10.0),
            Querstrasse("Erste", 53.552, 10.0),
            Querstrasse("Daneben", 53.553, 10.002),
            Querstrasse("Zweite", 53.554, 10.0),
            Querstrasse("Erste", 53.556, 10.0),
            Querstrasse("Weit", 53.5599, 10.0),
        )
        val v = Querstrassen.voraus(alle, route, 900.0, 3)
        assertEquals(listOf("Erste", "Zweite"), v.map { it.name })
        assertTrue(v[0].meter in 215.0..230.0, "meter=${v[0].meter}")
    }

    @Test
    fun entlangNullAbseits() {
        assertNull(Querstrassen.entlang(route, GeoPunkt(53.555, 10.01)))
    }

    @Test
    fun gleicheStreckeErkennt() {
        assertTrue(Querstrassen.gleicheStrecke(route, route.drop(3)))
        assertTrue(!Querstrassen.gleicheStrecke(route, listOf(GeoPunkt(53.0, 10.0), GeoPunkt(53.1, 10.0))))
    }

    @Test
    fun navigationMitFahneUndBlasen() {
        val v = Querstrassen.voraus(listOf(Querstrasse("Erste", 53.552, 10.0)), route, 900.0, 3)
        val json = Szene().navigation(route, false, v, null)
        assertTrue("\"querstrasse\"" in json && "\"ziel\"" in json && "Erste" in json)
        assertEquals(Szene().navigation(emptyList(), false, v, null), Szene().route(emptyList(), false))
    }

    @Test
    fun ausduennenBehaeltEnden() {
        val viele = (0..2000).map { GeoPunkt(53.0 + it * 0.0001, 10.0) }
        val d = Querstrassen.ausduennen(viele, 600)
        assertEquals(600, d.size); assertEquals(viele.first(), d.first()); assertEquals(viele.last(), d.last())
    }
}
