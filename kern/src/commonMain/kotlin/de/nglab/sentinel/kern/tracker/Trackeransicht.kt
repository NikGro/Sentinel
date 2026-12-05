package de.nglab.sentinel.kern.tracker

import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.modell.Position
import de.nglab.sentinel.kern.modell.Tracker
import de.nglab.sentinel.kern.modell.Versioniert
import de.nglab.sentinel.kern.netz.Api
import de.nglab.sentinel.kern.protokoll.json
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put

@Serializable
data class TrackerNachricht(val ts: Long, val text: String, val richtung: String) {
    val vomGeraet: Boolean get() = richtung == "ein"
}

/** Zustand eines Trackers, so weit er ihn meldet (wie der Server ihn liefert). */
@Serializable
data class TrackerZustand(
    val zuletzt: Long? = null,
    val verbunden: Boolean = false,
    val gps: Boolean? = null,
    val akku: Int? = null,
    val spannung: Double? = null,
    val signal: Int? = null,
    val satelliten: Int? = null,
    val zuendung: Boolean? = null,
    val stromAus: Boolean? = null,
    val alarm: String? = null,
    val statusRoh: String? = null,
    val position: Position? = null,
    val nachrichten: List<TrackerNachricht> = emptyList(),
)

/** Zeile im Zustand: Bezeichnung, Wert, Warnung (rot bzw. orange). */
data class Zustandszeile(val titel: String, val wert: String, val warnung: Boolean = false)

/** Wo der Tracker steckt: Art („Ziel“, „Fahrzeug“, „Markierung“), Name und Id des Objekts. */
data class Trackerzuordnung(val art: String, val name: String, val id: String)

/** Antwort auf einen Befehl: Text für den Hinweis. */
data class Befehlsantwort(val ok: Boolean, val text: String)

/**
 * Tracker in der App (gleich in iOS, Android und Web): Liste mit Kurzstand, Zustand, Befehle über die
 * Datenverbindung (nur SinoTrack), Zuordnungen und letzte Nachrichten. SMS-Befehle gibt es bewusst nicht mehr.
 */
object Trackeransicht {
    /** Sendeintervalle in Sekunden, wie sie SinoTrack-Geräte annehmen. */
    val intervalle: List<Int> = listOf(10, 20, 30, 60, 120, 300, 600)

    fun intervallText(sekunden: Int): String = if (sekunden < 60) "$sekunden s" else "${sekunden / 60} min"

    fun anbieterTitel(t: Tracker): String = if (t.anbieter == "paj") "PAJ" else "SinoTrack"

    fun nimmtBefehle(t: Tracker): Boolean = t.anbieter == "sinotrack"

    fun sortiert(stand: LageStand): List<Versioniert<Tracker>> = stand.tracker.values.sortedBy { it.data.name.lowercase() }

    /** Untertitel in der Liste: Anbieter, Kennung, Zuordnung, letzte Position. */
    fun kurzstand(stand: LageStand, t: Versioniert<Tracker>, jetztMs: Long): String {
        val zu = zuordnungen(stand, t.id).firstOrNull()?.let { "${it.art} ${it.name}" } ?: "nicht zugeordnet"
        val pos = stand.trackerPositionen[t.id]?.let { "Position ${Format.vor(it.ts, jetztMs)}" } ?: "noch keine Position"
        return "${anbieterTitel(t.data)} ${t.data.kennung}, $zu, $pos"
    }

    /** Gilt als aktiv, wenn die letzte Position jünger als 10 Minuten ist. */
    fun aktiv(stand: LageStand, id: String, jetztMs: Long): Boolean =
        stand.trackerPositionen[id]?.let { jetztMs - it.ts < 10 * 60_000 } ?: false

    fun zuordnungen(stand: LageStand, trackerId: String): List<Trackerzuordnung> = buildList {
        stand.zieleSortiert.filter { it.data.trackerId == trackerId }.forEach { add(Trackerzuordnung("Ziel", it.data.anzeigename, it.id)) }
        stand.fahrzeuge.values.filter { it.data.trackerId == trackerId }.sortedBy { it.data.funkrufname }
            .forEach { add(Trackerzuordnung("Fahrzeug", it.data.funkrufname, it.id)) }
        stand.markierungen.values.filter { it.data.trackerId == trackerId }
            .forEach { add(Trackerzuordnung("Markierung", it.data.titel.ifBlank { de.nglab.sentinel.kern.karte.Formen.titel(it.data.typ) }, it.id)) }
    }

