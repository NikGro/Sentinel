package de.nglab.sentinel.kern.lage

import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.modell.Ebene
import de.nglab.sentinel.kern.modell.Art
import de.nglab.sentinel.kern.modell.Tracker
import de.nglab.sentinel.kern.modell.Versioniert
import de.nglab.sentinel.kern.netz.Api
import de.nglab.sentinel.kern.protokoll.json
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put

@Serializable
data class Geraet(val id: String, val name: String = "", val createdAt: Long = 0, val lastSeen: Long = 0, val revoked: Boolean = false)

@Serializable
data class UnbekannterTracker(val kennung: String, val zuletzt: Long = 0)

@Serializable
data class PajStand(val aktiv: Boolean = false, val fehler: String? = null)

@Serializable
data class TrackerEmpfang(val h02Port: Int = 0, val unbekannt: List<UnbekannterTracker> = emptyList(), val paj: PajStand = PajStand())

@Serializable
data class ArgusProjekt(val name: String, val tage: List<String> = emptyList(), val erzeugt: String = "")

@Serializable
data class ArgusStand(val verfuegbar: Boolean = false, val projekte: List<ArgusProjekt> = emptyList())

/** Stand der Verwaltung, wie ihn der Server liefert (Ausschnitt, den die Apps zeigen). */
@Serializable
data class Verwaltungsstand(
    val zugangscode: String = "",
    val geraete: List<Geraet> = emptyList(),
    val tracker: TrackerEmpfang = TrackerEmpfang(),
    val argus: ArgusStand = ArgusStand(),
    /** Aktuelle App-Version auf dem Server (Feld `release`; in Swift kollidiert der Name mit NSObject). */
    @kotlinx.serialization.SerialName("release") val freigabe: ReleaseInfo? = null,
    val oepnv: OepnvDienst? = null,
    val sidestoreQuelle: String = "",
)

@Serializable
data class ReleaseInfo(val version: String = "", val build: String = "")

@Serializable
data class OepnvDienst(val linien: Int = 0, val fehler: String? = null)

/** Angemeldetes Gerät wie bisher: Spitzname (sonst „Ohne Profil“), darunter Gerätename und letzte Meldung. */
data class Geraetezeile(val id: String, val titel: String, val untertitel: String, val eigenes: Boolean, val name: String)

/** Ebene wie bisher unter „Ebenen und Pakete“: Symbol, Anzahl, ob sie sich leeren und laden/löschen lässt. */
data class Ebenenverwaltung(
    val id: String, val name: String, val untertitel: String, val symbol: String, val anzahl: Int,
    val leerbar: Boolean, val ladbar: Boolean, val live: Boolean,
)

@Serializable
data class PajGeraet(val kennung: String, val name: String = "")

/** Ebene in der Verwaltung: Titel, Untertitel, ob sie fest ist (Lage, Dauerhaft) und ob sie ein Entwurf ist. */
data class Ebenenzeile(val id: String, val name: String, val untertitel: String, val fest: Boolean, val entwurf: Boolean)

/** Ergebnis einer Aktion: Erfolg und Text für den Hinweis. */
data class Verwaltungsantwort(val ok: Boolean, val text: String)

/**
 * Verwaltung in den Apps (gleich auf iOS und Android, wie in Sentinel Web): Geräte und Zugangscode, Tracker übernehmen
 * (PAJ-Konto, unbekannte SinoTrack), Ebenen, Argus-Import und Lage abschließen.
 */
object Zentrale {
    private val artTitel = mapOf("lage" to "Laufende Lage", "dauerhaft" to "Dauerhaft", "paket" to "Paket", "argus" to "Argus Predict")

    @Throws(Exception::class)
    suspend fun laden(api: Api): Verwaltungsstand? = runCatching {
        json.decodeFromJsonElement(Verwaltungsstand.serializer(), api.verwaltungStand())
    }.getOrNull()

    // ── Geräte ──

