package de.nglab.sentinel.kern.lage

import de.nglab.sentinel.kern.modell.Fahnder
import de.nglab.sentinel.kern.modell.Fahrzeug
import de.nglab.sentinel.kern.modell.Versioniert

/** Fahrzeugflotte bearbeiten (Funkrufname, Kennzeichen, Bezeichnung, Foto, Tracker), gemeinsam für alle Plattformen. */
object Fahrzeugeditor {
    fun felder(): List<Zielfeld> = listOf(
        Zielfeld("funkrufname", "Funkrufname", "z. B. Adler 21/1"),
        Zielfeld("kennzeichen", "Kennzeichen", grossbuchstaben = true),
        Zielfeld("bezeichnung", "Fahrzeug", "z. B. VW Passat grau"),
    )

    fun wert(v: Fahrzeug, schluessel: String): String = when (schluessel) {
        "funkrufname" -> v.funkrufname
        "kennzeichen" -> v.kennzeichen
        "bezeichnung" -> v.zusatz
        else -> ""
    }

    fun setzen(v: Fahrzeug, schluessel: String, wert: String): Fahrzeug = when (schluessel) {
        "funkrufname" -> v.copy(funkrufname = wert)
        "kennzeichen" -> v.copy(kennzeichen = wert)
        "bezeichnung" -> v.copy(bezeichnung = wert, beschreibung = "")
        else -> v
    }

    fun neu(): Fahrzeug = Fahrzeug(funkrufname = "")

    /** Funkrufname in der üblichen Schreibweise „P 35/24“; `null`, wenn die Eingabe nicht dem Muster entspricht. */
    fun funkrufnameNormal(eingabe: String): String? {
        val m = Regex("^([A-Za-zÄÖÜäöü]{1,3})\\s?(\\d{1,3})/(\\d{1,3})$").matchEntire(eingabe.trim()) ?: return null
        return "${m.groupValues[1].uppercase()} ${m.groupValues[2]}/${m.groupValues[3]}"
    }

    /** Hinweis unter den Angaben wie bisher, wenn der Funkrufname nicht dem üblichen Muster folgt. */
    fun formatHinweis(v: Fahrzeug): String? =
        if (v.funkrufname.isNotEmpty() && funkrufnameNormal(v.funkrufname) == null) "Empfohlen ist das Format „P 35/24“." else null

    /** Beschreibung (frühere getrennte Beschreibung mit übernommen) für das eine Textfeld wie bisher. */
    fun beschreibung(v: Fahrzeug): String = v.zusatz

    fun mitBeschreibung(v: Fahrzeug, text: String): Fahrzeug = v.copy(bezeichnung = text, beschreibung = "")

    fun mitFunkrufname(v: Fahrzeug, text: String): Fahrzeug = v.copy(funkrufname = text)
    fun mitKennzeichen(v: Fahrzeug, text: String): Fahrzeug = v.copy(kennzeichen = text)

    fun fehlt(v: Fahrzeug): String? = if (v.funkrufname.isBlank()) "Funkrufname fehlt" else null

    fun fertig(v: Fahrzeug): Fahrzeug = v.copy(
        funkrufname = (funkrufnameNormal(v.funkrufname) ?: v.funkrufname.trim()).take(40),
        kennzeichen = v.kennzeichen.trim().uppercase().take(20),
        bezeichnung = v.zusatz.trim().take(300),
        beschreibung = "",
    )

    fun mitTracker(v: Fahrzeug, trackerId: String?): Fahrzeug = v.copy(trackerId = trackerId)
    fun mitFoto(v: Fahrzeug, blobId: String?): Fahrzeug = v.copy(fotoBlob = blobId)
    fun mitAufzeichnung(v: Fahrzeug, an: Boolean): Fahrzeug = v.copy(aufzeichnung = an)
}

/** Suche im Kräfte-Tab: Kräfte nach Spitz- und Klarname, Dienststelle; Fahrzeuge nach Funkrufname, Kennzeichen. */
/** Anzeige eines GPS-Trackers wie bisher: „Name (PAJ)“ bzw. „Name (SinoTrack)“. */
object Trackeranzeige {
    fun anbieter(t: de.nglab.sentinel.kern.modell.Tracker): String = if (t.anbieter == "paj") "PAJ" else "SinoTrack"
    fun titel(t: de.nglab.sentinel.kern.modell.Tracker): String = "${t.name} (${anbieter(t)})"
}

object Kraeftesuche {
    private fun worte(suche: String) = Sortierung.text(suche).split(' ').filter { it.isNotBlank() }

    fun kraft(f: Fahnder, suche: String): Boolean {
        val w = worte(suche)
        val text = Sortierung.text("${f.spitzname} ${f.name} ${f.dienststelle}")
        return w.all { it in text }
    }

    fun fahrzeug(v: Fahrzeug, suche: String): Boolean {
        val w = worte(suche)
        val text = Sortierung.text("${v.funkrufname} ${v.kennzeichen} ${v.kennzeichen.replace(" ", "").replace("-", "")} ${v.zusatz}")
        return w.all { it in text }
    }

    fun kraefte(stand: LageStand, suche: String): List<Versioniert<Fahnder>> = Kraefteansicht.alphabetisch(stand).filter { kraft(it.data, suche) }
    fun fahrzeuge(stand: LageStand, suche: String): List<Versioniert<Fahrzeug>> = stand.fahrzeugeSortiert.filter { fahrzeug(it.data, suche) }
}
