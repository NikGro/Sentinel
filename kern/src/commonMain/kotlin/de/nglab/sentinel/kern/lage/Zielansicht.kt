package de.nglab.sentinel.kern.lage

import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.modell.Beziehung
import de.nglab.sentinel.kern.modell.BeziehungsStatus
import de.nglab.sentinel.kern.modell.Bindung
import de.nglab.sentinel.kern.modell.BindungsArt
import de.nglab.sentinel.kern.modell.Form
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.modell.Standortquelle
import de.nglab.sentinel.kern.modell.ZeitPunkt
import de.nglab.sentinel.kern.modell.Ziel
import de.nglab.sentinel.kern.modell.Zielart

/** Ein Eingabefeld der Zielansicht. */
data class Zielfeld(
    val schluessel: String,
    val titel: String,
    val hinweis: String = "",
    val mehrzeilig: Boolean = false,
    val grossbuchstaben: Boolean = false,
)

/**
 * Felder, Prüfung und Änderungen eines Ziels, gemeinsam für alle Plattformen. Die Oberfläche zeigt `felder(art)` in
 * dieser Reihenfolge und liest bzw. schreibt über `wert` und `setzen`; so sind Felder und Begriffe überall gleich.
 */
object Zieleditor {
    fun artTitel(art: Zielart): String = when (art) {
        Zielart.Person -> "Zielperson"
        Zielart.Fahrzeug -> "Zielfahrzeug"
        Zielart.Objekt -> "Zielobjekt"
    }

    /** Felder, die die Karte oben in der Zielansicht schon zeigt (dort nicht noch einmal). */
    fun inKurzangaben(schluessel: String): Boolean = schluessel in setOf("vorname", "nachname", "geburtsdatum", "geburtsort", "staatsangehoerigkeit")

    /** Kurzangaben neben dem Bild wie in der früheren App: „4.5.1990, 36 Jahre“, „geb. in Hamburg“, „deutsch“. */
    fun kurzangaben(z: Ziel, jahr: Int, monat: Int, tag: Int): List<String> = when (z.art) {
        Zielart.Person -> listOfNotNull(
            z.geburtsdatum?.let { g -> wert(z, "geburtsdatum") + (alter(g, jahr, monat, tag)?.let { ", $it Jahre" } ?: "") },
            z.geburtsort.takeIf { it.isNotBlank() }?.let { "geb. in $it" },
            z.staatsangehoerigkeit.takeIf { it.isNotBlank() },
        )
        Zielart.Fahrzeug -> listOfNotNull(z.kennzeichen.takeIf { it.isNotBlank() })
        Zielart.Objekt -> listOfNotNull(z.anschrift.takeIf { it.isNotBlank() })
    }

    fun felder(art: Zielart): List<Zielfeld> = when (art) {
        // Wie im bisherigen Editor: Anschrift und genutztes Fahrzeug einer Person stehen nur noch unter „Frühere Angaben“.
        Zielart.Person -> listOf(
            Zielfeld("vorname", "Vorname"),
            Zielfeld("nachname", "Nachname"),
            Zielfeld("geburtsdatum", "Geburtsdatum", "TT.MM.JJJJ"),
            Zielfeld("geburtsort", "Geburtsort"),
            Zielfeld("staatsangehoerigkeit", "Staatsangehörigkeit"),
        )
        Zielart.Fahrzeug -> listOf(
            Zielfeld("bezeichnung", "Fahrzeug", "z. B. BMW 3er dunkelblau"),
            Zielfeld("kennzeichen", "Kennzeichen", grossbuchstaben = true),
        )
        Zielart.Objekt -> listOf(
            Zielfeld("bezeichnung", "Objekt", "z. B. Mehrfamilienhaus, Firmengebäude"),
            Zielfeld("anschrift", "Anschrift oder Firma suchen"),
        )
    } + Zielfeld("hinweise", "Notizen", mehrzeilig = true)

    fun wert(z: Ziel, schluessel: String): String = when (schluessel) {
        "vorname" -> z.vorname
        "nachname" -> z.nachname
        "bezeichnung" -> z.bezeichnung
        "geburtsdatum" -> z.geburtsdatum?.let(::datumAnzeigen) ?: ""
        "geburtsort" -> z.geburtsort
        "staatsangehoerigkeit" -> z.staatsangehoerigkeit
        "anschrift" -> z.anschrift
        "kennzeichen" -> z.kennzeichen
        "hinweise" -> z.freitext
        else -> ""
    }

