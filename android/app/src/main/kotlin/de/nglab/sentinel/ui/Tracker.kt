package de.nglab.sentinel.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import de.nglab.sentinel.AppModell
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.filled.Battery2Bar
import androidx.compose.material.icons.filled.Battery4Bar
import androidx.compose.material.icons.filled.Battery6Bar
import androidx.compose.material.icons.filled.BatteryFull
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Circle
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.LocationOff
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.lage.Lage
import de.nglab.sentinel.kern.lage.PajGeraet
import de.nglab.sentinel.kern.lage.Verwaltungsantwort
import de.nglab.sentinel.kern.lage.Verwaltungsstand
import de.nglab.sentinel.kern.lage.Zentrale
import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.modell.Art
import de.nglab.sentinel.kern.tracker.TrackerZustandMitEmpfang
import de.nglab.sentinel.kern.tracker.Trackeransicht
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * „GPS-Tracker“ wie auf iOS: Liste mit Zustand und Menü (Bearbeiten, Umbenennen, Löschen), Anlegen (SinoTrack oder PAJ
 * mit Konto), SinoTrack-Empfang mit unbekannten Geräten und das PAJ-Portal (Regeln und Texte im Kern).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TrackerListe(modell: AppModell, stand: LageStand, zurueck: () -> Unit, oeffnen: (String) -> Unit) {
    BackHandler(onBack = zurueck)
    val scope = rememberCoroutineScope()
    var jetzt by remember { mutableStateOf(System.currentTimeMillis()) }
    var zustaende by remember { mutableStateOf<Map<String, de.nglab.sentinel.kern.tracker.TrackerZustand>>(emptyMap()) }
    var v by remember { mutableStateOf<Verwaltungsstand?>(null) }
    var hinweis by remember { mutableStateOf<String?>(null) }
    var beschaeftigt by remember { mutableStateOf(false) }
    var menue by remember { mutableStateOf<String?>(null) }
    var umbenennen by remember { mutableStateOf<de.nglab.sentinel.kern.modell.Versioniert<de.nglab.sentinel.kern.modell.Tracker>?>(null) }
    var neuerName by remember { mutableStateOf("") }
    var name by remember { mutableStateOf("") }
    var anbieter by remember { mutableStateOf("sinotrack") }
    var kennung by remember { mutableStateOf("") }
    var email by remember { mutableStateOf("") }
    var passwort by remember { mutableStateOf("") }
    var pajEmail by remember { mutableStateOf("") }
    var pajPasswort by remember { mutableStateOf("") }
    var pajGeraete by remember { mutableStateOf<List<PajGeraet>>(emptyList()) }
    val ta = Trackeransicht

    suspend fun laden() { modell.api?.let { api -> Zentrale.laden(api)?.let { v = it } ?: run { hinweis = "Verwaltung nicht erreichbar." } } }
    fun ausfuehren(block: suspend (de.nglab.sentinel.kern.netz.Api) -> Verwaltungsantwort, danach: () -> Unit = {}) {
        val api = modell.api ?: return
        scope.launch {
            beschaeftigt = true
            val antwort = runCatching { block(api) }.getOrNull()
            beschaeftigt = false
            if (antwort?.ok != true) hinweis = antwort?.text ?: "Fehlgeschlagen."
            danach()
            laden()
        }
    }
    fun hinzufuegen(t: de.nglab.sentinel.kern.modell.Tracker) {
        modell.lage.setzen(Art.Tracker, Lage.neueId(), t)
        scope.launch { delay(500); laden() }
    }
    LaunchedEffect(Unit) { laden() }
    LaunchedEffect(Unit) {
        // Zustand der Tracker (Akku, Verbindung) laufend aktualisieren.
        while (true) {
            modell.api?.let { api -> ta.alleLaden(api)?.let { zustaende = it } }
            jetzt = System.currentTimeMillis()
            delay(15_000)
        }
    }

    Column(Modifier.fillMaxSize()) {
        TopAppBar(
            title = { Text("GPS-Tracker") },
            navigationIcon = { IconButton(onClick = zurueck) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Zurück") } },
        )
        val liste = ta.sortiert(stand)
        LazyColumn(contentPadding = PaddingValues(bottom = 40.dp)) {
            item { Kopf("Tracker") }
            if (liste.isEmpty()) item { Text(ta.LEER, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) }
            items(liste, key = { it.id }) { t ->
                ListItem(
                    headlineContent = { Text(t.data.name, fontWeight = FontWeight.SemiBold) },
                    supportingContent = {
                        Column {
                            Text(ta.untertitel(t.data), fontFamily = FontFamily.Monospace, style = MaterialTheme.typography.labelMedium)
                            Text(ta.positionZeile(stand, t.id, jetzt), style = MaterialTheme.typography.labelMedium)
                            zustaende[t.id]?.let { z -> StatusZeile(ta.marken(t.data, z)) }
                        }
                    },
                    trailingContent = {
                        Box {
                            IconButton(onClick = { menue = t.id }) { Icon(Icons.Filled.MoreVert, "Mehr") }
                            DropdownMenu(expanded = menue == t.id, onDismissRequest = { menue = null }) {
                                DropdownMenuItem(text = { Text("Bearbeiten") }, leadingIcon = { Icon(Icons.Filled.Tune, null) }, onClick = { menue = null; oeffnen(t.id) })
                                DropdownMenuItem(text = { Text("Umbenennen") }, leadingIcon = { Icon(Icons.Filled.Edit, null) }, onClick = { menue = null; neuerName = t.data.name; umbenennen = t })
                                DropdownMenuItem(
                                    text = { Text("Löschen", color = MaterialTheme.colorScheme.error) },
                                    leadingIcon = { Icon(Icons.Filled.Delete, null, tint = MaterialTheme.colorScheme.error) },
                                    onClick = { menue = null; modell.lage.loeschen(Art.Tracker, t.id) },
                                )
                            }
                        }
                    },
                    modifier = Modifier.clickable { oeffnen(t.id) },
                )
            }
            item { Fuss(ta.LISTE_HINWEIS) }

            item { Kopf("Tracker anlegen") }
            item {
                Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(name, { name = it }, placeholder = { Text("Name, z. B. ST-901 Nr. 3") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                    SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
                        val optionen = listOf("sinotrack" to "SinoTrack (direkt)", "paj" to "PAJ")
                        optionen.forEachIndexed { i, (k, t) ->
                            SegmentedButton(anbieter == k, { anbieter = k }, SegmentedButtonDefaults.itemShape(i, optionen.size)) { Text(t) }
                        }
                    }
                    OutlinedTextField(
                        kennung, { kennung = it }, placeholder = { Text(ta.kennungFeld(anbieter)) }, singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = if (anbieter == "paj") KeyboardType.Number else KeyboardType.Ascii, autoCorrectEnabled = false),
                        modifier = Modifier.fillMaxWidth(),
                    )
                    if (anbieter == "paj") {
                        OutlinedTextField(email, { email = it }, placeholder = { Text("E-Mail des PAJ-Kontos") }, singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email), modifier = Modifier.fillMaxWidth())
                        OutlinedTextField(passwort, { passwort = it }, placeholder = { Text("Passwort des PAJ-Kontos") }, singleLine = true,
                            visualTransformation = PasswordVisualTransformation(), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password), modifier = Modifier.fillMaxWidth())
                    }
                    FilledTonalButton(
                        onClick = {
                            if (anbieter == "paj") {
                                val n = name; val k = kennung; val e = email; val pw = passwort
                                ausfuehren({ api -> ta.pajAnlegen(api, Lage.neueId(), n, k, e, pw).let { Verwaltungsantwort(it.ok, it.text) } }) {
                                    // Nur bei Erfolg leeren; der Hinweis zeigt sonst den Fehler.
                                    if (hinweis == null) { name = ""; kennung = ""; passwort = "" }
                                }
                            } else {
                                hinzufuegen(ta.neu(name, anbieter, kennung)); name = ""; kennung = ""
                            }
                        },
                        enabled = ta.kannAnlegen(name, anbieter, kennung, email, passwort) && !beschaeftigt,
                    ) { if (beschaeftigt) CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp) else Text(if (anbieter == "paj") "Prüfen und anlegen" else "Anlegen") }
                }
            }
            if (anbieter == "paj") item { Fuss(ta.PAJ_ANLEGEN_HINWEIS) }

            v?.let { s ->
                item { Kopf("SinoTrack direkt") }
                if (s.tracker.h02Port > 0) {
                    item {
                        val host = runCatching { java.net.URI(modell.zugang.value?.server ?: "").host }.getOrNull() ?: "Server"
                        ListItem(headlineContent = { Text("Empfang") }, trailingContent = { Text("$host, Port ${s.tracker.h02Port}") })
                    }
                    items(s.tracker.unbekannt, key = { "u" + it.kennung }) { u ->
                        ListItem(
                            headlineContent = { Text(u.kennung, fontFamily = FontFamily.Monospace) },
                            supportingContent = { Text("hat sich gemeldet, ${Format.vor(u.zuletzt, jetzt)}") },
                            trailingContent = { OutlinedButton(onClick = { hinzufuegen(Zentrale.sinotrackTracker(u)) }) { Text("Übernehmen") } },
                        )
                    }
                } else {
                    item { Text("Der Tracker-Empfang ist auf diesem Server abgeschaltet.", color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) }
                }
                item { Fuss(ta.SINOTRACK_HINWEIS) }

                item { Kopf("PAJ-Portal") }
                if (s.tracker.paj.aktiv) {
                    item {
                        Row(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Icon(Icons.Filled.CheckCircle, null, tint = Color(0xFF34C759))
                            Text("Verbunden", color = Color(0xFF34C759))
                        }
                    }
                    s.tracker.paj.fehler?.let { f -> item { Text("Letzter Fehler: $f", color = MaterialTheme.colorScheme.error, modifier = Modifier.padding(horizontal = 16.dp)) } }
                    item {
                        TextButton(onClick = {
                            modell.api?.let { api -> scope.launch { Zentrale.pajGeraete(api)?.let { pajGeraete = it } ?: run { hinweis = "Geräte konnten nicht abgerufen werden." } } }
                        }, modifier = Modifier.padding(horizontal = 8.dp)) { Text("Geräte abrufen") }
                    }
                    items(pajGeraete, key = { "p" + it.kennung }) { g ->
                        ListItem(
                            headlineContent = { Text(g.name) },
                            supportingContent = { Text(g.kennung, fontFamily = FontFamily.Monospace) },
                            trailingContent = { if (Zentrale.pajNeu(stand, listOf(g)).isNotEmpty()) OutlinedButton(onClick = { hinzufuegen(Zentrale.pajTracker(g)) }) { Text("Übernehmen") } },
                        )
                    }
                    item {
                        TextButton(onClick = { ausfuehren({ Zentrale.pajTrennen(it) }) }, modifier = Modifier.padding(horizontal = 8.dp)) {
                            Text("Zugang entfernen", color = MaterialTheme.colorScheme.error)
                        }
                    }
                } else {
                    item {
                        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            OutlinedTextField(pajEmail, { pajEmail = it }, placeholder = { Text("E-Mail des PAJ-Kontos") }, singleLine = true,
                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email), modifier = Modifier.fillMaxWidth())
                            OutlinedTextField(pajPasswort, { pajPasswort = it }, placeholder = { Text("Passwort") }, singleLine = true,
                                visualTransformation = PasswordVisualTransformation(), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password), modifier = Modifier.fillMaxWidth())
                            FilledTonalButton(
                                onClick = { val e = pajEmail; val pw = pajPasswort; ausfuehren({ Zentrale.pajVerbinden(it, e, pw) }) { pajPasswort = "" } },
                                enabled = pajEmail.isNotEmpty() && pajPasswort.isNotEmpty(),
                            ) { Text("Verbinden") }
                        }
                    }
                }
                item { Fuss(ta.PAJ_PORTAL_HINWEIS) }
            }
        }
    }

    hinweis?.let { AlertDialog(onDismissRequest = { hinweis = null }, title = { Text("Hinweis") }, text = { Text(it) }, confirmButton = { TextButton(onClick = { hinweis = null }) { Text("OK") } }) }
    umbenennen?.let { t ->
        AlertDialog(
            onDismissRequest = { umbenennen = null },
            title = { Text("Tracker umbenennen") },
            text = { OutlinedTextField(neuerName, { neuerName = it }, placeholder = { Text("Name") }, singleLine = true) },
            confirmButton = {
                TextButton(onClick = { ta.umbenannt(t.data, neuerName)?.let { modell.lage.setzen(Art.Tracker, t.id, it) }; umbenennen = null }) { Text("Sichern") }
            },
            dismissButton = { TextButton(onClick = { umbenennen = null }) { Text("Abbrechen") } },
        )
    }
}