    /** Aktive Geräte zuerst, dann nach letzter Meldung. */
    fun geraete(s: Verwaltungsstand): List<Geraet> = s.geraete.sortedWith(compareBy<Geraet> { it.revoked }.thenByDescending { it.lastSeen })

    fun geraetUntertitel(g: Geraet, jetztMs: Long): String =
        if (g.revoked) "Gesperrt" else "Zuletzt ${if (g.lastSeen > 0) Format.vor(g.lastSeen, jetztMs) else "nie"}, angemeldet ${Format.datumUhrzeit(g.createdAt)}"

    @Throws(Exception::class)
    suspend fun zugangscodeErneuern(api: Api): Verwaltungsantwort = versuch("Neuer Zugangscode gilt ab sofort; der alte nicht mehr.") { api.zugangscodeErneuern() }

    @Throws(Exception::class)
    suspend fun sperren(api: Api, g: Geraet): Verwaltungsantwort = versuch("„${g.name}“ ist gesperrt.") { api.geraetSperren(g.id) }

    // ── Tracker übernehmen ──

    @Throws(Exception::class)
    suspend fun pajVerbinden(api: Api, email: String, passwort: String): Verwaltungsantwort =
        versuch("PAJ-Zugang gespeichert.") { api.pajVerbinden(email.trim(), passwort) }

    @Throws(Exception::class)
    suspend fun pajTrennen(api: Api): Verwaltungsantwort = versuch("PAJ-Zugang entfernt.") { api.pajTrennen() }

    @Throws(Exception::class)
    suspend fun pajGeraete(api: Api): List<PajGeraet>? = runCatching {
        json.decodeFromJsonElement(ListSerializer(PajGeraet.serializer()), api.pajGeraete().jsonObject["geraete"]!!)
    }.getOrNull()

    /** PAJ-Geräte, die noch nicht als Tracker angelegt sind. */
    fun pajNeu(stand: LageStand, geraete: List<PajGeraet>): List<PajGeraet> =
        geraete.filter { g -> stand.tracker.values.none { it.data.anbieter == "paj" && it.data.kennung == g.kennung } }

    fun pajTracker(g: PajGeraet): Tracker = Tracker(name = g.name.ifBlank { "PAJ ${g.kennung.takeLast(4)}" }.take(60), anbieter = "paj", kennung = g.kennung)

    /** Unbekannte SinoTrack-Geräte, die noch nicht angelegt sind. */
    fun unbekannt(stand: LageStand, s: Verwaltungsstand): List<UnbekannterTracker> =
        s.tracker.unbekannt.filter { u -> stand.tracker.values.none { it.data.anbieter == "sinotrack" && it.data.kennung == u.kennung } }

    fun sinotrackTracker(u: UnbekannterTracker): Tracker = Tracker(name = "SinoTrack ${u.kennung.takeLast(4)}", anbieter = "sinotrack", kennung = u.kennung)

    fun empfangText(s: Verwaltungsstand): String =
        if (s.tracker.h02Port > 0) "SinoTrack direkt: TCP-Port ${s.tracker.h02Port}." else "Der SinoTrack-Empfang ist auf dem Server abgeschaltet."

    fun pajText(s: Verwaltungsstand): String = when {
        !s.tracker.paj.aktiv -> "Nicht verbunden"
        s.tracker.paj.fehler != null -> "Verbunden, letzter Fehler: ${s.tracker.paj.fehler}"
        else -> "Verbunden"
    }

    fun pajFehlt(email: String, passwort: String): String? = when {
        !Regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$").matches(email.trim()) -> "E-Mail des PAJ-Kontos angeben."
        passwort.isEmpty() -> "Passwort angeben."
        else -> null
    }

    // ── Ebenen ──

