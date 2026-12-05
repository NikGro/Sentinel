package de.nglab.sentinel.kern.karte

import de.nglab.sentinel.kern.format.Format

import de.nglab.sentinel.kern.modell.Ausloeser
import de.nglab.sentinel.kern.modell.Ebene
import de.nglab.sentinel.kern.modell.Form
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.modell.Markierung
import de.nglab.sentinel.kern.modell.Standortquelle
import de.nglab.sentinel.kern.modell.Ziel
import de.nglab.sentinel.kern.modell.Zielart
import de.nglab.sentinel.kern.modell.ZeitPunkt
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/** Was sich über das Plus-Menü bzw. an einem Suchtreffer anlegen lässt. */
sealed interface Anlegbar {
    val titel: String
    val symbol: Symbol

    data class NeueForm(val form: Form) : Anlegbar {
        override val titel: String get() = Formen.titel(form)
        override val symbol: Symbol get() = Formen.symbol(form)
    }

    /** Neues Ziel; aus der Seite einer Gruppe gleich in dieser Gruppe. */
    data class NeuesZiel(val art: Zielart, val gruppeId: String?) : Anlegbar {
        constructor(art: Zielart) : this(art, null)

        override val titel: String get() = when (art) {
            Zielart.Person -> "Zielperson"
            Zielart.Fahrzeug -> "Zielfahrzeug"
            Zielart.Objekt -> "Zielobjekt"
        }
        override val symbol: Symbol get() = when (art) {
            Zielart.Person -> Symbol.Person
            Zielart.Fahrzeug -> Symbol.Zielfahrzeug
            Zielart.Objekt -> Symbol.Objekt
        }
    }

    /** Eigener Weg ab jetzt als Spur auf der Karte (ohne Platzieren; siehe `Verlauf.standortspur`). */
    data object Standortspur : Anlegbar {
        override val titel: String get() = "Standortspur"
        override val symbol: Symbol get() = Symbol.Spur
    }

    /** Aufgezeichneten Verlauf einer Kraft, eines Fahrzeugs oder Ziels zeigen (Auswahl über `Verlauf.auswahl`). */
    data object Standortverlauf : Anlegbar {
        override val titel: String get() = "Standortverlauf"
        override val symbol: Symbol get() = Symbol.Strecke
    }

    /**
     * ÖPNV-Karte (wie in der früheren App): Fahrzeug, Strecke oder Haltestellen live wählen und übernehmen; von dort
     * auch eine Strecke nach Fahrplan (`Streckeneditor`).
     */
    data object OepnvStrecke : Anlegbar {
        override val titel: String get() = "ÖPNV"
        override val symbol: Symbol get() = Symbol.Bahn
    }

    companion object {
        /** Reihenfolge im Plus-Menü (gleich auf allen Plattformen): Ziele, dann Markierungen. */
        val ziele: List<Anlegbar> = Zielart.entries.map { NeuesZiel(it) }
        val markierungen: List<Anlegbar> = listOf(
            Form.Marker, Form.Text, Form.Fahndungsraum, Form.Kreis, Form.Linie, Form.Pfeil, Form.Flaeche, Form.Haltestellen, Form.Geofence,
        ).map { NeueForm(it) } + OepnvStrecke + Standortspur
        val alle: List<Anlegbar> = ziele + markierungen

        /**
         * Gruppen im Plus-Menü wie in der früheren iOS-App (gleich auf allen Plattformen). `paket`: ohne
         * Fahndungswerkzeuge; `orte` (dauerhafte Orte): nur Markierungen.
         */
        fun gruppen(paket: Boolean = false, orte: Boolean = false): List<Pair<String, List<Anlegbar>>> = listOfNotNull(
            ("Fahndung" to listOf(Form.Fahndungsraum, Form.Haltestellen, Form.Geofence).map { NeueForm(it) }).takeIf { !paket && !orte },
            ("ÖPNV" to listOf<Anlegbar>(OepnvStrecke)).takeIf { !orte },
            ("Ziele" to ziele).takeIf { !orte },
            "Markierung" to listOf(Form.Marker, Form.Text, Form.Linie, Form.Pfeil, Form.Flaeche, Form.Kreis).map { NeueForm(it) },
            ("Auswertung" to listOf<Anlegbar>(Standortspur, Standortverlauf)).takeIf { !paket && !orte },
        )
    }
}