    fun zeilen(t: Tracker, z: TrackerZustand, jetztMs: Long): List<Zustandszeile> = buildList {
        if (nimmtBefehle(t)) add(Zustandszeile("Verbindung", if (z.verbunden) "Meldet sich" else "Keine Meldung seit 2 Min.", !z.verbunden))
        add(Zustandszeile("Letzter Kontakt", z.zuletzt?.let { "${Format.uhrzeit(it)}, ${Format.vor(it, jetztMs)}" } ?: "noch keiner"))
        z.position?.let { p ->
            add(Zustandszeile("Letzte Position", Format.vor(p.ts, jetztMs)))
            p.spd?.let { add(Zustandszeile("Geschwindigkeit", Format.kmh(it))) }
        }
        z.gps?.let { add(Zustandszeile("GPS", if (it) "Empfang" else "Kein Empfang", !it)) }
        z.akku?.let { a ->
            val volt = z.spannung?.let { " (${(kotlin.math.round(it * 10) / 10).toString().replace(".", ",")} V)" } ?: ""
            add(Zustandszeile("Akku", "$a %$volt", a < 20))
        }
        z.signal?.let { add(Zustandszeile("Mobilfunk", "$it %")) }
        z.satelliten?.let { add(Zustandszeile("Satelliten", "$it")) }
        z.zuendung?.let { add(Zustandszeile("Zündung", if (it) "An" else "Aus")) }
        z.stromAus?.let { add(Zustandszeile("Stromversorgung", if (it) "Unterbrochen (Akku)" else "Angeschlossen", it)) }
        z.alarm?.let { add(Zustandszeile("Alarm", it, true)) }
        z.statusRoh?.let { add(Zustandszeile("Statuswort", it)) }
    }

    fun zustandHinweis(t: Tracker): String = if (nimmtBefehle(t))
        "Akku, Empfang und Satelliten melden SinoTrack-Geräte in eigenen Statusnachrichten, Zündung und Stromversorgung im Statuswort. Nicht jedes Modell meldet alles."
    else "PAJ meldet Position und, je nach Gerät, den Akkustand über das PAJ-Portal. Einstellungen im PAJ-Portal."

    fun nachrichtTitel(n: TrackerNachricht): String = "${if (n.vomGeraet) "Vom Gerät" else "An das Gerät"}, ${Format.uhrzeit(n.ts)}"

    /** Vorlage für eigene Befehle im H02-Format. */
    fun befehlVorlage(t: Tracker): String = "*HQ,${t.kennung},…#"

    fun eigenerBefehlGueltig(t: Tracker, text: String): Boolean {
        val s = text.trim()
        return s.length in 5..200 && s.startsWith("*HQ,${t.kennung},") && s.endsWith("#") && s.all { it.code in 0x20..0x7E }
    }

    fun befehlHinweis(empfang: Boolean): String = if (empfang)
        "Geht sofort raus, wenn der Tracker verbunden ist, sonst mit seiner nächsten Meldung. Eigene Befehle im H02-Format aus der Anleitung des Geräts. Die Motorsperre ist bewusst nicht enthalten."
    else "Der Tracker-Empfang ist auf dem Server abgeschaltet."

    /** Zustand laden; `null`, wenn der Server nicht antwortet. Zweiter Wert: Empfang auf dem Server an. */
    @Throws(Exception::class)
    suspend fun laden(api: Api, id: String): TrackerZustandMitEmpfang? = runCatching {
        val o = api.trackerZustand(id).jsonObject
        TrackerZustandMitEmpfang(
            json.decodeFromJsonElement(TrackerZustand.serializer(), o["status"]!!),
            (o["empfang"] as? JsonPrimitive)?.booleanOrNull ?: false,
        )
    }.getOrNull()

    @Throws(Exception::class)
    suspend fun intervallSenden(api: Api, id: String, sekunden: Int): Befehlsantwort =
        senden(api, id, buildJsonObject { put("art", "intervall"); put("sekunden", sekunden) })

    @Throws(Exception::class)
    suspend fun scharf(api: Api, id: String, an: Boolean): Befehlsantwort =
        senden(api, id, buildJsonObject { put("art", if (an) "scharf" else "unscharf") })

    @Throws(Exception::class)
    suspend fun eigenerBefehl(api: Api, id: String, text: String): Befehlsantwort =
        senden(api, id, buildJsonObject { put("art", "eigen"); put("text", text.trim()) })

    private suspend fun senden(api: Api, id: String, befehl: kotlinx.serialization.json.JsonObject): Befehlsantwort = try {
        val sofort = (api.trackerBefehl(id, befehl).jsonObject["sofort"] as? JsonPrimitive)?.booleanOrNull ?: false
        Befehlsantwort(true, if (sofort) "Befehl gesendet." else "Der Tracker ist gerade nicht verbunden; der Befehl geht mit seiner nächsten Meldung raus.")
    } catch (e: Exception) {
        Befehlsantwort(false, e.message ?: "Befehl konnte nicht gesendet werden.")
    }

    // ── Liste „GPS-Tracker“ wie bisher ──

