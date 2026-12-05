package de.nglab.sentinel.kern

import de.nglab.sentinel.kern.lage.Beziehungen
import de.nglab.sentinel.kern.lage.Bindungsziel
import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.lage.Zieleditor
import de.nglab.sentinel.kern.modell.Beziehung
import de.nglab.sentinel.kern.modell.BindungsArt
import de.nglab.sentinel.kern.modell.Versioniert
import de.nglab.sentinel.kern.modell.ZeitPunkt
import de.nglab.sentinel.kern.modell.Ziel
import de.nglab.sentinel.kern.modell.Zielart
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull

class ZielansichtTest {
    @Test
    fun geburtsdatumWirdGeprueftUndUmgewandelt() {
        assertEquals("1990-05-03", Zieleditor.datumSpeichern("3.5.1990"))
        assertNull(Zieleditor.datumSpeichern("31.02.1990"))
        assertEquals("03.05.1990", Zieleditor.datumAnzeigen("1990-05-03"))
        assertEquals(36, Zieleditor.alter("1990-05-03", 2026, 5, 3))
        assertEquals(35, Zieleditor.alter("1990-05-03", 2026, 5, 2))
        val z = Zieleditor.setzen(Ziel(), "geburtsdatum", "40.1.2000")
        assertNotNull(Zieleditor.fehlt(z))
        assertEquals("2000-01-04", Zieleditor.fertig(Zieleditor.setzen(Ziel(), "geburtsdatum", "4.1.2000")).geburtsdatum)
    }

    @Test
    fun einsteigenUndAussteigenAmOrtDesFahrzeugs() {
        val stand = LageStand(
            ziele = mapOf(
                "p" to Versioniert("p", data = Ziel(art = Zielart.Person, standort = ZeitPunkt(53.0, 10.0, 0))),
                "f" to Versioniert("f", data = Ziel(art = Zielart.Fahrzeug, kennzeichen = "HH X 1", standort = ZeitPunkt(54.0, 11.0, 0))),
            ),
        )
        val e = Zieleditor.einstiegsKandidaten(stand, "p", BindungsArt.Fahrzeug, null, 0)
        assertEquals(listOf("HH X 1"), e.map { it.titel })
        assertEquals("HH X 1", e[0].untertitel)
        assertNotNull(e[0].meter)
        val ziele = Zieleditor.bindungsziele(stand, "p")
        assertEquals(listOf(BindungsArt.Fuss, BindungsArt.Fahrzeug), ziele.map { it.art })
        val drin = Zieleditor.binden(stand, "p", ziele[1], 5)!!
        assertEquals("f", drin.bindung?.zielId)
        val neu = stand.copy(ziele = stand.ziele + ("p" to Versioniert("p", data = drin)))
        val raus = Zieleditor.binden(neu, "p", Bindungsziel(BindungsArt.Fuss, null, ""), 9)!!
        assertNull(raus.bindung)
        assertEquals(54.0, raus.standort?.lat)
    }

