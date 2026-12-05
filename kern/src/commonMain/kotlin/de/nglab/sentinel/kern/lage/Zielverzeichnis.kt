package de.nglab.sentinel.kern.lage

import de.nglab.sentinel.kern.modell.BindungsArt
import de.nglab.sentinel.kern.modell.Versioniert
import de.nglab.sentinel.kern.modell.Ziel
import de.nglab.sentinel.kern.modell.Zielart
import de.nglab.sentinel.kern.modell.Zielgruppe

/** Ein Abschnitt der Zielliste: eine Gruppe (oder „Ohne Gruppe“) mit ihren Zielen. */
data class Zielabschnitt(
    val gruppeId: String?,
    val titel: String,
    val farbe: String?,
    val ziele: List<Versioniert<Ziel>>,
    /** Ohne Gruppen: Abschnitt einer Zielart (wie in der früheren App), sonst `null`. */
    val art: Zielart? = null,
    /** Hinweis, wenn der Abschnitt leer ist. */
    val leer: String = "Keine Ziele in dieser Gruppe.",
)

/**
 * Zielliste für alle Plattformen: Suche, Abschnitte nach Gruppen, Insassen, Auswahlmodus und Gruppen. Die Oberfläche
 * zeigt `abschnitte(stand, suche)` in dieser Reihenfolge.
 */
object Zielverzeichnis {
    /** Trifft ein Ziel den Suchtext (Name, Bezeichnung, Kennzeichen, Anschrift, Notizen)? Leerer Text trifft alles. */
    fun trifft(z: Ziel, suche: String): Boolean {
        val worte = Sortierung.text(suche).split(' ').filter { it.isNotBlank() }
        if (worte.isEmpty()) return true
        val text = Sortierung.text(listOf(z.anzeigename, z.vorname, z.nachname, z.bezeichnung, z.kennzeichen.replace(" ", "").replace("-", ""), z.kennzeichen, z.anschrift, z.hinweise).joinToString(" "))
        return worte.all { it in text }
    }

    /** Ohne Gruppen wie in der früheren App nach Art: Zielfahrzeuge, Zielpersonen, Zielobjekte. */
    /** Plus im Ziele-Tab und auf der Gruppenseite wie bisher: Zielfahrzeug, Zielperson, Zielobjekt. */
    val anlegenArten: List<Zielart> = listOf(Zielart.Fahrzeug, Zielart.Person, Zielart.Objekt)

    val arten: List<Triple<Zielart, String, String>> = listOf(
        Triple(Zielart.Fahrzeug, "Zielfahrzeuge", "Keine Zielfahrzeuge."),
        Triple(Zielart.Person, "Zielpersonen", "Keine Zielpersonen."),
        Triple(Zielart.Objekt, "Zielobjekte", "Keine Zielobjekte."),
    )

    fun abschnitte(stand: LageStand, suche: String = ""): List<Zielabschnitt> {
        val ziele = stand.zieleSortiert.filter { trifft(it.data, suche) }
        if (stand.zielgruppen.isEmpty()) {
            return arten.mapNotNull { (art, titel, leer) ->
                val drin = ziele.filter { it.data.art == art }
                if (drin.isEmpty() && suche.isNotBlank()) null else Zielabschnitt(null, titel, null, drin, art, leer)
            }
        }
        val liste = ArrayList<Zielabschnitt>()
        for (g in stand.zielgruppenSortiert) {
            val drin = ziele.filter { it.data.gruppeId == g.id }
            // Leere Gruppen nur ohne Suche (damit man sie sieht und bearbeiten kann)
            if (drin.isNotEmpty() || suche.isBlank()) liste += Zielabschnitt(g.id, g.data.name, g.data.farbe, drin)
        }
        val ohne = ziele.filter { it.data.gruppeId == null || stand.zielgruppen[it.data.gruppeId] == null }
        if (ohne.isNotEmpty()) liste += Zielabschnitt(null, if (stand.zielgruppen.isEmpty()) "Ziele" else "Ohne Gruppe", null, ohne)
        return liste
    }

    /** Gruppen oben wie bisher (eine Zeile je Gruppe, öffnet die Gruppe), nach Name gefiltert. */
    fun gruppen(stand: LageStand, suche: String = ""): List<Versioniert<Zielgruppe>> {
        val q = Sortierung.text(suche).trim()
        return stand.zielgruppenSortiert.filter { q.isEmpty() || q in Sortierung.text(it.data.name) }
    }

    /** Ist das Ziel in einer (noch bestehenden) Gruppe? */
    fun istGruppiert(stand: LageStand, z: Versioniert<Ziel>): Boolean = z.data.gruppeId?.let { stand.zielgruppen[it] != null } ?: false

