package de.nglab.sentinel.kern

import de.nglab.sentinel.kern.karte.KartenObjekt
import de.nglab.sentinel.kern.karte.Objektart
import de.nglab.sentinel.kern.lage.Kurzaktion
import de.nglab.sentinel.kern.lage.Kurzinfo
import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.modell.Form
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.modell.Markierung
import de.nglab.sentinel.kern.modell.Versioniert
import de.nglab.sentinel.kern.modell.ZeitPunkt
import de.nglab.sentinel.kern.modell.Ziel
import de.nglab.sentinel.kern.modell.Zielart
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class KurzinfoTest {
    private val stand = LageStand(
        markierungen = mapOf("m" to Versioniert("m", data = Markierung(layerId = "lage", typ = Form.Kreis, punkte = listOf(GeoPunkt(53.0, 10.0)), radius = 150.0))),
        ziele = mapOf("z" to Versioniert("z", data = Ziel(art = Zielart.Fahrzeug, kennzeichen = "HH AB 1", standort = ZeitPunkt(53.0, 10.01, 0)))),
    )

    @Test
    fun markierungMitRadiusUndAktionen() {
        val k = Kurzinfo.fuer(stand, KartenObjekt(Objektart.Markierung, "m"), 60_000, GeoPunkt(53.0, 10.0))!!
        assertEquals("Kreis", k.titel)
        assertTrue(k.zeilen.any { it.titel == "Umkreis" && it.wert == "150 m" })
        assertEquals("Kreis", k.untertitel, "Art der Form, dahinter die Ebene, sofern bekannt")
        assertTrue(k.fusszeile!!.startsWith("Zuletzt geändert von"))
        assertEquals(listOf(Kurzaktion.Hinfuehren, Kurzaktion.Bearbeiten, Kurzaktion.Verschieben), k.aktionen)
    }

    @Test
    fun zielWieBisher() {
        val k = Kurzinfo.fuer(stand, KartenObjekt(Objektart.Ziel, "z"), 60_000, GeoPunkt(53.0, 10.0))!!
        assertEquals("HH AB 1", k.titel)
        assertTrue(k.untertitel.startsWith("Zielfahrzeug"))
        assertTrue(Kurzaktion.Bearbeiten in k.aktionen)
        assertNull(Kurzinfo.fuer(stand, KartenObjekt(Objektart.Ziel, "weg"), 0, null))
    }
}

class TippstelleTest {
    @Test
    fun linieZeigtWegVomAnfangUndBisZumEnde() {
        val linie = Markierung(layerId = "lage", typ = Form.Linie, punkte = listOf(GeoPunkt(53.55, 10.0), GeoPunkt(53.55, 10.02)))
        val stand = LageStand(ichId = "ich", markierungen = mapOf("l" to Versioniert("l", data = linie)))
        val o = KartenObjekt(Objektart.Markierung, "l")
        val z = de.nglab.sentinel.kern.lage.Tippstelle.zeile(stand, o, GeoPunkt(53.5501, 10.01), null)
        kotlin.test.assertNotNull(z)
        kotlin.test.assertTrue(z.wert.contains("vom Anfang") && z.wert.contains("bis zum Ende"))
        kotlin.test.assertNull(de.nglab.sentinel.kern.lage.Tippstelle.zeile(stand, o, GeoPunkt(53.56, 10.01), null))
        kotlin.test.assertNull(de.nglab.sentinel.kern.lage.Tippstelle.zeile(stand, o, null, null))
    }
}
