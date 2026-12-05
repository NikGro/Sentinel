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

class VerwaltungWieBisherTest {
    @Test
    fun ebenenUndTrackerlisteWieBisher() {
        val stand = de.nglab.sentinel.kern.lage.LageStand(
            ebenen = mapOf(
                "lage" to de.nglab.sentinel.kern.modell.Versioniert("lage", data = de.nglab.sentinel.kern.modell.Ebene("Lage", "lage", "live")),
                "p" to de.nglab.sentinel.kern.modell.Versioniert("p", data = de.nglab.sentinel.kern.modell.Ebene("Paket", "paket", "entwurf")),
            ),
        )
        val e = de.nglab.sentinel.kern.lage.Zentrale.ebenenWieBisher(stand)
        val p = e.first { it.id == "p" }
        kotlin.test.assertEquals("0 Objekte, Entwurf", p.untertitel)
        kotlin.test.assertEquals("shippingbox", p.symbol)
        kotlin.test.assertTrue(p.ladbar && !p.leerbar)
        kotlin.test.assertTrue(!e.first { it.id == "lage" }.ladbar)
        val t = de.nglab.sentinel.kern.modell.Tracker("A", "paj", "123", kontoEmail = "a@b.de")
        kotlin.test.assertEquals("PAJ, 123 · a@b.de", de.nglab.sentinel.kern.tracker.Trackeransicht.untertitel(t))
        val m = de.nglab.sentinel.kern.tracker.Trackeransicht.marken(t.copy(anbieter = "sinotrack"), de.nglab.sentinel.kern.tracker.TrackerZustand(akku = 10, gps = false))
        kotlin.test.assertEquals(listOf("Offline", "10 %", "Kein GPS"), m.map { it.text })
        kotlin.test.assertTrue(de.nglab.sentinel.kern.tracker.Trackeransicht.kannAnlegen("X", "sinotrack", "1234", "", ""))
        kotlin.test.assertTrue(!de.nglab.sentinel.kern.tracker.Trackeransicht.kannAnlegen("X", "paj", "12a", "a@b", "p"))
    }
}

class KartenebenenMerkenTest {
    @Test
    fun auswahlBleibtErhalten() {
        val k = de.nglab.sentinel.kern.karte.Kartenebenen(grundkarte = "satellit", dreiD = false, verkehr = false,
            ausgeblendeteZielarten = setOf(de.nglab.sentinel.kern.modell.Zielart.Objekt), ausgeblendeteEbenen = setOf("p"), oepnvLive = true)
        val zurueck = de.nglab.sentinel.kern.karte.Kartenebenen.ausText(k.alsText())
        kotlin.test.assertEquals(k.copy(oepnvLive = false), zurueck)
        kotlin.test.assertEquals(de.nglab.sentinel.kern.karte.Kartenebenen.standard, de.nglab.sentinel.kern.karte.Kartenebenen.ausText("kaputt"))
    }
}

class SprachzielTest {
    @Test
    fun gesprochenesZielWieBisher() {
        kotlin.test.assertEquals("Hauptbahnhof", de.nglab.sentinel.kern.navi.Sprachziel.bereinigt("Fahr zum Hauptbahnhof."))
        val stand = de.nglab.sentinel.kern.lage.LageStand(
            fahnder = mapOf("b" to de.nglab.sentinel.kern.modell.Versioniert("b", data = de.nglab.sentinel.kern.modell.Fahnder("B", "Bär", "PK"))),
        )
        val z = de.nglab.sentinel.kern.navi.Sprachziel.objekt("Bring mich zu Bär", stand)
        kotlin.test.assertEquals(de.nglab.sentinel.kern.navi.Naviziel.Objekt(de.nglab.sentinel.kern.karte.KartenObjekt(de.nglab.sentinel.kern.karte.Objektart.Kraft, "b")), z)
        kotlin.test.assertNull(de.nglab.sentinel.kern.navi.Sprachziel.objekt("Hauptbahnhof", stand))
    }
}
