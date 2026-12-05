package de.nglab.sentinel.kern

import de.nglab.sentinel.kern.modell.Form
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.oepnv.LinienHalt
import de.nglab.sentinel.kern.oepnv.LinienTreffer
import de.nglab.sentinel.kern.oepnv.OsmLinie
import de.nglab.sentinel.kern.oepnv.Streckeneditor
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class StreckeneditorTest {
    private val linie = OsmLinie(
        id = "r1", ref = "U3", typ = "subway", von = "A", nach = "D",
        halte = listOf(LinienHalt("A", 48.10, 11.50), LinienHalt("B", 48.11, 11.50), LinienHalt("C", 48.12, 11.50), LinienHalt("D", 48.13, 11.50)),
        weg = (0..30).map { listOf(48.10 + it * 0.001, 11.50) },
    )

    @Test
    fun neuStartetAmNaechstenHalt() {
        val e = Streckeneditor.neu(linie, GeoPunkt(48.111, 11.50), 61_000)
        assertEquals(1, e.start)
        assertEquals(3, e.ende)
        assertEquals(120_000, e.abfahrtMs)
        // Am Endhalt wird nicht gestartet.
        assertEquals(2, Streckeneditor.neu(linie, GeoPunkt(48.2, 11.50), 0).start)
    }

    @Test
    fun startUndEndeBleibenGeordnet() {
        var e = Streckeneditor.neu(linie, null, 0)
        e = Streckeneditor.mitEnde(e, 1)
        assertEquals(0, e.start); assertEquals(1, e.ende)
        e = Streckeneditor.mitStart(e, 2)
        assertEquals(2, e.start); assertEquals(3, e.ende)
        e = Streckeneditor.mitEnde(e, 0)
        assertEquals(0, e.start); assertEquals(1, e.ende)
        assertNull(Streckeneditor.fehlt(e))
        assertNotNull(Streckeneditor.fehlt(Streckeneditor.mitEbenen(e, false, false, false)))
    }

    @Test
    fun markierungSchneidetAbschnittAus() {
        val e = Streckeneditor.mitTakt(Streckeneditor.mitStart(Streckeneditor.neu(linie, null, 0), 1), 10)
        val m = Streckeneditor.markierung(e, "lage", 0)
        assertEquals(Form.OepnvLinie, m.typ)
        assertEquals(listOf("B", "C", "D"), m.haltNamen)
        assertEquals(10, m.takt)
        assertEquals("U3 → D", m.titel)
        assertTrue(m.weg.size in 20..21, "weg=${m.weg.size}")
        assertTrue(Streckeneditor.zusammenfassung(e).startsWith("U3 B → D, 3 Halte"))
    }

    @Test
    fun richtungenDerselbenLinie() {
        val t = listOf(LinienTreffer("1", "U3", "subway", "D"), LinienTreffer("2", "U3", "subway", "A"), LinienTreffer("3", "U4", "subway", "X"))
        assertEquals(listOf("1", "2"), Streckeneditor.richtungen(t, t[1]).map { it.id })
    }
}

class EditorLinieWieBisherTest {
    private val linie = de.nglab.sentinel.kern.oepnv.OsmLinie(
        id = "r1", ref = "369", typ = "bus", nach = "Ende",
        halte = (0..4).map { de.nglab.sentinel.kern.oepnv.LinienHalt("H$it", 53.5 + it * 0.01, 10.0) },
    )
    private val ed = de.nglab.sentinel.kern.oepnv.Streckeneditor

    @Test
    fun fahrzeugFaehrtAbAngetipptemHaltBisZumEnde() {
        val f = de.nglab.sentinel.kern.modell.Markierung(layerId = "lage", typ = de.nglab.sentinel.kern.modell.Form.OepnvFahrzeug,
            punkte = listOf(de.nglab.sentinel.kern.modell.GeoPunkt(53.52, 10.0), de.nglab.sentinel.kern.modell.GeoPunkt(53.54, 10.0)), zeit = 1_000_000)
        val neu = ed.mitLinie(f, linie, neu = true)
        kotlin.test.assertEquals(listOf("H2", "H3", "H4"), neu.haltNamen, "Start am Halt nahe dem bisherigen Start, bis zum Endhalt")
        kotlin.test.assertEquals("369 → Ende", neu.titel)
        kotlin.test.assertEquals(2, ed.startIndex(neu, linie))
        kotlin.test.assertEquals(4, ed.endIndex(neu, linie))
        val ab1 = ed.mitStarthalt(neu, linie, 1)
        kotlin.test.assertEquals(listOf("H1", "H2", "H3", "H4"), ab1.haltNamen)
        kotlin.test.assertTrue(ab1.ablauf!! > 1_000_000 + 300_000)
        kotlin.test.assertEquals(listOf("H3", "H4"), ed.mitStarthalt(neu, linie, 4).haltNamen, "Endhalt als Start: letzter Abschnitt")
    }

    @Test
    fun linieImmerGanz() {
        val l = de.nglab.sentinel.kern.modell.Markierung(layerId = "lage", typ = de.nglab.sentinel.kern.modell.Form.OepnvLinie, titel = "Meine",
            punkte = listOf(de.nglab.sentinel.kern.modell.GeoPunkt(53.52, 10.0)))
        val neu = ed.mitLinie(l, linie, neu = true)
        kotlin.test.assertEquals(5, neu.haltNamen.size)
        kotlin.test.assertEquals("Meine", neu.titel)
    }
}

class TaktfahrzeugTest {
    @Test
    fun taktfahrzeugWirdEigenesFahrzeug() {
        val linie = de.nglab.sentinel.kern.modell.Markierung(layerId = "lage", typ = de.nglab.sentinel.kern.modell.Form.OepnvLinie,
            punkte = listOf(de.nglab.sentinel.kern.modell.GeoPunkt(53.5, 10.0), de.nglab.sentinel.kern.modell.GeoPunkt(53.52, 10.0)),
            linie = de.nglab.sentinel.kern.modell.Linienverweis(id = "r1", ref = "369", typ = "bus", richtung = "Ende"),
            haltNamen = listOf("A", "B"), takt = 10, zeit = 0)
        val stand = de.nglab.sentinel.kern.lage.LageStand(markierungen = mapOf("l" to de.nglab.sentinel.kern.modell.Versioniert("l", data = linie)))
        val ed = de.nglab.sentinel.kern.karte.Markierungseditor
        val t = ed.taktfahrzeug(stand, "l@600000")!!
        kotlin.test.assertEquals("369 Richtung Ende", t.titel)
        kotlin.test.assertTrue(t.hinweis.startsWith("Im Takt geschätzt, Abfahrt am ersten Halt "))
        val f = ed.fahrzeugAusTakt(stand, t)!!
        kotlin.test.assertEquals(de.nglab.sentinel.kern.modell.Form.OepnvFahrzeug, f.typ)
        kotlin.test.assertEquals(600_000L, f.zeit)
        kotlin.test.assertEquals("369 → Ende", f.titel)
        kotlin.test.assertTrue(f.ablauf!! > 600_000 + 300_000)
        kotlin.test.assertNull(ed.taktfahrzeug(stand, "x@1"))
        kotlin.test.assertNull(ed.taktfahrzeug(stand, "l"))
    }
}