/** Titel, Symbol und Vorgaben der Markierungsformen. */
object Formen {
    fun titel(f: Form): String = when (f) {
        Form.Marker -> "Marker"
        Form.Text -> "Beschriftung"
        Form.Linie -> "Linie"
        Form.Flaeche -> "Fläche"
        Form.Kreis -> "Kreis"
        Form.Fahndungsraum -> "Fahndungsraum"
        Form.Haltestellen -> "Haltestellen im Umkreis"
        Form.OepnvLinie -> "ÖPNV-Linie"
        Form.OepnvFahrzeug -> "ÖPNV-Fahrzeug"
        Form.Pfeil -> "Pfeil"
        Form.Haltestelle -> "Haltestelle"
        Form.Geofence -> "Geofence-Alarm"
        Form.Verlauf -> "Standortverlauf"
    }

    fun symbol(f: Form): Symbol = when (f) {
        Form.Marker -> Symbol.Nadel
        Form.Text -> Symbol.Text
        Form.Fahndungsraum -> Symbol.Fahndungsraum
        // Wie in der bisherigen App (SF Symbols der Formen)
        Form.Haltestellen -> Symbol.Bus
        Form.Haltestelle -> Symbol.Haltestelle
        Form.OepnvLinie -> Symbol.Strecke
        Form.OepnvFahrzeug -> Symbol.Doppeldecker
        Form.Geofence -> Symbol.Geofence
        Form.Verlauf -> Symbol.Verlauf
        Form.Kreis -> Symbol.Kreis
        Form.Linie -> Symbol.Linie
        Form.Pfeil -> Symbol.Pfeil
        Form.Flaeche -> Symbol.Flaeche
    }

    /** Farbe eines Eintrags im Plus-Menü (Ziele haben ihre eigene Farbe in der Oberfläche). */
    fun farbe(a: Anlegbar): String? = when (a) {
        is Anlegbar.NeueForm -> farbe(a.form)
        Anlegbar.OepnvStrecke -> farbe(Form.OepnvLinie)
        Anlegbar.Standortspur -> "#FF375F"
        Anlegbar.Standortverlauf -> "#0A84FF"
        is Anlegbar.NeuesZiel -> null
    }

    fun farbe(f: Form): String = when (f) {
        Form.Fahndungsraum -> "#C97C7C"
        Form.Geofence -> "#FF453A"
        Form.Haltestellen, Form.OepnvLinie, Form.OepnvFahrzeug, Form.Haltestelle -> "#0A84FF"
        else -> "#FF9F0A"
    }

    fun radius(f: Form): Double? = when (f) {
        Form.Kreis, Form.Geofence -> 150.0
        Form.Haltestellen -> 500.0
        else -> null
    }

    /** Neue Markierung mit den Vorgaben ihrer Art. */
    fun entwurf(f: Form, punkte: List<GeoPunkt>, ebene: String, jetztMs: Long): Markierung = Markierung(
        layerId = ebene,
        typ = f,
        farbe = farbe(f),
        punkte = punkte,
        radius = radius(f),
        zeit = if (f == Form.Fahndungsraum || f.istOepnv) jetztMs else null,
        symbol = if (f == Form.Marker) Symbol.Nadel.schluessel else "",
    )
}

/**
 * Platzierungsmodus auf der Karte: Was ein Tipp gerade bewirkt. Unveränderlich; jede Aktion gibt den neuen Zustand
 * zurück. Einzelne Orte erscheinen erst als Vorschau und werden bestätigt, mehrteilige Formen sammeln Punkte.
 * Gleiche Regeln auf allen Plattformen, die Leiste oben zeigt `hinweis` und, falls `kannBestaetigen`, „Fertig“.
 */