    const val LEER = "Noch kein Tracker angelegt."
    const val LISTE_HINWEIS = "Antippen oder „Bearbeiten“ zeigt Zustand, Einstellungen und Befehle. Zugeordnet werden Tracker beim Ziel, beim Fahrzeug oder bei einem Marker."
    const val PAJ_ANLEGEN_HINWEIS = "Jeder PAJ-Tracker gehört zu einem PAJ-Konto, meist dem des Fahnders. Die Zugangsdaten gelten nur für diesen Tracker und werden verschlüsselt auf dem Server gespeichert. Vorher wird geprüft, ob das Gerät zu diesem Konto gehört."
    const val SINOTRACK_HINWEIS = "Die Tracker senden direkt an den eigenen Server, ohne Hersteller-Server. Voraussetzung ist die Portweiterleitung am Router."
    const val PAJ_PORTAL_HINWEIS = "PAJ-Tracker melden sich nur beim Hersteller; Sentinel holt die Positionen dort alle 20 Sekunden ab. Die Zugangsdaten werden verschlüsselt auf dem Server gespeichert."

    /** Zweite Zeile: Anbieter, Kennung und ggf. das PAJ-Konto. */
    fun untertitel(t: Tracker): String = "${anbieterTitel(t)}, ${t.kennung}" + (t.kontoEmail.takeIf { it.isNotBlank() }?.let { " · $it" } ?: "")

    fun positionZeile(stand: LageStand, id: String, jetztMs: Long): String =
        stand.trackerPositionen[id]?.let { "Letzte Position ${Format.vor(it.ts, jetztMs)}" } ?: "Noch keine Position empfangen"

    /** Kurzzustand in der Liste: Verbindung (nur SinoTrack), Akku, fehlendes GPS, Alarm. */
    fun marken(t: Tracker, z: TrackerZustand): List<Statusmarke> = buildList {
        if (nimmtBefehle(t)) add(Statusmarke(if (z.verbunden) "Meldet sich" else "Offline", if (z.verbunden) "circle.fill" else "circle", if (z.verbunden) "gruen" else "grau"))
        z.akku?.let { a ->
            val symbol = when {
                a < 13 -> "battery.0percent"
                a < 38 -> "battery.25percent"
                a < 63 -> "battery.50percent"
                a < 88 -> "battery.75percent"
                else -> "battery.100percent"
            }
            add(Statusmarke("$a %", symbol, if (a < 20) "rot" else "grau"))
        }
        if (z.gps == false) add(Statusmarke("Kein GPS", "location.slash", "orange"))
        z.alarm?.let { add(Statusmarke(it, "exclamationmark.triangle.fill", "orange")) }
    }

    /** Zustand aller Tracker für die Liste; `null`, wenn der Server nicht antwortet. */
    @Throws(Exception::class)
    suspend fun alleLaden(api: Api): Map<String, TrackerZustand>? = runCatching {
        json.decodeFromJsonElement(MapSerializer(String.serializer(), TrackerZustand.serializer()), api.trackerZustaende().jsonObject["status"]!!)
    }.getOrNull()

    fun kennungFeld(anbieter: String): String = if (anbieter == "paj") "Geräte-ID im PAJ-Portal" else "Geräte-ID (auf dem Tracker)"

    fun kannAnlegen(name: String, anbieter: String, kennung: String, email: String, passwort: String): Boolean {
        if (name.isBlank()) return false
        val k = kennung.trim()
        return if (anbieter == "paj") Regex("[0-9]{1,15}").matches(k) && email.contains("@") && passwort.isNotEmpty()
        else Regex("[0-9A-Za-z-]{4,32}").matches(k)
    }

    fun neu(name: String, anbieter: String, kennung: String): Tracker = Tracker(name = name.trim().take(60), anbieter = anbieter, kennung = kennung.trim())

    /** PAJ-Tracker mit eigenem Konto: der Server prüft das Konto und legt ihn erst dann an. */
    @Throws(Exception::class)
    suspend fun pajAnlegen(api: Api, id: String, name: String, kennung: String, email: String, passwort: String): Befehlsantwort = try {
        api.pajTrackerAnlegen(id, name.trim().take(60), kennung.trim(), email.trim(), passwort)
        Befehlsantwort(true, "")
    } catch (e: Exception) {
        Befehlsantwort(false, e.message ?: "Anlegen fehlgeschlagen.")
    }

    /** Name ändern (getrimmt, höchstens 60 Zeichen); `null`, wenn leer. */
    fun umbenannt(t: Tracker, name: String): Tracker? = name.trim().take(60).takeIf { it.isNotEmpty() }?.let { t.copy(name = it) }
}

/** Kurzzustand in der Trackerliste: Text, Symbol und Farbe (gruen, grau, rot, orange). */
data class Statusmarke(val text: String, val symbol: String, val farbe: String)

data class TrackerZustandMitEmpfang(val zustand: TrackerZustand, val empfang: Boolean)
