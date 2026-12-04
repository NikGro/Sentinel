package de.nglab.sentinel.kern

import de.nglab.sentinel.kern.karte.Formen
import de.nglab.sentinel.kern.karte.Markierungseditor
import de.nglab.sentinel.kern.modell.Form
import de.nglab.sentinel.kern.modell.GeoPunkt
import kotlin.test.Test
import kotlin.test.assertEquals

class SichtungTest {
    private val jetzt = 1_800_000_000_000L
    private val raum = Formen.entwurf(Form.Fahndungsraum, listOf(GeoPunkt(53.55, 9.99)), "l1", jetzt)

    @Test
    fun schnellwahlSetztZeitInDerVergangenheit() {
        assertEquals(jetzt - 15 * 60_000L, Markierungseditor.sichtungVor(raum, 15, jetzt).zeit)
        assertEquals(jetzt, Markierungseditor.mitSichtung(raum, jetzt + 60_000L, jetzt).zeit)
        assertEquals(listOf("Jetzt", "vor 5"), Markierungseditor.sichtungMinuten.take(2).map(Markierungseditor::sichtungTitel))
    }

    @Test
    fun haltestellenAmOrtDerSichtung() {
        val h = Markierungseditor.haltestellenZu(raum, 1000.0)
        assertEquals(Form.Haltestellen, h.typ)
        assertEquals(raum.punkte.first(), h.punkte.first())
        assertEquals(1000.0, h.radius)
    }
}