data class Platzierung(val zweck: Zweck, val punkte: List<GeoPunkt> = emptyList()) {
    sealed interface Zweck {
        data class Anlegen(val was: Anlegbar) : Zweck
        /** Markierung verschieben: alle Punkte um den Abstand zum neuen Ankerpunkt versetzen. */
        data class Verschieben(val markierungId: String) : Zweck
        /** Ort eines Ziels von Hand setzen. */
        data class ZielOrt(val zielId: String) : Zweck
    }

    val mehrpunkt: Boolean get() = (zweck as? Zweck.Anlegen)?.was.let { it is Anlegbar.NeueForm && it.form.istMehrpunkt }

    private val mindestPunkte: Int get() = ((zweck as? Zweck.Anlegen)?.was as? Anlegbar.NeueForm)?.form?.mindestPunkte ?: 1

    val kannBestaetigen: Boolean get() = punkte.size >= mindestPunkte
    val kannZuruecknehmen: Boolean get() = mehrpunkt && punkte.isNotEmpty()

    val hinweis: String get() = when (val z = zweck) {
        is Zweck.Anlegen -> if (mehrpunkt) "${z.was.titel}: Punkte antippen (${punkte.size} gesetzt)"
        // Wie bisher bleibt der Hinweis gleich; nach dem Tippen kommt nur „Übernehmen“ dazu (anderer Ort: neu tippen).
        else "${z.was.titel}: Ort antippen"
        is Zweck.Verschieben -> if (punkte.isEmpty()) "Neuen Ort antippen" else "Neuen Ort bestätigen"
        is Zweck.ZielOrt -> if (punkte.isEmpty()) "Ort antippen" else "Antippen verschiebt den Ort"
    }

    /** Tipp auf die Karte: Mehrpunkt hängt an, sonst ersetzt der Tipp die Vorschau. */
    fun tippen(p: GeoPunkt): Platzierung = copy(punkte = if (mehrpunkt) punkte + p else listOf(p))

    fun zuruecknehmen(): Platzierung = copy(punkte = punkte.dropLast(1))

    /** Vorschau für die Quelle `s-entwurf`: Punkte, Linie bzw. Fläche, Umkreis. */
    fun vorschau(radius: Double? = null): String = vorschau(radius, null)

    /**
     * Vorschau als GeoJSON. Einpunktformen und neue Ziele erscheinen wie bisher gleich als ihr Symbol mit Titel
     * (`art` = „symbol“; beim Fahndungsraum „seit HH:mm“, dafür `jetztMs`), sonst gelbe Punkte, Linie und Fläche.
     */
    fun vorschau(radius: Double?, jetztMs: Long?): String {
        val s = Szene()
        val was = (zweck as? Zweck.Anlegen)?.was
        val form = (was as? Anlegbar.NeueForm)?.form
        val m = ArrayList<JsonObject>()
        fun art(a: String) = buildJsonObject { put("art", a) }
        if (form != null) {
            val r = radius ?: Formen.radius(form)
            if (r != null && punkte.isNotEmpty()) m += s.merkmal(s.flaeche(s.kreis(punkte.first(), r)), art("flaeche"))
            if (form == Form.Flaeche && punkte.size >= 3) m += s.merkmal(s.flaeche(punkte), art("flaeche"))
            if (punkte.size >= 2) m += s.merkmal(s.linie(if (form == Form.Flaeche && punkte.size >= 3) punkte + punkte.first() else punkte), art("linie"))
        }
        val symbol = was != null && !mehrpunkt && punkte.size == 1
        if (symbol && was != null) {
            val titel = if (form == Form.Fahndungsraum && jetztMs != null) "${was.titel}, seit ${Format.uhrzeit(jetztMs)}" else was.titel
            m += s.merkmal(s.punkt(punkte[0]), buildJsonObject {
                put("art", "symbol")
                put("bild", was.symbol.bildname)
                put("farbe", Formen.farbe(was) ?: Farben.ZIELE)
                put("titel", titel)
            })
        } else {
            punkte.forEachIndexed { i, p -> m += s.merkmal(s.punkt(p), buildJsonObject { put("art", "punkt"); put("letzter", i == punkte.lastIndex) }) }
        }
        return s.sammlung(m)
    }

