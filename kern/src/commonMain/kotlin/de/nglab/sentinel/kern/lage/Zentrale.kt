package de.nglab.sentinel.kern.lage

import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.modell.Ebene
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
