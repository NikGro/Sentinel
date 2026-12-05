package de.nglab.sentinel.kern.navi

import de.nglab.sentinel.kern.karte.KartenObjekt
import de.nglab.sentinel.kern.karte.Objektart
import de.nglab.sentinel.kern.lage.Kraefteansicht
import de.nglab.sentinel.kern.lage.LageStand

/** Gesprochenes Ziel wie bisher: „Fahr zum …“ abschneiden, dann zuerst Objekte der Lage, sonst Adresse suchen. */
object Sprachziel {
    private val vorsaetze = listOf(
        "navigiere mich zu", "navigiere mich zur", "navigiere mich zum", "navigiere zu", "navigiere zur", "navigiere zum",
        "navigation zu", "navigation zur", "navigation zum", "bring mich zu", "bring mich zur", "bring mich zum",
        "fahre zu", "fahre zur", "fahre zum", "fahr zu", "fahr zur", "fahr zum", "führe mich zu", "führe mich zur", "führe mich zum",
        "zu", "zur", "zum", "nach",
    )

    /** Ziel ohne einleitende Worte („Fahr zum Hauptbahnhof“ → „Hauptbahnhof“). */
    fun bereinigt(text: String): String {
        var t = text.trim()
        vorsaetze.firstOrNull { t.lowercase().startsWith("$it ") }?.let { t = t.drop(it.length + 1) }
        return t.trim(' ', '.', '!', '?')
    }

    /** Objekt der Lage, zu dem direkt geführt wird (A-Position, Kraft, Fahrzeug, Ziel); sonst `null` (Adresse suchen). */
    fun objekt(text: String, stand: LageStand): Naviziel? {
        val t = bereinigt(text).lowercase()
        if (t.isEmpty()) return null
        if (t.contains("a-position") || t == "a" || t == "die a" || t.startsWith("a position")) {
            if (stand.aHalter != null) return Naviziel.APosition
        }
        stand.aktiveKraefte.firstOrNull { it.id != stand.ichId && it.data.spitzname.isNotBlank() && t.contains(it.data.spitzname.lowercase()) }
            ?.let { return Naviziel.Objekt(KartenObjekt(Objektart.Kraft, it.id)) }
        val ohneLeer = t.replace(" ", "")
        Kraefteansicht.waehlbareFahrzeuge(stand).firstOrNull { it.data.funkrufname.isNotBlank() && ohneLeer.contains(it.data.funkrufname.lowercase().replace(" ", "")) }
            ?.let { return Naviziel.Objekt(KartenObjekt(Objektart.Fahrzeug, it.id)) }
        stand.zieleSortiert.firstOrNull { it.data.anzeigename.isNotBlank() && t.contains(it.data.anzeigename.lowercase()) }
            ?.let { return Naviziel.Objekt(KartenObjekt(Objektart.Ziel, it.id)) }
        return null
    }
}