    /** Setzt ein Feld. Das Geburtsdatum wird erst beim Sichern geprüft (`fehlt`), bis dahin als Eingabe gehalten. */
    fun setzen(z: Ziel, schluessel: String, wert: String): Ziel = when (schluessel) {
        "vorname" -> z.copy(vorname = wert)
        "nachname" -> z.copy(nachname = wert)
        "bezeichnung" -> z.copy(bezeichnung = wert)
        "geburtsdatum" -> z.copy(geburtsdatum = wert.ifBlank { null })
        "geburtsort" -> z.copy(geburtsort = wert)
        "staatsangehoerigkeit" -> z.copy(staatsangehoerigkeit = wert)
        "anschrift" -> z.copy(anschrift = wert)
        "kennzeichen" -> z.copy(kennzeichen = wert)
        // Ältere Stände mit getrennten Freitexten gehen in die Notizen über.
        "hinweise" -> z.copy(hinweise = wert, merkmale = "", fahrzeugBeschreibung = "", sachverhalt = "", massnahmen = "")
        else -> z
    }

    /** Was zum Sichern fehlt; `null` = sicherbar. */
    fun fehlt(z: Ziel): String? {
        val g = z.geburtsdatum
        if (g != null && datumSpeichern(g) == null) return "Geburtsdatum prüfen (TT.MM.JJJJ)"
        return null
    }

    /**
     * Frühere Freitextangaben wie bisher (Person am Fahrzeug/Objekt, Anschrift an Person/Fahrzeug, genutztes Fahrzeug
     * an der Person): sichtbar, bis sie als Beziehung angelegt und hier entfernt sind.
     */
    fun fruehereAngaben(z: Ziel): List<Pair<String, String>> = listOfNotNull(
        listOf(z.vorname, z.nachname).filter { it.isNotBlank() }.joinToString(" ").takeIf { z.art != Zielart.Person && it.isNotBlank() }?.let { "Person" to it },
        z.anschrift.takeIf { z.art != Zielart.Objekt && it.isNotBlank() }?.let { "Anschrift" to it },
        z.kennzeichen.takeIf { z.art == Zielart.Person && it.isNotBlank() }?.let { "Genutztes Fahrzeug" to it },
    )

    fun ohneFruehereAngaben(z: Ziel): Ziel = z.copy(
        vorname = if (z.art != Zielart.Person) "" else z.vorname,
        nachname = if (z.art != Zielart.Person) "" else z.nachname,
        anschrift = if (z.art != Zielart.Objekt) "" else z.anschrift,
        kennzeichen = if (z.art == Zielart.Person) "" else z.kennzeichen,
    )

    const val FRUEHERE_HINWEIS = "Bitte als eigenes Ziel anlegen und unter „Beziehungen“ verbinden, danach hier entfernen."

    /** Geburtsdatum eingegeben, aber nicht lesbar: „Datum prüfen“ neben dem Feld (wie bisher). */
    fun datumUngueltig(z: Ziel): Boolean = z.geburtsdatum?.let { datumSpeichern(it) == null } ?: false

    /** Neues Ziel für den Editor (aus der Liste ohne Ort, aus einer Gruppe gleich in ihr). */
    fun neu(art: Zielart, gruppeId: String?): Ziel = Ziel(art = art, gruppeId = gruppeId)

    /** Neues Ziel ohne jede Angabe: „Sichern“ bleibt aus (wie bisher). */
    fun leer(z: Ziel): Boolean =
        listOf(z.vorname, z.nachname, z.bezeichnung, z.kennzeichen, z.anschrift, z.hinweise).all { it.isBlank() } && z.anhaenge.isEmpty()

    /** Titel des Editors: „Neu: Zielperson“ bzw. „Zielperson bearbeiten“. */
    fun editorTitel(art: Zielart, neu: Boolean): String = if (neu) "Neu: ${artTitel(art)}" else "${artTitel(art)} bearbeiten"

    const val BEZIEHUNGEN_NACH_SICHERN = "Nach dem Sichern lassen sich Personen, Fahrzeuge und Objekte verbinden."

    /** Bereinigter Stand zum Senden. */
    fun fertig(z: Ziel): Ziel = z.copy(
        vorname = z.vorname.trim().take(80),
        nachname = z.nachname.trim().take(80),
        bezeichnung = z.bezeichnung.trim().take(120),
        geburtsdatum = z.geburtsdatum?.let(::datumSpeichern),
        geburtsort = z.geburtsort.trim().take(80),
        staatsangehoerigkeit = z.staatsangehoerigkeit.trim().take(80),
        anschrift = z.anschrift.trim().take(200),
        kennzeichen = z.kennzeichen.trim().uppercase().take(20),
        hinweise = z.hinweise.take(4000),
    )