    fun ebenen(stand: LageStand): List<Ebenenzeile> {
        val anzahl = stand.markierungen.values.groupingBy { it.data.layerId }.eachCount()
        return stand.ebenenSortiert.map { e ->
            val entwurf = e.data.status == "entwurf"
            Ebenenzeile(
                e.id, e.data.name,
                "${artTitel[e.data.art] ?: e.data.art}, ${anzahl[e.id] ?: 0} Objekte${if (entwurf) ", Entwurf" else ""}",
                e.id == "lage" || e.id == "dauerhaft", entwurf,
            )
        }
    }

    /** Laden (Entwurf wird für alle sichtbar) bzw. zurückziehen. */
    fun umgeschaltet(e: Versioniert<Ebene>): Ebene = e.data.copy(status = if (e.data.status == "entwurf") "live" else "entwurf")

    // ── Argus ──

    val argusStunden: List<Int> = (0..23).toList()
    val argusAnzahlen: List<Int> = listOf(20, 40, 80, 150)

    fun argusVerfuegbar(p: ArgusProjekt?, datum: String): Boolean = p != null && datum in p.tage

    fun argusFehlt(p: ArgusProjekt?, datum: String, von: Int, bis: Int): String? = when {
        p == null -> "Kein Argus-Projekt vorhanden."
        von > bis -> "„Von“ muss vor „bis“ liegen."
        datum !in p.tage -> "Für diesen Tag liegt keine Prognose vor."
        else -> null
    }

    /** Legt die Prognose als Paket ab (prüfen, dann übernehmen). */
    @Throws(Exception::class)
    suspend fun argusImportieren(api: Api, p: ArgusProjekt, datum: String, von: Int, bis: Int, top: Int): Verwaltungsantwort = try {
        val zellen = (api.argusImport(p.name, datum, von, bis, top).jsonObject["zellen"] as? JsonPrimitive)?.intOrNull ?: 0
        Verwaltungsantwort(true, "$zellen Zellen als Paket abgelegt. Übernehmen über das Hauptmenü › Pakete.")
    } catch (e: Exception) {
        Verwaltungsantwort(false, e.message ?: "Import fehlgeschlagen.")
    }

    /** Datum als ISO-Text (yyyy-mm-dd) aus Jahr, Monat, Tag. */
    fun isoDatum(jahr: Int, monat: Int, tag: Int): String =
        "$jahr-${monat.toString().padStart(2, '0')}-${tag.toString().padStart(2, '0')}"

    // ── Seiten wie in der bisherigen App ──

    const val ZUGANGSCODE_VERDECKT = "••••••••••"
    const val ZUGANGSCODE_HINWEIS = "Mit diesem Code meldet sich ein neues Gerät einmalig an. Angemeldete Geräte bleiben beim Erneuern verbunden."
    const val GERAETE_HINWEIS = "Sperren trennt das Gerät sofort und entfernt dessen Profil aus der Lage."

    fun angemeldete(stand: LageStand, s: Verwaltungsstand, jetztMs: Long): List<Geraetezeile> = s.geraete.filter { !it.revoked }.map { g ->
        Geraetezeile(g.id, stand.fahnder[g.id]?.data?.spitzname ?: "Ohne Profil",
            "${g.name}, zuletzt ${Format.vor(g.lastSeen, jetztMs)}", g.id == stand.ichId, g.name)
    }

    fun versionText(r: ReleaseInfo): String = "${r.version} (${r.build})"

    fun oepnvText(o: OepnvDienst): String = if (o.linien > 0) "${o.linien} Fahrtrichtungen" else o.fehler ?: "werden geladen"

    @Throws(Exception::class)
    suspend fun sperren(api: Api, id: String): Verwaltungsantwort = versuch("") { api.geraetSperren(id) }

    const val EBENEN_HINWEIS = "Entwürfe sind vorbereitet, aber noch auf keiner Karte zu sehen. „Laden“ zeigt sie allen im Einsatz."
    const val PAKETE_LEER = "Noch keine Pakete in der Bibliothek."
    const val LEEREN_HINWEIS = "Alle Objekte dieser Ebene werden für alle in der Instanz gelöscht. Die Ebene selbst bleibt. Das lässt sich nicht rückgängig machen."

