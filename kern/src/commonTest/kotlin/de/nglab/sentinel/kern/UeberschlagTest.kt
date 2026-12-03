package de.nglab.sentinel.kern

import de.nglab.sentinel.kern.karte.KartenObjekt
import de.nglab.sentinel.kern.karte.Objektart
import de.nglab.sentinel.kern.lage.Lage
import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.lage.Sender
import de.nglab.sentinel.kern.modell.Einsatzzustand
import de.nglab.sentinel.kern.modell.UeberschlagHalt
import de.nglab.sentinel.kern.modell.UeberschlagKurs
import de.nglab.sentinel.kern.navi.Naviziel
import de.nglab.sentinel.kern.navi.Navizielaufloesung
import de.nglab.sentinel.kern.navi.Ueberschlag
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class UeberschlagTest {
    private val ziel = Naviziel.Objekt(KartenObjekt(Objektart.Ziel, "z1"))

    @Test
    fun kursJeZielart() {
        assertEquals(UeberschlagKurs("target", "z1"), Ueberschlag.kurs(Naviziel.Ueberschlagend(ziel)))
        assertEquals(UeberschlagKurs("a"), Ueberschlag.kurs(Naviziel.Ueberschlagend(Naviziel.APosition)))
        assertNull(Ueberschlag.kurs(Naviziel.Ueberschlagend(Naviziel.Objekt(KartenObjekt(Objektart.Fahrzeug, "f")))))
    }

    @Test
    fun beitretenUndAustreten() {
        val gesendet = mutableListOf<String>()
        val lage = Lage(Sender { gesendet += it; true })
        assertTrue(Ueberschlag.abgleichen(lage, null, Naviziel.Ueberschlagend(ziel)))
        assertTrue(gesendet.last().contains("ueberschlagen.beitreten") && gesendet.last().contains("\"target\""))
        // Gleiches Ziel, gleicher Modus: nichts senden
        assertFalse(Ueberschlag.abgleichen(lage, Naviziel.Ueberschlagend(ziel), Naviziel.Ueberschlagend(ziel)))
        assertTrue(Ueberschlag.abgleichen(lage, Naviziel.Ueberschlagend(ziel), ziel))
        assertTrue(gesendet.last().contains("ueberschlagen.verlassen"))
        assertFalse(Ueberschlag.abgleichen(lage, ziel, null))
    }

    @Test
    fun zugewiesenerHaltIstDasZiel() {
        val halt = UeberschlagHalt("Rathaus", 53.6, 10.0)
        val stand = LageStand(
            ichId = "ich",
            einsatz = Einsatzzustand(ueberschlagen = Einsatzzustand.Ueberschlagen(teilnehmer = listOf("ich", "du"), zuweisungen = mapOf("ich" to halt))),
        )
        val ort = Navizielaufloesung.aufloesen(Naviziel.Ueberschlagend(ziel), stand, 0)
        assertEquals(halt.punkt, ort?.punkt)
        assertEquals("Überschlagend zu zweit, Ihr Halt: Rathaus", Ueberschlag.hinweis(stand))
        assertNull(Ueberschlag.hinweis(LageStand(ichId = "x")))
    }
}