    /** „1990-05-03“ → „03.05.1990“; Eingaben im Anzeigeformat bleiben, wie sie sind. */
    fun datumAnzeigen(gespeichert: String): String {
        val m = Regex("""^(\d{4})-(\d{2})-(\d{2})$""").matchEntire(gespeichert) ?: return gespeichert
        val (j, mo, t) = m.destructured
        return "$t.$mo.$j"
    }

    /** „3.5.1990“ oder „1990-05-03“ → „1990-05-03“; `null`, wenn kein gültiges Datum. */
    fun datumSpeichern(eingabe: String): String? {
        val e = eingabe.trim()
        Regex("""^(\d{4})-(\d{2})-(\d{2})$""").matchEntire(e)?.let { return if (gueltig(it.groupValues[1].toInt(), it.groupValues[2].toInt(), it.groupValues[3].toInt())) e else null }
        val m = Regex("""^(\d{1,2})\.(\d{1,2})\.(\d{4})$""").matchEntire(e) ?: return null
        val t = m.groupValues[1].toInt()
        val mo = m.groupValues[2].toInt()
        val j = m.groupValues[3].toInt()
        if (!gueltig(j, mo, t)) return null
        return "$j-${mo.toString().padStart(2, '0')}-${t.toString().padStart(2, '0')}"
    }

    private fun gueltig(j: Int, m: Int, t: Int): Boolean {
        if (j !in 1900..2100 || m !in 1..12 || t < 1) return false
        val tage = intArrayOf(31, if (j % 4 == 0 && (j % 100 != 0 || j % 400 == 0)) 29 else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31)
        return t <= tage[m - 1]
    }

    /** Alter in Jahren zu einem gespeicherten Geburtsdatum am Stichtag (Jahr, Monat, Tag). */
    fun alter(geburtsdatum: String?, jahr: Int, monat: Int, tag: Int): Int? {
        val g = geburtsdatum?.let(::datumSpeichern) ?: return null
        val (j, m, t) = g.split('-').map { it.toInt() }
        var a = jahr - j
        if (monat < m || (monat == m && tag < t)) a--
        return a.takeIf { it in 0..130 }
    }

    // Standort

    /** Standortquelle wählen; Tracker nur mit Kennung. Von Hand behält den letzten Ort. */
    fun mitQuelle(z: Ziel, quelle: Standortquelle, trackerId: String?): Ziel = when (quelle) {
        Standortquelle.Tracker -> z.copy(quelle = quelle, trackerId = trackerId ?: z.trackerId)
        else -> z.copy(quelle = quelle)
    }

    fun quellen(z: Ziel): List<Standortquelle> =
        if (z.kannLiveQuelle) listOf(Standortquelle.Hand, Standortquelle.APosition, Standortquelle.Tracker) else listOf(Standortquelle.Hand)

    fun quelleTitel(q: Standortquelle): String = when (q) {
        Standortquelle.Hand -> "Von Hand"
        Standortquelle.APosition -> "Folgt der A-Position"
        Standortquelle.Tracker -> "Tracker"
    }

    // Unterwegs (nur Personen): zu Fuß, im Zielfahrzeug, im ÖPNV, im Gebäude

    /** Mögliche Bindungen einer Person: Zielfahrzeuge, Zielobjekte und ÖPNV-Fahrzeuge der Lage. */
    fun bindungsziele(stand: LageStand, zielId: String): List<Bindungsziel> {
        val z = stand.ziele[zielId]?.data ?: return emptyList()
        if (z.art != Zielart.Person) return emptyList()
        val liste = ArrayList<Bindungsziel>()
        liste += Bindungsziel(BindungsArt.Fuss, null, "Zu Fuß")
        for (v in stand.zieleSortiert) {
            if (v.id == zielId) continue
            when (v.data.art) {
                Zielart.Fahrzeug -> liste += Bindungsziel(BindungsArt.Fahrzeug, v.id, "Im Fahrzeug ${v.data.anzeigename}")
                Zielart.Objekt -> liste += Bindungsziel(BindungsArt.Objekt, v.id, "Im Gebäude ${v.data.anzeigename}")
                Zielart.Person -> Unit
            }
        }
        for (m in stand.markierungen.values.sortedBy { it.data.titel }) {
            if (m.data.typ == Form.OepnvFahrzeug || (m.data.typ == Form.OepnvLinie && m.data.fahrt != null)) {
                liste += Bindungsziel(BindungsArt.Oepnv, m.id, "Im ÖPNV ${m.data.linie?.ref?.ifBlank { null } ?: m.data.titel.ifBlank { "Fahrzeug" }}")
            }
        }
        return liste
    }

