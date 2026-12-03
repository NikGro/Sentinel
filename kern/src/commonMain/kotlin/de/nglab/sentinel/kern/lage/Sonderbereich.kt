package de.nglab.sentinel.kern.lage

import de.nglab.sentinel.kern.karte.KartenObjekt
import de.nglab.sentinel.kern.karte.Objektart
import de.nglab.sentinel.kern.modell.Ebene
import de.nglab.sentinel.kern.modell.Instanz
import de.nglab.sentinel.kern.modell.Markierung

/** Wo die Karte gerade bearbeitet wird: laufende Lage, dauerhafte Orte oder ein Paket in Vorbereitung. */
enum class Bereich { Lage, DauerhafteOrte, Paket }

/**
 * Sonderbereiche, gemeinsam für alle Plattformen. In „Dauerhafte Orte bearbeiten“ landet alles Neue auf der Ebene der
 * dauerhaften Orte und nur dort darf man sie ändern; sonst sind sie gesperrt. In einem Paket wird nur vorbereitet.
 * In beiden Sonderbereichen gibt es keinen Einsatzbetrieb (A, Notruf, Navigation, Fortbewegung). Eine gelbe Leiste
 * mit „Fertig“ zeigt den Bereich an.
 */
object Sonderbereich {
    fun aktuell(stand: LageStand, dauerhaftOffen: Boolean): Bereich = when {
        stand.istPaketbereich -> Bereich.Paket
        dauerhaftOffen -> Bereich.DauerhafteOrte
        else -> Bereich.Lage
    }

    /** Text der Leiste; `null` in der laufenden Lage. */
    fun leiste(stand: LageStand, b: Bereich): String? = when (b) {
        Bereich.Lage -> null
        Bereich.DauerhafteOrte -> "Dauerhafte Orte bearbeiten"
        Bereich.Paket -> "Paket „${stand.aktuelleInstanz?.data?.name ?: "Paket"}“ vorbereiten"
    }

    fun hinweis(b: Bereich): String? = when (b) {
        Bereich.Lage -> null
        Bereich.DauerhafteOrte -> "Neue Markierungen gelten in allen Einsätzen."
        Bereich.Paket -> "Wird erst beim Übernehmen in einen Einsatz sichtbar."
    }

    /** Einsatzbetrieb (A, Notruf, Navigation, Fortbewegung) nur in der laufenden Lage. */
    fun einsatzbetrieb(b: Bereich): Boolean = b == Bereich.Lage

    /** Ebene für neue Markierungen. */
    fun zielEbene(stand: LageStand, b: Bereich): String = when (b) {
        Bereich.DauerhafteOrte -> stand.ebenen.values.firstOrNull { it.data.art == Ebene.DAUERHAFT }?.id ?: Ebene.DAUERHAFT
        else -> Ebene.LAGE
    }

    fun istDauerhaft(stand: LageStand, m: Markierung): Boolean =
        m.layerId == Ebene.DAUERHAFT || stand.ebenen[m.layerId]?.data?.art == Ebene.DAUERHAFT

    /** Dauerhafte Orte sind außerhalb ihres Bereichs gesperrt (nicht bearbeiten, nicht verschieben). */
    fun gesperrt(stand: LageStand, m: Markierung, b: Bereich): Boolean = istDauerhaft(stand, m) && b != Bereich.DauerhafteOrte

    /** Aktionen der Kurzübersicht im Bereich: gesperrte Orte ohne Bearbeiten und Verschieben, ohne Einsatzbetrieb kein Hinführen. */
    fun aktionen(stand: LageStand, objekt: KartenObjekt, info: Kurzinfo, b: Bereich): List<Kurzaktion> = info.aktionen.filter { a ->
        val m = if (objekt.art == Objektart.Markierung || objekt.art == Objektart.Spur) stand.markierungen[objekt.id]?.data else null
        when (a) {
            Kurzaktion.Bearbeiten, Kurzaktion.Verschieben -> m == null || !gesperrt(stand, m, b)
            Kurzaktion.Hinfuehren -> einsatzbetrieb(b)
            else -> true
        }
    }

    /** Wohin „Fertig“ im Paket zurückführt: die zuvor geöffnete Instanz, sonst die Hauptinstanz bzw. die erste eigene. */
    fun zurueck(stand: LageStand, vorher: String?): String =
        vorher?.takeIf { v -> stand.instanzen[v]?.data?.istPaket == false } ?: stand.eigeneInstanzen.firstOrNull()?.id ?: Instanz.HAUPT

    const val GESPERRT_TEXT = "Gehört zu den dauerhaften Orten und ist gesperrt. Ändern unter „Dauerhafte Orte bearbeiten“."
}