    /**
     * Abschnitte nach Art wie bisher (Zielfahrzeuge, Zielpersonen, Zielobjekte): in der Hauptansicht die Ziele ohne
     * Gruppe (alle drei Abschnitte, auch leer), in einer Gruppe nur die belegten.
     */
    fun artAbschnitte(stand: LageStand, gruppeId: String?, suche: String = ""): List<Zielabschnitt> {
        val ziele = stand.zieleSortiert.filter {
            trifft(it.data, suche) && if (gruppeId == null) !istGruppiert(stand, it) else it.data.gruppeId == gruppeId
        }
        return arten.mapNotNull { (art, titel, leer) ->
            val drin = ziele.filter { it.data.art == art }
            if (gruppeId != null && drin.isEmpty()) null
            else Zielabschnitt(gruppeId, titel, null, drin, art, if (suche.isBlank()) leer else "Kein Treffer.")
        }
    }

    /** Ziele der Ansicht (für „Alle auswählen“). */
    fun sichtbare(stand: LageStand, gruppeId: String?): List<String> = artAbschnitte(stand, gruppeId).flatMap { a -> a.ziele.map { it.id } }

    fun anzahlText(stand: LageStand, gruppeId: String): String {
        val n = stand.ziele.values.count { it.data.gruppeId == gruppeId }
        return if (n == 1) "1 Ziel" else "$n Ziele"
    }

    fun auswahlText(n: Int): String = if (n == 1) "1 Ziel ausgewählt" else "$n Ziele ausgewählt"

    const val GRUPPE_LEER = "Noch leer. In der Hauptansicht Ziele gedrückt halten, auswählen und über „…“ zur Gruppe hinzufügen."
    const val GRUPPE_KARTE = "Blendet alle Ziele der Gruppe aus und ein; die Schalter der einzelnen Ziele bleiben, wie sie sind."
    const val AUFLOESEN_TEXT = "Die Ziele bleiben erhalten und stehen wieder in der Hauptansicht."

    /** Zweite Zeile in der Liste: Alter einer Person, Kennzeichen eines Fahrzeugs, sonst die Anschrift. */
    fun unterzeile(z: Ziel, jahr: Int, monat: Int, tag: Int): String = when (z.art) {
        Zielart.Person -> Zieleditor.alter(z.geburtsdatum, jahr, monat, tag)?.let { "$it Jahre" } ?: z.anschrift
        Zielart.Fahrzeug -> z.kennzeichen.ifBlank { z.fahrzeugBeschreibung }
        Zielart.Objekt -> ""
    }

    /** Personen, die in diesem Zielfahrzeug bzw. Zielobjekt sind. */
    fun insassen(stand: LageStand, zielId: String): List<Versioniert<Ziel>> = stand.zieleSortiert.filter {
        val b = it.data.bindung
        b != null && b.zielId == zielId && (b.art == BindungsArt.Fahrzeug || b.art == BindungsArt.Objekt)
    }

    /** Änderungen, um mehrere Ziele einer Gruppe zuzuordnen (`null` = aus der Gruppe nehmen). Unveränderte fallen weg. */
    fun zuordnen(stand: LageStand, ids: List<String>, gruppeId: String?): List<Pair<String, Ziel>> =
        ids.mapNotNull { id -> stand.ziele[id]?.takeIf { it.data.gruppeId != gruppeId }?.let { id to it.data.copy(gruppeId = gruppeId) } }

    /** Alle Ziele, die beim Löschen einer Gruppe aus ihr herausfallen. */
    fun gruppeLoesen(stand: LageStand, gruppeId: String): List<Pair<String, Ziel>> =
        zuordnen(stand, stand.ziele.values.filter { it.data.gruppeId == gruppeId }.map { it.id }, null)
}

/** Gruppen anlegen und bearbeiten: Name und Farbe. */
object Zielgruppen {
    val farben: List<String> = listOf("#0A84FF", "#30D158", "#FF9F0A", "#FF453A", "#BF5AF2", "#64D2FF", "#FFD60A", "#8E8E93")

    fun neu(name: String, farbe: String = farben.first()): Zielgruppe = Zielgruppe(name = name.trim().take(60), farbe = farbe)

    fun aendern(g: Zielgruppe, name: String, farbe: String): Zielgruppe = g.copy(name = name.trim().take(60), farbe = farbe)

    /** Symbole zur Auswahl für Gruppen (wie bisher). */
    val symbole: List<String> = listOf(
        "folder.fill", "briefcase.fill", "person.3.fill", "car.2.fill", "house.fill", "building.2.fill",
        "star.fill", "flag.fill", "exclamationmark.triangle.fill", "eye.fill", "magnifyingglass", "shield.fill",
        "bolt.fill", "leaf.fill", "tag.fill", "mappin.and.ellipse",
    )

    fun mit(g: Zielgruppe, name: String, farbe: String, symbol: String): Zielgruppe =
        g.copy(name = name.trim().take(60), farbe = farbe, symbol = symbol.ifBlank { "folder.fill" })

    fun gueltig(name: String): Boolean = name.isNotBlank()

    /** Nächste noch nicht benutzte Farbe als Vorschlag. */
    fun vorschlag(stand: LageStand): String {
        val benutzt = stand.zielgruppen.values.map { it.data.farbe }.toSet()
        return farben.firstOrNull { it !in benutzt } ?: farben.first()
    }
}
