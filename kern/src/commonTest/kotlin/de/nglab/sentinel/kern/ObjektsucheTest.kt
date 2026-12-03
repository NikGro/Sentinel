package de.nglab.sentinel.kern

import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.lage.Objektsuche
import de.nglab.sentinel.kern.modell.Fahnder
import de.nglab.sentinel.kern.modell.Position
import de.nglab.sentinel.kern.modell.Versioniert
import kotlin.test.Test
import kotlin.test.assertEquals

class ObjektsucheTest {
    @Test
    fun liveNurMitFrischerPositionUndOnline() {
        val stand = LageStand(
            ichId = "ich",
            fahnder = mapOf(
                "a" to Versioniert("a", data = Fahnder("Anna", "Adler", "PK 1")),
                "b" to Versioniert("b", data = Fahnder("Bernd", "Adlerauge", "PK 1")),
            ),
            positionen = mapOf("a" to Position(53.0, 10.0, 1_000_000), "b" to Position(53.0, 10.0, 1_000_000 - 600_000)),
            online = setOf("a", "b"),
        )
        val t = Objektsuche.treffer(stand, "adler", 1_000_000 + 30_000)
        assertEquals(listOf("Adler" to true, "Adlerauge" to false), t.map { it.titel to it.live })
        assertEquals(emptyList(), Objektsuche.treffer(stand, "", 0))
    }
}

class VerlaufStelleTest {
    @Test
    fun stelleUndTrackerQuelle() {
        val punkte = (0..10).map {
            de.nglab.sentinel.kern.spur.SpurPunkt(de.nglab.sentinel.kern.modell.GeoPunkt(53.0 + it * 0.001, 10.0), 1_000_000L + it * 10_000, 10.0, de.nglab.sentinel.kern.spur.SpurQuelle.Tracker)
        }
        val o = de.nglab.sentinel.kern.karte.KartenObjekt(de.nglab.sentinel.kern.karte.Objektart.Markierung, "m1")
        val stand = LageStand(
            markierungen = mapOf("m1" to Versioniert("m1", data = de.nglab.sentinel.kern.modell.Markierung(layerId = "lage", typ = de.nglab.sentinel.kern.modell.Form.Marker, punkte = listOf(de.nglab.sentinel.kern.modell.GeoPunkt(53.0, 10.0)), trackerId = "t9"))),
        )
        val v = de.nglab.sentinel.kern.spur.Verlauf.fuer(stand, o, "Peilsender")!!
        assertEquals("tracker", v.art)
        v.setzen(de.nglab.sentinel.kern.spur.Spur("tracker", "t9", punkte), de.nglab.sentinel.kern.spur.Verlauf.freierZeitraum(2_000_000, 1_000_000))
        assertEquals(1_000_000, v.zeitraum!!.vonMs)
        val st = v.stelle(de.nglab.sentinel.kern.modell.GeoPunkt(53.0051, 10.0001), 50.0)!!
        assertEquals(1_050_000, st.zeitMs)
        assertEquals(0.5, st.anteil)
        kotlin.test.assertTrue("36 km/h" in st.text && "Tracker" in st.text, st.text)
        kotlin.test.assertNull(v.stelle(de.nglab.sentinel.kern.modell.GeoPunkt(53.005, 10.01), 50.0))
        kotlin.test.assertNull(de.nglab.sentinel.kern.spur.Verlauf.fuer(LageStand(), o, "x"))
    }
}
