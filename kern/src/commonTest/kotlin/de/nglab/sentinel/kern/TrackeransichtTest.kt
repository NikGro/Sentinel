package de.nglab.sentinel.kern

import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.modell.Fahrzeug
import de.nglab.sentinel.kern.modell.Position
import de.nglab.sentinel.kern.modell.Tracker
import de.nglab.sentinel.kern.modell.Versioniert
import de.nglab.sentinel.kern.tracker.TrackerZustand
import de.nglab.sentinel.kern.tracker.Trackeransicht
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class TrackeransichtTest {
    private val sino = Tracker("ST 3", "sinotrack", "9171234567")
    private val paj = Tracker("PAJ 1", "paj", "12345")

    @Test
    fun eigenerBefehlNurMitKennungUndRaute() {
        assertTrue(Trackeransicht.eigenerBefehlGueltig(sino, "*HQ,9171234567,S71,22,10#"))
        assertFalse(Trackeransicht.eigenerBefehlGueltig(sino, "*HQ,111,S71,22,10#"))
        assertFalse(Trackeransicht.eigenerBefehlGueltig(sino, "*HQ,9171234567,S71"))
    }

    @Test
    fun zeilenNachGemeldetem() {
        val z = TrackerZustand(zuletzt = 1_000_000, verbunden = false, akku = 15, spannung = 3.71, gps = true)
        val zeilen = Trackeransicht.zeilen(sino, z, 1_000_000 + 10_000)
        assertEquals(listOf("Verbindung", "Letzter Kontakt", "GPS", "Akku"), zeilen.map { it.titel })
        assertEquals("15 % (3,7 V)", zeilen.first { it.titel == "Akku" }.wert)
        assertTrue(zeilen.first { it.titel == "Akku" }.warnung)
        assertEquals(listOf("Letzter Kontakt"), Trackeransicht.zeilen(paj, TrackerZustand(), 0).map { it.titel })
    }

    @Test
    fun zuordnungUndKurzstand() {
        val stand = LageStand(
            ichId = "ich",
            tracker = mapOf("t" to Versioniert("t", data = sino)),
            fahrzeuge = mapOf("f" to Versioniert("f", data = Fahrzeug("Adler 1", trackerId = "t"))),
            trackerPositionen = mapOf("t" to Position(53.0, 10.0, 1_000_000)),
        )
        assertEquals(listOf("Fahrzeug Adler 1"), Trackeransicht.zuordnungen(stand, "t").map { "${it.art} ${it.name}" })
        assertTrue(Trackeransicht.aktiv(stand, "t", 1_000_000 + 60_000))
        assertEquals("SinoTrack 9171234567, Fahrzeug Adler 1, Position vor 1 Min.", Trackeransicht.kurzstand(stand, stand.tracker["t"]!!, 1_000_000 + 60_000))
        assertEquals("Neu", Trackeransicht.umbenannt(sino, "  Neu ")?.name)
    }
}

class ZentraleTest {
    @Test
    fun uebernehmenNurNeue() {
        val stand = de.nglab.sentinel.kern.lage.LageStand(
            ichId = "ich",
            tracker = mapOf("t" to Versioniert("t", data = Tracker("A", "paj", "111"))),
        )
        val neu = de.nglab.sentinel.kern.lage.Zentrale.pajNeu(stand, listOf(de.nglab.sentinel.kern.lage.PajGeraet("111", "A"), de.nglab.sentinel.kern.lage.PajGeraet("222", "")))
        assertEquals(listOf("222"), neu.map { it.kennung })
        assertEquals("PAJ 222", de.nglab.sentinel.kern.lage.Zentrale.pajTracker(neu[0]).name)
        val p = de.nglab.sentinel.kern.lage.ArgusProjekt("hh", listOf("2026-12-03"))
        assertEquals(null, de.nglab.sentinel.kern.lage.Zentrale.argusFehlt(p, "2026-12-03", 8, 20))
        assertEquals("„Von“ muss vor „bis“ liegen.", de.nglab.sentinel.kern.lage.Zentrale.argusFehlt(p, "2026-12-03", 21, 20))
        assertEquals("2026-01-05", de.nglab.sentinel.kern.lage.Zentrale.isoDatum(2026, 1, 5))
    }
}