    /** Einsteigen bzw. Aussteigen. Beim Aussteigen bleibt die Person dort, wo das Fahrzeug gerade ist. */
    fun binden(stand: LageStand, zielId: String, b: Bindungsziel, jetztMs: Long): Ziel? {
        val v = stand.ziele[zielId] ?: return null
        if (b.art == BindungsArt.Fuss) {
            val hier = stand.ortung(v, jetztMs)?.punkt
            return v.data.copy(
                bindung = null,
                quelle = Standortquelle.Hand,
                standort = hier?.let { ZeitPunkt(it.lat, it.lon, jetztMs) } ?: v.data.standort,
            )
        }
        return v.data.copy(bindung = Bindung(b.art, b.zielId))
    }

    /**
     * Einsteigen wie bisher (BoardingSheet): Zielfahrzeuge bzw. Zielobjekte, nächstgelegene zuerst; Zusatz „Darin: …“,
     * sonst Kennzeichen bzw. Art; rechts die Entfernung.
     */
    /** `nahe`: eigener Standort, falls die Person selbst keinen hat. */
    fun einstiegsKandidaten(stand: LageStand, zielId: String, art: BindungsArt, nahe: GeoPunkt?, jetztMs: Long): List<Einstieg> {
        val gesucht = when (art) {
            BindungsArt.Fahrzeug -> Zielart.Fahrzeug
            BindungsArt.Objekt -> Zielart.Objekt
            else -> return emptyList()
        }
        val ref = stand.ziele[zielId]?.let { stand.ortung(it, jetztMs)?.punkt } ?: nahe
        return stand.zieleSortiert.filter { it.data.art == gesucht && it.id != zielId }.map { v ->
            val drin = stand.mitfahrer(v.id).filter { it.id != zielId }.map { it.data.anzeigename }
            val p = stand.ortung(v, jetztMs)?.punkt
            Einstieg(
                id = v.id,
                titel = v.data.anzeigename,
                untertitel = if (drin.isNotEmpty()) "Darin: ${drin.joinToString(", ")}" else v.data.kennzeichen.ifBlank { artTitel(v.data.art) },
                meter = if (ref != null && p != null) ref.distanz(p) else null,
            )
        }.sortedBy { it.meter ?: Double.MAX_VALUE }
    }

    fun einstiegTitel(art: BindungsArt): String = if (art == BindungsArt.Objekt) "Gebäude wählen" else "Fahrzeug wählen"
    fun einstiegListe(art: BindungsArt): String = if (art == BindungsArt.Objekt) "Zielobjekte" else "Zielfahrzeuge"
    fun einstiegLeer(art: BindungsArt): String = if (art == BindungsArt.Objekt) "Noch kein Zielobjekt angelegt." else "Noch kein Zielfahrzeug angelegt."

    /** Einsteigen in ein Ziel oder (`zielId == null`, nur Fahrzeug) in ein anderes, nicht angelegtes Fahrzeug. */
    fun einsteigen(z: Ziel, art: BindungsArt, zielId: String?): Ziel = z.copy(bindung = Bindung(art, zielId))

    /** Aktuelle Bindung als Auswahl (für die Anzeige). */
    fun aktuelleBindung(stand: LageStand, zielId: String): Bindungsziel? {
        val b = stand.ziele[zielId]?.data?.bindung
        return bindungsziele(stand, zielId).firstOrNull { if (b == null || b.art == BindungsArt.Fuss) it.art == BindungsArt.Fuss else it.art == b.art && it.zielId == b.zielId }
    }

    /** Standortaufzeichnung (Verlauf) für dieses Ziel an oder aus. */
    fun mitAufzeichnung(z: Ziel, an: Boolean): Ziel = z.copy(aufzeichnung = an)