    /** Ergebnis der Platzierung, das die Plattform weitergibt (Editor öffnen bzw. direkt speichern). */
    sealed interface Ergebnis {
        data class NeueMarkierung(val markierung: Markierung) : Ergebnis
        data class NeuesZiel(val ziel: Ziel) : Ergebnis
        data class Verschoben(val id: String, val markierung: Markierung) : Ergebnis
        data class ZielVersetzt(val id: String, val ziel: Ziel) : Ergebnis
    }

    /**
     * Bestätigen. `markierung`/`ziel`: bestehendes Objekt beim Verschieben bzw. Versetzen. `ebene`: Ebene für neue
     * Markierungen. `null`, wenn noch Punkte fehlen oder das Objekt nicht mehr existiert.
     */
    fun bestaetigen(jetztMs: Long, ebene: String = Ebene.LAGE, markierung: Markierung? = null, ziel: Ziel? = null): Ergebnis? {
        if (!kannBestaetigen) return null
        return when (val z = zweck) {
            is Zweck.Anlegen -> when (val was = z.was) {
                is Anlegbar.NeueForm -> Ergebnis.NeueMarkierung(Formen.entwurf(was.form, punkte, ebene, jetztMs))
                is Anlegbar.NeuesZiel -> Ergebnis.NeuesZiel(
                    Ziel(art = was.art, quelle = Standortquelle.Hand, standort = ZeitPunkt(punkte[0].lat, punkte[0].lon, jetztMs), gruppeId = was.gruppeId),
                )
                Anlegbar.Standortspur, Anlegbar.Standortverlauf, Anlegbar.OepnvStrecke -> null
            }
            is Zweck.Verschieben -> markierung?.let { Ergebnis.Verschoben(z.markierungId, verschieben(it, punkte[0])) }
            is Zweck.ZielOrt -> ziel?.let {
                Ergebnis.ZielVersetzt(z.zielId, it.copy(quelle = Standortquelle.Hand, standort = ZeitPunkt(punkte[0].lat, punkte[0].lon, jetztMs)))
            }
        }
    }

    companion object {
        fun anlegen(was: Anlegbar, start: GeoPunkt? = null): Platzierung {
            val p = Platzierung(Zweck.Anlegen(was))
            return if (start != null) p.tippen(start) else p
        }

        /**
         * Ein verschobener Fahndungsraum ist meist eine neue Sichtung: dann fragt die Oberfläche, ob der
         * Sichtungszeitpunkt auf jetzt gesetzt oder beibehalten wird (die Weg-Zeit-Flächen rechnen ab dieser Zeit).
         */
        fun fragtSichtungszeit(e: Ergebnis.Verschoben): Boolean = e.markierung.typ == de.nglab.sentinel.kern.modell.Form.Fahndungsraum && e.markierung.zeit != null

        /** Sichtungszeitpunkt nach der Antwort: `neu` = jetzt, sonst unverändert. */
        fun sichtung(e: Ergebnis.Verschoben, neu: Boolean, jetztMs: Long): Markierung = if (neu) e.markierung.copy(zeit = jetztMs) else e.markierung

        const val SICHTUNG_FRAGE = "Neue Sichtung?"
        const val SICHTUNG_TEXT = "Der Fahndungsraum wurde verschoben. Gilt der neue Ort als Sichtung von jetzt? Die Weg-Zeit-Flächen rechnen ab dem Sichtungszeitpunkt."
        const val SICHTUNG_JETZT = "Sichtung jetzt"
        const val SICHTUNG_BEHALTEN = "Zeit beibehalten"

        /** Alle Punkte so versetzen, dass der Ankerpunkt auf `neu` liegt. */
        fun verschieben(m: Markierung, neu: GeoPunkt): Markierung {
            val a = m.anker
            val dLat = neu.lat - a.lat
            val dLon = neu.lon - a.lon
            return m.copy(punkte = m.punkte.map { GeoPunkt(it.lat + dLat, it.lon + dLon) })
        }
    }
}

