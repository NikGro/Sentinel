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