    /** Anschrift aus einem Suchtreffer übernehmen und den Standort dorthin setzen. */
    fun anschriftUebernehmen(z: Ziel, t: de.nglab.sentinel.kern.netz.Suchtreffer, jetztMs: Long): Ziel =
        standortSetzen(z.copy(anschrift = listOf(t.titel, t.untertitel).filter { it.isNotBlank() }.joinToString(", ")), t.punkt, jetztMs)

    /** Felder, unter denen Anschriftsvorschläge erscheinen. */
    fun mitVorschlaegen(schluessel: String): Boolean = schluessel == "anschrift"

    /** Gruppe setzen (für Plattformen ohne benannte Kopien, etwa Swift). */
    fun mitGruppe(z: Ziel, gruppeId: String?): Ziel = z.copy(gruppeId = gruppeId)

    /** Bindung, Quelle und Ort aus einem neueren Stand übernehmen, ohne andere offene Änderungen zu verlieren. */
    fun ortUebernehmen(z: Ziel, von: Ziel): Ziel = z.copy(bindung = von.bindung, quelle = von.quelle, standort = von.standort)

    // Standort von Hand an einem Punkt (Platzierung, Suche)
    fun standortSetzen(z: Ziel, p: GeoPunkt, jetztMs: Long): Ziel = z.copy(quelle = Standortquelle.Hand, standort = ZeitPunkt(p.lat, p.lon, jetztMs))

    /** Tracker verbinden (Quelle Tracker) bzw. lösen (`null`, Quelle von Hand), wie bisher. */
    fun mitTracker(z: Ziel, trackerId: String?): Ziel = z.copy(trackerId = trackerId, quelle = if (trackerId == null) Standortquelle.Hand else Standortquelle.Tracker)

    /** Von Hand gesetzten Standort entfernen. */
    fun ohneStandort(z: Ziel): Ziel = z.copy(standort = null)

    /**
     * Was bei der Standortquelle gerade gilt (klein unter den drei Kacheln), wie bisher: „Folgt der A-Position (P 35/24)“,
     * „Tracker 1, vor 3 Min.“ bzw. „…, noch keine Position“, „Von Hand gesetzt, vor 5 Min.“ oder „Noch kein Standort“.
     */
    fun quelleText(stand: LageStand, z: Ziel, jetztMs: Long): String = when (z.gewaehlteQuelle) {
        Standortquelle.APosition -> "Folgt der A-Position (${stand.aHalter?.let { stand.beschriftung(it.data) } ?: "frei"})"
        Standortquelle.Tracker -> {
            val name = z.trackerId?.let { stand.tracker[it]?.data?.name } ?: "Tracker"
            name + (z.trackerId?.let { stand.trackerPositionen[it] }?.let { ", ${Format.vor(it.ts, jetztMs)}" } ?: ", noch keine Position")
        }
        Standortquelle.Hand -> z.standort?.let { "Von Hand gesetzt, ${Format.vor(it.ts, jetztMs)}" } ?: "Noch kein Standort"
    }

    /** Kachel „Tracker“: nicht aktiv und schon ein Tracker verbunden → umschalten; sonst Auswahl öffnen (`null`). */
    fun trackerKachel(z: Ziel): Ziel? = if (z.gewaehlteQuelle != Standortquelle.Tracker && z.trackerId != null) z.copy(quelle = Standortquelle.Tracker) else null

    /** Hinweis unter „Unterwegs“ wie bisher: worin die Person sitzt und woher der Standort kommt. */
    fun unterwegsHinweis(stand: LageStand, z: Ziel): String? {
        val b = z.bindung ?: return null
        if (b.art == BindungsArt.Fuss) return null
        val id = b.zielId ?: return if (b.art == BindungsArt.Fahrzeug) "Sitzt in einem anderen, nicht angelegten Fahrzeug. Der Standort kommt aus der Standortquelle." else null
        val worin = stand.ziele[id]?.data?.anzeigename
            ?: stand.markierungen[id]?.data?.let { m -> listOfNotNull(m.linie?.ref, m.linie?.let { "Richtung ${it.richtung}" }).joinToString(" ") }
            ?: return null
        return if (b.art == BindungsArt.Objekt) "Im Gebäude: $worin. Der Standort folgt dem Gebäude." else "Sitzt in: $worin. Der Standort folgt dem Fahrzeug."
    }

    /** Tracker zur Auswahl, wie bisher mit letzter Position. */
    fun trackerZeile(stand: LageStand, trackerId: String, jetztMs: Long): String =
        stand.trackerPositionen[trackerId]?.let { "Letzte Position ${Format.vor(it.ts, jetztMs)}" } ?: "Noch keine Position"
}

