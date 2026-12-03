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
import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.modell.Art
import de.nglab.sentinel.kern.tracker.TrackerZustandMitEmpfang
import de.nglab.sentinel.kern.tracker.Trackeransicht
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Tracker unter Mehr: Liste mit Kurzstand (Regeln im Kern, gleich auf iOS und im Web). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TrackerListe(stand: LageStand, zurueck: () -> Unit, oeffnen: (String) -> Unit) {
    BackHandler(onBack = zurueck)
    var jetzt by remember { mutableStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) { while (true) { delay(15_000); jetzt = System.currentTimeMillis() } }
    Column(Modifier.fillMaxSize()) {
        TopAppBar(
            title = { Text("Tracker") },
            navigationIcon = { IconButton(onClick = zurueck) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Zurück") } },
        )
        val liste = Trackeransicht.sortiert(stand)
        if (liste.isEmpty()) {
            Text(
                "Noch kein Tracker angelegt. Tracker werden in Sentinel Web angelegt oder unter Verwaltung übernommen.",
                color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(16.dp),
            )
        }
        LazyColumn {
            items(liste, key = { it.id }) { t ->
                ListItem(
                    leadingContent = {
                        val aktiv = Trackeransicht.aktiv(stand, t.id, jetzt)
                        Box(Modifier.size(10.dp).background(if (aktiv) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outlineVariant, CircleShape))
                    },
                    headlineContent = { Text(t.data.name) },
                    supportingContent = { Text(Trackeransicht.kurzstand(stand, t, jetzt)) },
                    modifier = Modifier.clickable { oeffnen(t.id) },
                )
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