/** Kurzer Zustand eines Trackers in der Liste: Verbindung, Akku, GPS, Alarm. */
@Composable
private fun StatusZeile(marken: List<de.nglab.sentinel.kern.tracker.Statusmarke>) {
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
        for (m in marken) {
            val farbe = when (m.farbe) {
                "gruen" -> Color(0xFF34C759)
                "rot" -> MaterialTheme.colorScheme.error
                "orange" -> Color(0xFFFF9500)
                else -> MaterialTheme.colorScheme.onSurfaceVariant
            }
            val bild = when {
                m.symbol == "circle.fill" -> Icons.Filled.Circle
                m.symbol == "circle" -> Icons.Outlined.Circle
                m.symbol.startsWith("battery.0") || m.symbol.startsWith("battery.25") -> Icons.Filled.Battery2Bar
                m.symbol.startsWith("battery.50") -> Icons.Filled.Battery4Bar
                m.symbol.startsWith("battery.75") -> Icons.Filled.Battery6Bar
                m.symbol.startsWith("battery") -> Icons.Filled.BatteryFull
                m.symbol == "location.slash" -> Icons.Filled.LocationOff
                else -> Icons.Filled.Warning
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                Icon(bild, null, Modifier.size(12.dp), tint = farbe)
                Text(m.text, color = farbe, style = MaterialTheme.typography.labelSmall, maxLines = 1)
            }
        }
    }
}