data class Einstieg(val id: String, val titel: String, val untertitel: String, val meter: Double?)

data class Bindungsziel(val art: BindungsArt, val zielId: String?, val titel: String) {
    val schluessel: String get() = "${art.name}:${zielId ?: ""}"
}

/** Beziehungen zwischen Zielen (Halter, Fahrer, Bewohner …), von beiden Seiten sichtbar. */
object Beziehungen {
    val vorschlaege: List<String> = listOf("Halter", "Fahrer", "Bewohner", "Kontaktperson", "Arbeitsstelle", "Familie")

    fun neu(von: String, nach: String, bezeichnung: String, ich: String?): Beziehung =
        Beziehung(von = von, nach = nach, bezeichnung = bezeichnung.trim().take(80), status = BeziehungsStatus.Bestaetigt, herkunft = ich ?: "")

    /** Ziele, die noch nicht mit `zielId` verbunden sind. */
    fun kandidaten(stand: LageStand, zielId: String): List<de.nglab.sentinel.kern.modell.Versioniert<Ziel>> {
        val verbunden = stand.verbundeneZiele(zielId).map { it.anderes.id }.toSet()
        return stand.zieleSortiert.filter { it.id != zielId && it.id !in verbunden }
    }

    const val KEINE = "Nicht zugeordnet"
    const val HINWEIS = "Personen, Fahrzeuge und Objekte werden als eigene Ziele angelegt und hier verbunden."
    const val SUCHE = "Suchen: Name, Kennzeichen, Anschrift"
    const val ART_PLATZHALTER = "z. B. Halter, Fahrer, Bewohner"

    /** Zweite Zeile wie bisher: „Halter · Zielfahrzeug“, ohne Bezeichnung „Verbunden · …“. */
    fun details(b: Beziehung, anderes: Ziel): String =
        listOf(b.bezeichnung.ifBlank { "Verbunden" }, Zieleditor.artTitel(anderes.art)).joinToString(" · ")

    fun beendet(b: Beziehung): Boolean = b.status == BeziehungsStatus.Beendet

    fun mitBezeichnung(b: Beziehung, text: String): Beziehung = b.copy(bezeichnung = text.take(80))

    /** Neue Beziehung geht von diesem Ziel aus; eine bestehende behält ihre Richtung. */
    fun sichern(b: Beziehung, eigenesId: String, anderesId: String, neu: Boolean, ich: String?): Beziehung =
        if (neu) b.copy(von = eigenesId, nach = anderesId, bezeichnung = b.bezeichnung.trim(), status = BeziehungsStatus.Bestaetigt, herkunft = ich ?: "")
        else b.copy(bezeichnung = b.bezeichnung.trim())

    fun leer(von: String): Beziehung = Beziehung(von = von, nach = "")

    /** Auswahl des anderen Ziels wie bisher: nach Art (Zielpersonen, Zielfahrzeuge, Zielobjekte), über die Suche gefiltert. */
    fun auswahl(stand: LageStand, eigenesId: String, suche: String): List<Zielabschnitt> {
        val q = Sortierung.text(suche).trim()
        val ziele = stand.zieleSortiert.filter { z ->
            z.id != eigenesId && (q.isEmpty() || listOf(z.data.anzeigename, z.data.kennzeichen, z.data.anschrift, z.data.bezeichnung).any { q in Sortierung.text(it) })
        }
        return listOf(Zielart.Person to "Zielpersonen", Zielart.Fahrzeug to "Zielfahrzeuge", Zielart.Objekt to "Zielobjekte").mapNotNull { (art, titel) ->
            ziele.filter { it.data.art == art }.takeIf { it.isNotEmpty() }?.let { Zielabschnitt(null, titel, null, it, art, "") }
        }
    }

    /** „Neu: Zielperson“ usw. in der Reihenfolge der bisherigen App. */
    val neuArten: List<Zielart> = listOf(Zielart.Person, Zielart.Fahrzeug, Zielart.Objekt)

    /** Neues Ziel aus „Neu anlegen und verbinden“, noch ohne Standort. */
    fun neuesZiel(art: Zielart): Ziel = Ziel(art = art)

    fun statusTitel(s: BeziehungsStatus): String = when (s) {
        BeziehungsStatus.Vermutet -> "Vermutet"
        BeziehungsStatus.Bestaetigt -> "Bestätigt"
        BeziehungsStatus.Beendet -> "Beendet"
    }
}