    fun ebenenWieBisher(stand: LageStand): List<Ebenenverwaltung> {
        val anzahl = stand.markierungen.values.groupingBy { it.data.layerId }.eachCount()
        return stand.ebenenSortiert.map { e ->
            val n = anzahl[e.id] ?: 0
            Ebenenverwaltung(
                e.id, e.data.name, "$n Objekte${if (e.data.istLive) "" else ", Entwurf"}",
                when (e.data.art) { "dauerhaft" -> "pin"; "paket" -> "shippingbox"; "argus" -> "chart.bar.xaxis"; else -> "scope" },
                n, e.id != Ebene.DAUERHAFT && n > 0, e.id != Ebene.LAGE && e.id != Ebene.DAUERHAFT, e.data.istLive,
            )
        }
    }

    /** Löscht alle Objekte einer Ebene (nie die dauerhaften Orte); Anzahl der gelöschten. */
    fun leeren(lage: Lage, stand: LageStand, ebeneId: String): Int {
        if (ebeneId == Ebene.DAUERHAFT) return 0
        val ids = stand.markierungen.values.filter { it.data.layerId == ebeneId }.map { it.id }
        ids.forEach { lage.loeschen(Art.Markierung, it) }
        return ids.size
    }

    fun paketeHinweis(stand: LageStand, imPaket: Boolean): String = if (imPaket)
        "Gerade ist ein Paket geöffnet. Zum Importieren zuerst eine Einsatz-Instanz öffnen."
    else "Kopiert alle Objekte des Pakets in „${stand.aktuelleInstanz?.data?.name ?: "diese Instanz"}“. Pakete anlegen und bearbeiten über Instanzen › Pakete."

    fun importText(stand: LageStand): String =
        "Alle Objekte des Pakets werden in „${stand.aktuelleInstanz?.data?.name ?: ""}“ kopiert und sind danach eigenständige Objekte dieser Instanz. Das lässt sich nicht rückgängig machen."

    const val ARGUS_HINWEIS = "Die auffälligsten Prognosezellen eines Tages, z. B. für die Oberflächenfahndung. Sie kommen als Paket unter „Paket vorbereiten“ und lassen sich von dort in einen Einsatz übernehmen."
    const val ARGUS_FEHLT = "Argus Predict ist auf diesem Server nicht eingebunden."

    /** Argus-Prognose als Paket anlegen; Anzahl der Zellen. */
    @Throws(Exception::class)
    suspend fun argusPaket(api: Api, projekt: String, datum: String, von: Int, bis: Int, top: Int): Int =
        (api.argusImport(projekt, datum, von, bis, top).jsonObject["zellen"] as? JsonPrimitive)?.intOrNull ?: 0

    fun argusErgebnis(zellen: Int): String = "$zellen Prognosezellen liegen jetzt als Paket unter „Paket vorbereiten“."

    // ── Lage abschließen ──

    const val ABSCHLUSS_HINWEIS = "Entfernt Markierungen der laufenden Lage, geladene Pakete, Chatnachrichten und Bestreifung. " +
        "Dauerhafte Orte, Profile, Fahrzeuge, Tracker und Chaträume bleiben."

    fun bestreifungZuruecksetzen(lage: Lage): Boolean = lage.kommando("bestreifung.zuruecksetzen")

    fun lageZuruecksetzen(lage: Lage, mitZielen: Boolean): Boolean =
        lage.kommando("lage.zuruecksetzen", buildJsonObject { put("ziele", mitZielen) })

    private suspend fun versuch(erfolg: String, block: suspend () -> Unit): Verwaltungsantwort = try {
        block()
        Verwaltungsantwort(true, erfolg)
    } catch (e: Exception) {
        Verwaltungsantwort(false, e.message ?: "Fehlgeschlagen.")
    }
}