/** Ein Tracker: Zustand (alle 5 s nachgeladen), Gerät, Zuordnung, Befehle (SinoTrack), letzte Nachrichten, Löschen. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TrackerDetail(modell: AppModell, stand: LageStand, id: String, zurueck: () -> Unit) {
    BackHandler(onBack = zurueck)
    val tracker = stand.tracker[id]
    val scope = rememberCoroutineScope()
    var zustand by remember { mutableStateOf<TrackerZustandMitEmpfang?>(null) }
    var jetzt by remember { mutableStateOf(System.currentTimeMillis()) }
    var name by remember(id) { mutableStateOf(tracker?.data?.name ?: "") }
    var intervall by remember(id) { mutableStateOf(tracker?.data?.intervall ?: 30) }
    var eigener by remember { mutableStateOf("") }
    var beschaeftigt by remember { mutableStateOf(false) }
    var hinweis by remember { mutableStateOf<String?>(null) }
    var loeschen by remember { mutableStateOf(false) }

    suspend fun neuLaden() {
        modell.api?.let { api -> Trackeransicht.laden(api, id)?.let { zustand = it } }
        jetzt = System.currentTimeMillis()
    }
    LaunchedEffect(id) { while (true) { neuLaden(); delay(5_000) } }
    fun senden(befehl: suspend (de.nglab.sentinel.kern.netz.Api) -> de.nglab.sentinel.kern.tracker.Befehlsantwort) {
        val api = modell.api ?: return
        beschaeftigt = true
        scope.launch {
            hinweis = befehl(api).text
            beschaeftigt = false
            neuLaden()
        }
    }

    Column(Modifier.fillMaxSize()) {
        TopAppBar(
            title = { Text(tracker?.data?.name ?: "Tracker") },
            navigationIcon = { IconButton(onClick = zurueck) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Zurück") } },
        )
        if (tracker == null) {
            Text("Tracker wurde entfernt.", color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(16.dp))
            return@Column
        }
        val t = tracker.data
        LazyColumn(Modifier.fillMaxSize(), contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 32.dp)) {
            item { Kopf("Zustand") }
            val z = zustand
            if (z == null) item { LinearProgressIndicator(Modifier.fillMaxWidth().padding(16.dp)) }
            else items(Trackeransicht.zeilen(t, z.zustand, jetzt)) { zeile ->
                ListItem(
                    headlineContent = { Text(zeile.titel) },
                    trailingContent = {
                        Text(
                            zeile.wert,
                            color = if (zeile.warnung) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant,
                            fontFamily = if (zeile.titel == "Statuswort") FontFamily.Monospace else null,
                        )
                    },
                )
            }
            item { Fuss(Trackeransicht.zustandHinweis(t)) }

            item { Kopf("Gerät") }
            item {
                Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(name, { name = it }, label = { Text("Name") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                    if (name.trim() != t.name) {
                        val neu = Trackeransicht.umbenannt(t, name)
                        FilledTonalButton(onClick = { neu?.let { modell.lage.setzen(Art.Tracker, id, it) } }, enabled = neu != null) { Text("Änderungen sichern") }
                    }
                }
            }
            item { ListItem(headlineContent = { Text("Anbieter") }, trailingContent = { Text(Trackeransicht.anbieterTitel(t)) }) }
            item {
                ListItem(
                    headlineContent = { Text("Kennung") },
                    trailingContent = { SelectionContainer { Text(t.kennung, fontFamily = FontFamily.Monospace) } },
                )
            }
            if (t.kontoEmail.isNotBlank()) item { ListItem(headlineContent = { Text("PAJ-Konto") }, trailingContent = { Text(t.kontoEmail) }) }

            item { Kopf("Zugeordnet") }
            val zu = Trackeransicht.zuordnungen(stand, id)
            if (zu.isEmpty()) item { Fuss("Keinem Ziel, Fahrzeug oder keiner Markierung zugeordnet.") }
            items(zu) { ListItem(headlineContent = { Text(it.name) }, supportingContent = { Text(it.art) }) }
            item { Fuss("Zuordnen beim Ziel (Standortquelle), beim Fahrzeug oder bei der Markierung.") }

            if (Trackeransicht.nimmtBefehle(t)) {
                val empfang = z?.empfang ?: true
                item { Kopf("Befehle über die Datenverbindung") }
                item {
                    Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("Sendeintervall", style = MaterialTheme.typography.titleSmall)
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                            Box(Modifier.weight(1f)) {
                                Auswahl("Intervall", Trackeransicht.intervalle.map { it to Trackeransicht.intervallText(it) }, intervall) { intervall = it }
                            }
                            FilledTonalButton(onClick = { senden { Trackeransicht.intervallSenden(it, id, intervall) } }, enabled = empfang && !beschaeftigt) { Text("Senden") }
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            OutlinedButton(onClick = { senden { Trackeransicht.scharf(it, id, true) } }, enabled = empfang && !beschaeftigt, modifier = Modifier.weight(1f)) { Text("Alarm scharf") }
                            OutlinedButton(onClick = { senden { Trackeransicht.scharf(it, id, false) } }, enabled = empfang && !beschaeftigt, modifier = Modifier.weight(1f)) { Text("Alarm unscharf") }
                        }
                        OutlinedTextField(
                            eigener, { eigener = it }, label = { Text("Eigener Befehl") }, placeholder = { Text(Trackeransicht.befehlVorlage(t)) },
                            textStyle = MaterialTheme.typography.bodyMedium.copy(fontFamily = FontFamily.Monospace), modifier = Modifier.fillMaxWidth(),
                        )
                        FilledTonalButton(
                            onClick = { senden { Trackeransicht.eigenerBefehl(it, id, eigener) } },
                            enabled = empfang && !beschaeftigt && Trackeransicht.eigenerBefehlGueltig(t, eigener),
                        ) { Text("Eigenen Befehl senden") }
                    }
                }
                item { Fuss(Trackeransicht.befehlHinweis(empfang)) }
            }

            val nachrichten = z?.zustand?.nachrichten.orEmpty()
            if (nachrichten.isNotEmpty()) {
                item { Kopf("Letzte Nachrichten") }
                items(nachrichten) { n ->
                    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
                        Text(
                            Trackeransicht.nachrichtTitel(n), style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold,
                            color = if (n.vomGeraet) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.primary,
                        )
                        SelectionContainer { Text(n.text, style = MaterialTheme.typography.bodySmall, fontFamily = FontFamily.Monospace) }
                    }
                }
                item { Fuss("Rohdaten, wie sie am Server ankommen; nur bis zum nächsten Neustart des Servers.") }
            }

            item { HorizontalDivider(Modifier.padding(vertical = 8.dp)) }
            item {
                TextButton(onClick = { loeschen = true }, modifier = Modifier.padding(horizontal = 8.dp)) { Text("Tracker löschen", color = MaterialTheme.colorScheme.error) }
            }
            item { Fuss("Ziele an diesem Tracker bleiben an seiner letzten Position stehen.") }
        }
    }

    hinweis?.let {
        AlertDialog(onDismissRequest = { hinweis = null }, text = { Text(it) }, confirmButton = { TextButton(onClick = { hinweis = null }) { Text("OK") } })
    }
    if (loeschen) {
        AlertDialog(
            onDismissRequest = { loeschen = false },
            title = { Text("Tracker löschen?") },
            text = { Text("Ziele an diesem Tracker bleiben an seiner letzten Position stehen.") },
            confirmButton = { TextButton(onClick = { loeschen = false; modell.lage.loeschen(Art.Tracker, id); zurueck() }) { Text("Löschen", color = MaterialTheme.colorScheme.error) } },
            dismissButton = { TextButton(onClick = { loeschen = false }) { Text("Abbrechen") } },
        )
    }
}

@Composable
private fun Kopf(titel: String) {
    Text(titel, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 20.dp, bottom = 4.dp))
}

@Composable
private fun Fuss(text: String) {
    Text(text, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp))
}