/**
 * Bearbeitungsstand einer Markierung im Editor, gemeinsam für alle Plattformen: Prüfen und Bereinigen beim Sichern.
 * Die Oberfläche zeigt je nach `typ` die passenden Felder (`zeigt…`).
 */
/** Im Takt eingeblendetes Fahrzeug (siehe `Markierungseditor.taktfahrzeug`). */
data class Taktfahrzeug(val linienId: String, val abfahrtMs: Long, val titel: String, val hinweis: String)

object Markierungseditor {
    data class Lebensdauer(val sekunden: Int, val titel: String)

    val lebensdauern: List<Lebensdauer> = listOf(
        Lebensdauer(0, "Unbegrenzt"), Lebensdauer(900, "15 Minuten"), Lebensdauer(1800, "30 Minuten"), Lebensdauer(3600, "1 Stunde"),
        Lebensdauer(7200, "2 Stunden"), Lebensdauer(14_400, "4 Stunden"), Lebensdauer(28_800, "8 Stunden"), Lebensdauer(43_200, "12 Stunden"),
        Lebensdauer(86_400, "24 Stunden"), Lebensdauer(259_200, "3 Tage"), Lebensdauer(604_800, "7 Tage"),
    )

    /** Fahndungsraum: Zeit der letzten Sichtung mit Schnellwahl „Jetzt“ und „vor x Minuten“. */
    fun zeigtSichtung(m: Markierung) = m.typ == Form.Fahndungsraum
    val sichtungMinuten: List<Int> = listOf(0, 5, 10, 15, 30, 45, 60)
    fun sichtungTitel(minuten: Int): String = if (minuten == 0) "Jetzt" else "vor $minuten"
    /** Sichtung setzen, nie in der Zukunft. */
    fun mitSichtung(m: Markierung, zeitMs: Long, jetztMs: Long): Markierung = m.copy(zeit = minOf(zeitMs, jetztMs))
    fun sichtungVor(m: Markierung, minuten: Int, jetztMs: Long): Markierung = mitSichtung(m, jetztMs - minuten * 60_000L, jetztMs)

    /** Beim neuen Fahndungsraum lassen sich die Haltestellen im Umkreis gleich mit anlegen. */
    val haltestellenRadien: List<Double> = listOf(300.0, 500.0, 1000.0, 2000.0)
    fun haltestellenZu(raum: Markierung, radius: Double): Markierung = Markierung(
        layerId = raum.layerId,
        typ = Form.Haltestellen,
        farbe = Formen.farbe(Form.Haltestellen),
        punkte = listOf(raum.anker),
        radius = radius.coerceIn(50.0, 5000.0),
        ablauf = raum.ablauf,
    )

