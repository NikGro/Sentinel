package de.nglab.sentinel.kern.lage

import de.nglab.sentinel.kern.karte.KartenObjekt
import de.nglab.sentinel.kern.karte.Objektart
import de.nglab.sentinel.kern.modell.GeoPunkt

/** Wie eine Meldung erscheint: Banner in der App; dringend zusätzlich als Systemmitteilung mit Ton bzw. Vibration. */
enum class Dringlichkeit { Hinweis, Wichtig, Alarm }

/** Meldung für Banner und Systemmitteilung, gleich auf allen Plattformen. */
data class Meldung(
    val titel: String,
    val text: String,
    val dringlichkeit: Dringlichkeit,
    /** Antippen zeigt dieses Objekt bzw. diesen Ort. */
    val objekt: KartenObjekt? = null,
    val ort: GeoPunkt? = null,
    /** Gleiche Kennung ersetzt eine frühere Systemmitteilung (z. B. Notruf beendet ersetzt Notruf). */
    val kennung: String,
) {
    val systemmitteilung: Boolean get() = dringlichkeit != Dringlichkeit.Hinweis
}

object Meldungen {
    /** Meldung zu einem Ereignis; `null`, wenn keine angezeigt wird (eigene Aktionen, Positionen). */
    fun aus(e: LageEreignis, stand: LageStand): Meldung? = when (e) {
        // Texte wie in der bisherigen App.
        is LageEreignis.NotrufBegonnen -> if (e.eigen) Meldung("Notruf ausgelöst", "Alle Kräfte werden mit Sonderrechten zu Ihnen geführt.", Dringlichkeit.Alarm, kennung = "sos")
        else Meldung("SOS: ${stand.name(e.fahnderId)}", "Navigation mit Sonderrechten wurde gestartet.", Dringlichkeit.Alarm,
            objekt = KartenObjekt(Objektart.Kraft, e.fahnderId), ort = stand.positionen[e.fahnderId]?.punkt, kennung = "sos")
        is LageEreignis.NotrufBeendet -> Meldung("Notruf beendet",
            if (e.fahnderId == stand.ichId) "Ihr Notruf ist beendet." else "Notruf von ${stand.name(e.fahnderId)} ist beendet.", Dringlichkeit.Hinweis, kennung = "sos")
        is LageEreignis.AUebernommen -> if (e.eigen) Meldung("Sie haben die A", "", Dringlichkeit.Hinweis, kennung = "a")
        else Meldung("A übernommen", "${stand.name(e.fahnderId)} hat die A-Position.", Dringlichkeit.Wichtig, objekt = KartenObjekt(Objektart.Kraft, e.fahnderId), kennung = "a")
        is LageEreignis.AFrei -> if (e.vorherId == stand.ichId) Meldung("A abgegeben", "", Dringlichkeit.Hinweis, kennung = "a")
        else Meldung("A ist frei", "${stand.name(e.vorherId)} hat die A-Position abgegeben.", Dringlichkeit.Wichtig, kennung = "a")
        is LageEreignis.Geofence -> {
            val a = e.alarm
            val bereich = if (a.titel.isBlank()) "den Bereich" else "„${a.titel}“"
            Meldung("Geofence: ${a.zielName}", "${a.zielName} hat $bereich ${if (a.art == "betreten") "betreten" else "verlassen"}.", Dringlichkeit.Alarm,
                objekt = KartenObjekt(Objektart.Ziel, a.zielId), ort = GeoPunkt(a.lat, a.lon), kennung = "geofence:${a.annotationId}:${a.zielId}")
        }
        is LageEreignis.Instanzhinweis -> e.hinweis.let { h ->
            if (h.art == "sos") Meldung("SOS in ${h.name}", "${h.spitzname} hat einen Notruf ausgelöst.", Dringlichkeit.Alarm, kennung = "instanz:${h.instanz}")
            else Meldung("A in ${h.name}", "${h.spitzname} hat die A-Position.", Dringlichkeit.Wichtig, kennung = "instanz:${h.instanz}")
        }
        is LageEreignis.Fehler -> Meldung("Hinweis", e.meldung, Dringlichkeit.Hinweis, kennung = "fehler")
        is LageEreignis.NeueNachricht, is LageEreignis.Position -> null
    }

    /** Instanz, die „Öffnen“ im Banner wechselt (Hinweis aus einer anderen Instanz), sonst `null`. */
    fun instanz(m: Meldung): String? = m.kennung.removePrefix("instanz:").takeIf { m.kennung.startsWith("instanz:") }

    /** Wie lange das Banner stehen bleibt, wie bisher (Antippen oder nach oben Wischen schließt es früher). */
    fun anzeigedauerMs(m: Meldung): Long? = when (m.dringlichkeit) {
        Dringlichkeit.Hinweis -> 3_500
        Dringlichkeit.Wichtig -> 6_000
        Dringlichkeit.Alarm -> 12_000
    }
}
