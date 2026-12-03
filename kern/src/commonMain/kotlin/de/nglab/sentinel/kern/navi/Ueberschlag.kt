package de.nglab.sentinel.kern.navi

import de.nglab.sentinel.kern.karte.Objektart
import de.nglab.sentinel.kern.lage.Lage
import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.modell.UeberschlagHalt
import de.nglab.sentinel.kern.modell.UeberschlagKurs

/**
 * Überschlagendes Anfahren eines ÖPNV-Fahrzeugs (gleich auf iOS und Android): Wer diesen Modus wählt, tritt beim
 * Server bei; der verteilt die kommenden Halte auf alle Teilnehmer. Beim Wechsel des Modus bzw. am Ende der Führung
 * tritt man wieder aus.
 */
object Ueberschlag {
    /** Welches Fahrzeug angefahren wird, im Format des Servers; `null`, wenn das Ziel dafür nicht taugt. */
    fun kurs(ziel: Naviziel): UeberschlagKurs? = when (val b = ziel.basis) {
        Naviziel.APosition -> UeberschlagKurs("a")
        is Naviziel.Objekt -> when (b.objekt.art) {
            Objektart.Ziel -> UeberschlagKurs("target", b.objekt.id)
            Objektart.Kraft -> UeberschlagKurs("member", b.objekt.id)
            Objektart.Markierung -> UeberschlagKurs("object", b.objekt.id)
            else -> null
        }
        else -> null
    }

    /** Vom Server zugewiesener Halt. */
    fun meinHalt(stand: LageStand): UeberschlagHalt? = stand.ichId?.let { stand.einsatz.ueberschlagen.zuweisungen[it] }

    /**
     * Beitreten bzw. austreten, wenn die Führung von `alt` zu `neu` wechselt (`neu` = `null`: Führung beendet).
     * Liefert, ob ein Kommando gesendet wurde.
     */
    fun abgleichen(lage: Lage, alt: Naviziel?, neu: Naviziel?): Boolean {
        val vorher = alt is Naviziel.Ueberschlagend
        val nachher = neu is Naviziel.Ueberschlagend
        return when {
            nachher && (!vorher || alt?.basis != neu?.basis) -> neu?.let { kurs(it) }?.let { lage.ueberschlagenBeitreten(it) } ?: false
            vorher && !nachher -> lage.ueberschlagenVerlassen()
            else -> false
        }
    }

    /** Kurzer Stand für die Navi-Leiste, z. B. „Überschlagend zu dritt, Ihr Halt: Rathaus“. */
    fun hinweis(stand: LageStand): String? {
        if (!stand.ueberschlagTeilnahme) return null
        val n = stand.einsatz.ueberschlagen.teilnehmer.size
        val wer = when (n) { 1 -> "allein"; 2 -> "zu zweit"; 3 -> "zu dritt"; else -> "zu $n" }
        return "Überschlagend $wer" + (meinHalt(stand)?.let { ", Ihr Halt: ${it.name}" } ?: ", Halt wird zugewiesen")
    }
}