    fun zeigtSymbol(m: Markierung) = m.typ == Form.Marker
    /** Fotos und Dateien wie bisher an allem außer Text, Haltestellen, Fahndungsraum, Geofence und Verlauf. */
    fun zeigtAnhaenge(m: Markierung) = m.typ !in setOf(Form.Text, Form.Haltestellen, Form.Fahndungsraum, Form.Geofence, Form.Verlauf)
    /** Standortspur: Farbe nach Alter oder nach Häufigkeit (über alle Fahnder). */
    fun zeigtStandortspur(m: Markierung) = m.istStandortspur
    fun mitStandortspurNachHaeufigkeit(m: Markierung, haeufigkeit: Boolean): Markierung =
        m.copy(symbol = if (haeufigkeit) Markierung.STANDORTSPUR_HAEUFIGKEIT else Markierung.STANDORTSPUR)
    fun standortspurHinweis(haeufigkeit: Boolean): String =
        if (haeufigkeit) "Blau einmal gefahren, Rot fünfmal und öfter; Fahrten aller Fahnder mit Standortspur zählen zusammen." else "Blau alt, Rot neu."
    const val EBENE_HINWEIS = "„Dauerhafte Orte“ bleiben erhalten, wenn die Lage zurückgesetzt wird."
    /** Radius als Zahlenfeld (Kreis „Radius in Metern“, Geofence „Meter“); Haltestellen mit Regler 100–3000 m in 50er-Schritten. */
    fun radiusText(m: Markierung): String = radius(m).toLong().toString()
    fun radiusAusText(m: Markierung, text: String): Double =
        (text.trim().replace(",", ".").toDoubleOrNull() ?: (Formen.radius(m.typ) ?: if (m.typ == Form.Haltestellen) 500.0 else 150.0)).coerceIn(radiusMin(m), radiusMax(m))
    fun haltestellenRegler(text: String): Double = (text.trim().toDoubleOrNull() ?: 500.0).coerceIn(100.0, 3000.0)
    fun haltestellenText(regler: Double): String = (kotlin.math.round(regler / 50.0) * 50).toLong().toString()

    /**
     * Wählbare Ebenen wie bisher: ohne Argus; die dauerhaften Orte nur in „Dauerhafte Orte bearbeiten“, dort nur sie.
     */
    fun ebenen(stand: de.nglab.sentinel.kern.lage.LageStand, b: de.nglab.sentinel.kern.lage.Bereich): List<Ebeneneintrag> =
        stand.ebenenSortiert.filter { e ->
            val dauerhaft = e.id == de.nglab.sentinel.kern.modell.Ebene.DAUERHAFT || e.data.art == de.nglab.sentinel.kern.modell.Ebene.DAUERHAFT
            e.data.art != "argus" && dauerhaft == (b == de.nglab.sentinel.kern.lage.Bereich.DauerhafteOrte)
        }.map { Ebeneneintrag(it.id, it.data.name, "", Kartenebenen.ebenensymbol(it.data.art)) }

    /** Haltestelle von Hand gesetzt: echte Haltestelle zuordnen (Name, genaue Lage, erste Linie). */
    fun zeigtHaltZuordnung(m: Markierung) = m.typ == Form.Haltestelle
    fun mitHalt(m: Markierung, h: de.nglab.sentinel.kern.oepnv.NaherHalt): Markierung = m.copy(
        titel = h.name,
        punkte = listOf(h.punkt),
        linie = h.linien.firstOrNull()?.let { de.nglab.sentinel.kern.modell.Linienverweis(id = "", ref = it.ref, typ = it.typ, richtung = "", farbe = it.farbe) } ?: m.linie,
    )

    /** Aus der ÖPNV-Karte übernommen: Halte und Zeiten kommen aus dem Fahrplan, nichts von Hand einzustellen. */
    fun istEchteFahrt(m: Markierung): Boolean = m.typ.istOepnv && (m.fahrt != null || (m.linie?.id?.let { id -> id.isNotEmpty() && !id.all { it.isDigit() } } ?: false))

    /** Sichtbare Teile einer ÖPNV-Strecke als Schlüssel der Pillen („fahrzeug“, „strecke“, „halte“). */
    fun oepnvTeile(m: Markierung): List<String> = listOfNotNull(
        "fahrzeug".takeIf { m.zeigtFahrzeug }, "strecke".takeIf { m.zeigtStrecke }, "halte".takeIf { m.zeigtHalte },
    )

