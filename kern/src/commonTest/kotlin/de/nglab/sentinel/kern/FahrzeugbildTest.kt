package de.nglab.sentinel.kern

import de.nglab.sentinel.kern.oepnv.Fahrzeugbild
import de.nglab.sentinel.kern.oepnv.Fahrzeugstil
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class FahrzeugbildTest {
    @Test
    fun nameUndZerlegen() {
        val n = Fahrzeugbild.name(Fahrzeugstil.Takt, "bus", "#E2001A", "M5")
        assertEquals("fz|t|bus|#E2001A|M5", n)
        val t = Fahrzeugbild.zerlegen(n)!!
        assertEquals(Fahrzeugstil.Takt, t.stil)
        assertEquals("bus", t.art)
        assertEquals("bus.fill", t.sf)
        assertEquals("directions_bus", t.material)
        assertNull(Fahrzeugbild.zerlegen("schild-#FFFFFF"))
    }

    @Test
    fun sBahnRundUndU3Hell() {
        assertTrue(Fahrzeugbild.zerlegen(Fahrzeugbild.name(Fahrzeugstil.Schild, "train", "#00A651", "S1"))!!.rund)
        assertTrue(Fahrzeugbild.zerlegen(Fahrzeugbild.name(Fahrzeugstil.Schild, "subway", "#FFDD00", "U3"))!!.hell)
    }
}

class FunkrufnameTest {
    @Test
    fun normalisiert() {
        assertEquals("P 35/24", de.nglab.sentinel.kern.lage.Fahrzeugeditor.funkrufnameNormal("p35/24"))
        assertEquals("ADL 1/2", de.nglab.sentinel.kern.lage.Fahrzeugeditor.funkrufnameNormal(" adl 1/2 "))
        assertNull(de.nglab.sentinel.kern.lage.Fahrzeugeditor.funkrufnameNormal("Adler 21"))
        assertEquals("Empfohlen ist das Format „P 35/24“.", de.nglab.sentinel.kern.lage.Fahrzeugeditor.formatHinweis(de.nglab.sentinel.kern.modell.Fahrzeug(funkrufname = "Adler")))
    }
}

class FahrtAbschnittTest {
    @Test
    fun oepnvFahrzeug() {
        val m = de.nglab.sentinel.kern.modell.Markierung(
            layerId = "l", typ = de.nglab.sentinel.kern.modell.Form.OepnvFahrzeug,
            punkte = listOf(de.nglab.sentinel.kern.modell.GeoPunkt(53.55, 10.0), de.nglab.sentinel.kern.modell.GeoPunkt(53.56, 10.01)),
            linie = de.nglab.sentinel.kern.modell.Linienverweis(id = "x", ref = "5", typ = "bus", richtung = "Nedderfeld"),
            haltNamen = listOf("Hbf", "Dammtor"), zeit = 1_000_000L, ablauf = 2_000_000L,
        )
        val z = de.nglab.sentinel.kern.lage.Kurzinfo.fahrt(m, 0L)
        assertEquals("Hbf → Dammtor (2 Halte)", z.first().wert)
        assertTrue(z.any { it.wert == de.nglab.sentinel.kern.lage.Kurzinfo.GESCHAETZT })
        assertTrue(z.any { it.titel == "Status" && it.wert.startsWith("Abfahrt") })
        assertEquals("1:05", de.nglab.sentinel.kern.format.Format.countdown(65_000, 0))
        assertEquals("1:00:05", de.nglab.sentinel.kern.format.Format.countdown(3_605_000, 0))
    }
}