    @Test
    fun beziehungenWieBisher() {
        val stand = LageStand(
            ziele = mapOf(
                "p" to Versioniert("p", data = Ziel(art = Zielart.Person, vorname = "Max", nachname = "Muster")),
                "f" to Versioniert("f", data = Ziel(art = Zielart.Fahrzeug, kennzeichen = "HH X 1")),
                "o" to Versioniert("o", data = Ziel(art = Zielart.Objekt, bezeichnung = "Lager", anschrift = "Hafenweg 2")),
            ),
        )
        val f = stand.ziele["f"]!!.data
        assertEquals("Verbunden · Zielfahrzeug", Beziehungen.details(Beziehung("p", "f"), f))
        assertEquals("Halter · Zielfahrzeug", Beziehungen.details(Beziehung("p", "f", bezeichnung = "Halter"), f))
        assertEquals(listOf("Zielfahrzeuge", "Zielobjekte"), Beziehungen.auswahl(stand, "p", "").map { it.titel })
        assertEquals(listOf("o"), Beziehungen.auswahl(stand, "p", "hafen").flatMap { a -> a.ziele.map { it.id } })
        val neu = Beziehungen.sichern(Beziehungen.mitBezeichnung(Beziehungen.leer("p"), " Fahrer "), "p", "f", neu = true, ich = "k")
        assertEquals(Triple("p", "f", "Fahrer"), Triple(neu.von, neu.nach, neu.bezeichnung))
        val alt = Beziehungen.sichern(Beziehung("f", "p", "Halter"), "p", "f", neu = false, ich = "k")
        assertEquals("f", alt.von)
        assertEquals(true, Zieleditor.leer(Ziel(art = Zielart.Fahrzeug)))
        val alt2 = Ziel(art = Zielart.Fahrzeug, kennzeichen = "HH X 1", vorname = "Max", anschrift = "Weg 1")
        assertEquals(listOf("Person" to "Max", "Anschrift" to "Weg 1"), Zieleditor.fruehereAngaben(alt2))
        assertEquals(emptyList(), Zieleditor.fruehereAngaben(Zieleditor.ohneFruehereAngaben(alt2)))
        assertEquals("HH X 1", Zieleditor.ohneFruehereAngaben(alt2).kennzeichen)
        assertEquals(listOf("bezeichnung", "kennzeichen", "hinweise"), Zieleditor.felder(Zielart.Fahrzeug).map { it.schluessel })
        assertEquals(false, Zieleditor.leer(Ziel(art = Zielart.Fahrzeug, kennzeichen = "HH X 1")))
        assertEquals("Neu: Zielobjekt", Zieleditor.editorTitel(Zielart.Objekt, neu = true))
        assertEquals("Zielperson bearbeiten", Zieleditor.editorTitel(Zielart.Person, neu = false))
    }
}

class AnhaengeTest {
    @Test
    fun erstesBildWirdTitelfotoUndRueckt() {
        val a = de.nglab.sentinel.kern.lage.Anhaenge.aus(de.nglab.sentinel.kern.netz.HochgeladeneDatei("a", "image/jpeg", 10), "a.jpg")
        val b = de.nglab.sentinel.kern.lage.Anhaenge.aus(de.nglab.sentinel.kern.netz.HochgeladeneDatei("b", "image/jpeg", 10), "b.jpg")
        var z = de.nglab.sentinel.kern.lage.Anhaenge.hinzufuegen(Ziel(), a)
        z = de.nglab.sentinel.kern.lage.Anhaenge.hinzufuegen(z, b)
        assertEquals("a", z.fotoBlob)
        z = de.nglab.sentinel.kern.lage.Anhaenge.entfernen(z, "a")
        assertEquals("b", z.fotoBlob)
        assertEquals(1, z.anhaenge.size)
    }
}

class AnhaengeWieBisherTest {
    private fun d(id: String, mime: String = "image/jpeg") =
        de.nglab.sentinel.kern.lage.Anhaenge.aus(de.nglab.sentinel.kern.netz.HochgeladeneDatei(id, mime, 10), "$id.x")

    @kotlin.test.Test
    fun titelbildVornUndErsetzen() {
        val A = de.nglab.sentinel.kern.lage.Anhaenge
        var z = A.hinzufuegen(Ziel(), d("a"))
        z = A.hinzufuegen(z, d("b"))
        z = A.hinzufuegen(z, d("c", "application/pdf"))
        z = A.alsTitelfoto(z, "b")
        kotlin.test.assertEquals(listOf("b", "a", "c"), A.geordnet(z.anhaenge, z.fotoBlob).map { it.blobId })
        z = A.ersetzen(z, "b", d("n"))
        kotlin.test.assertEquals("n", z.fotoBlob)
        kotlin.test.assertEquals(listOf("a", "n", "c"), z.anhaenge.map { it.blobId })
        kotlin.test.assertEquals("Fotos und Dateien (3)", A.ueberschrift(3))
        kotlin.test.assertEquals("Fotos und Dateien", A.ueberschrift(0))
        kotlin.test.assertEquals("c.x", A.beschriftung(z.anhaenge[2]))
        kotlin.test.assertEquals("Foto", A.beschriftung(z.anhaenge[0]))
    }
}