    /**
     * Teile ändern; mindestens einer bleibt an. Mit Strecke oder Haltestellen bleibt sie stehen, nur das Fahrzeug
     * verschwindet fünf Minuten nach der Ankunft.
     */
    fun mitOepnvTeilen(m: Markierung, teile: List<String>): Markierung {
        if (teile.isEmpty()) return m
        val e = de.nglab.sentinel.kern.modell.OepnvEbenen(fahrzeug = "fahrzeug" in teile, strecke = "strecke" in teile, halte = "halte" in teile)
        val ablauf = if (e.strecke || e.halte) null else m.fahrt?.zeiten?.filterNotNull()?.lastOrNull()?.plus(300_000) ?: m.ablauf
        return m.copy(ebenen = e, ablauf = ablauf)
    }

    /** Geschätzte Ankunft am Endhalt (nach typischem Tempo), `null` ohne Abfahrt. */
    fun ankunftMs(m: Markierung): Long? = m.zeit?.let {
        it + (de.nglab.sentinel.kern.oepnv.OepnvSimulation.dauer(m.punkte, m.weg, m.linie?.typ ?: "bus") * 1000).toLong()
    }

    /**
     * Im Takt eingeblendetes Fahrzeug einer ÖPNV-Linie (Karten-Id „linienId@abfahrtMs“) wie bisher: Rückfrage mit
     * Titel „369 Richtung …“ und Hinweis; „Als ÖPNV-Fahrzeug anlegen“ bzw. „Hinführen“ legt es als eigenes Objekt an.
     */
    fun taktfahrzeug(stand: de.nglab.sentinel.kern.lage.LageStand, id: String): Taktfahrzeug? {
        val linienId = id.substringBefore('@')
        val abfahrt = id.substringAfter('@', "").toLongOrNull() ?: return null
        val d = stand.markierungen[linienId]?.data ?: return null
        val l = d.linie ?: return null
        return Taktfahrzeug(linienId, abfahrt, "${l.ref} Richtung ${l.richtung}",
            "Im Takt geschätzt, Abfahrt am ersten Halt ${Format.uhrzeit(abfahrt)}. Keine Echtzeitdaten.")
    }

    /** Eigenes ÖPNV-Fahrzeug aus einem Taktfahrzeug; es löscht sich fünf Minuten nach der Ankunft selbst. */
    fun fahrzeugAusTakt(stand: de.nglab.sentinel.kern.lage.LageStand, t: Taktfahrzeug): Markierung? {
        val d = stand.markierungen[t.linienId]?.data ?: return null
        val l = d.linie ?: return null
        val f = Markierung(
            layerId = d.layerId, typ = Form.OepnvFahrzeug, titel = "${l.ref} → ${l.richtung}", farbe = d.farbe,
            punkte = d.punkte, zeit = t.abfahrtMs, linie = l, haltNamen = d.haltNamen, weg = d.weg,
        )
        return mitAbfahrt(f, t.abfahrtMs)
    }

    /** Abfahrt am Start; ein Fahrzeug löscht sich fünf Minuten nach der geschätzten Ankunft. */
    fun mitAbfahrt(m: Markierung, ms: Long): Markierung {
        val r = m.copy(zeit = ms)
        return if (m.typ == Form.OepnvFahrzeug) r.copy(ablauf = ankunftMs(r)?.plus(300_000)) else r
    }

    /** Fahrzeuge im Takt (2–60 Minuten); beim Einschalten gilt jetzt als Abfahrt, falls noch keine gesetzt ist. */
    fun mitTakt(m: Markierung, minuten: Int?, jetztMs: Long): Markierung =
        m.copy(takt = minuten?.coerceIn(2, 60), zeit = if (minuten != null && m.zeit == null) jetztMs else m.zeit)

    fun mitAnhaengen(m: Markierung, anhaenge: List<de.nglab.sentinel.kern.modell.Anhang>): Markierung = m.copy(anhaenge = anhaenge)
    fun zeigtFarbe(m: Markierung) = !m.istStandortspur && !m.typ.istOepnv
    fun zeigtRadius(m: Markierung) = m.typ == Form.Kreis || m.typ == Form.Haltestellen || (m.typ == Form.Geofence && m.radius != null)
    fun zeigtLebensdauer(m: Markierung) = m.typ != Form.OepnvFahrzeug
    fun zeigtZiele(m: Markierung) = m.typ == Form.Geofence
    /** Ein Tracker lässt sich jeder Markierung außer ÖPNV zuordnen; sie folgt dann seiner Position. */
    fun zeigtTracker(m: Markierung) = !m.typ.istOepnv
    fun mitTracker(m: Markierung, trackerId: String?): Markierung = m.copy(trackerId = trackerId?.takeIf { it.isNotBlank() })

    fun radiusBereich(m: Markierung): ClosedFloatingPointRange<Double> = radiusMin(m)..radiusMax(m)
    fun radiusMin(m: Markierung): Double = if (m.typ == Form.Haltestellen) 50.0 else 5.0
    fun radiusMax(m: Markierung): Double = if (m.typ == Form.Haltestellen) 5000.0 else 100_000.0

    /** Schieberegler-Bereich (bis 3 km; größere Werte nur über das Web). */
    fun reglerMax(m: Markierung): Double = minOf(radiusMax(m), 3000.0)

    /** Aktueller Radius für die Anzeige (Vorgabe der Form, falls leer). */
    fun radius(m: Markierung): Double = (m.radius ?: Formen.radius(m.typ) ?: 150.0).coerceIn(radiusMin(m), radiusMax(m))

    /** Geänderter Stand aus den Feldern des Editors (für Plattformen ohne benannte Kopien, etwa Swift). */
    fun aendern(
        m: Markierung, titel: String, notiz: String, farbe: String, symbol: String, radius: Double?, layerId: String,
        ausloeser: Ausloeser?, ziele: List<String>,
    ): Markierung = m.copy(titel = titel, notiz = notiz, farbe = farbe, symbol = symbol, radius = radius, layerId = layerId, ausloeser = ausloeser, ziele = ziele)

    /** Was zum Sichern fehlt; `null` = sicherbar. */
    fun fehlt(m: Markierung): String? = when {
        m.typ == Form.Text && m.titel.isBlank() -> "Text eingeben"
        m.typ.istOepnv && (m.linie == null || m.punkte.size < 2) -> "Linie wählen"
        m.typ == Form.Geofence && m.ziele.isEmpty() -> "Mindestens ein Ziel wählen"
        m.punkte.size < m.typ.mindestPunkte -> "Weitere Punkte setzen"
        else -> null
    }

    /**
     * Bereinigter Stand zum Senden: Längen begrenzt, Radius in den erlaubten Bereich, Ablauf aus der gewählten
     * Lebensdauer (`null` = bisherigen Ablauf behalten).
     */
    fun sichern(m: Markierung, lebensdauerSekunden: Int?, jetztMs: Long): Markierung {
        var r = m.copy(titel = m.titel.trim().take(80), notiz = m.notiz.take(1000), farbe = farbe(m.farbe))
        if (zeigtRadius(m)) {
            val b = radiusBereich(m)
            r = r.copy(radius = (m.radius ?: Formen.radius(m.typ) ?: 150.0).coerceIn(b.start, b.endInclusive))
        }
        if (zeigtLebensdauer(m) && lebensdauerSekunden != null) {
            r = r.copy(ablauf = if (lebensdauerSekunden == 0) null else jetztMs + lebensdauerSekunden * 1000L)
        }
        return r
    }
}

/** Schnellerfassung eines neuen Ziels: Felder übernehmen und bereinigen (gleich auf allen Plattformen). */
object Zielerfassung {
    fun fertig(z: Ziel, vorname: String, nachname: String, bezeichnung: String, kennzeichen: String, anschrift: String, hinweise: String): Ziel = z.copy(
        vorname = vorname.trim().take(80),
        nachname = nachname.trim().take(80),
        bezeichnung = bezeichnung.trim().take(120),
        kennzeichen = kennzeichen.trim().uppercase().take(20),
        anschrift = anschrift.trim().take(200),
        hinweise = hinweise.take(4000),
    )
}
