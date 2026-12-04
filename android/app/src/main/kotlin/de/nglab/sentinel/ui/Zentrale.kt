package de.nglab.sentinel.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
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
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.rememberDatePickerState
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
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import de.nglab.sentinel.AppModell
import de.nglab.sentinel.kern.lage.Geraet
import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.lage.Lage
import de.nglab.sentinel.kern.lage.PajGeraet
import de.nglab.sentinel.kern.lage.Verwaltungsantwort
import de.nglab.sentinel.kern.lage.Verwaltungsstand
import de.nglab.sentinel.kern.lage.Zentrale
import de.nglab.sentinel.kern.modell.Art
import de.nglab.sentinel.kern.netz.Api
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset

/**
 * Verwaltung unter Mehr (wie in Sentinel Web, Regeln im Kern, gleich auf iOS): Geräte und Zugangscode, Tracker
 * übernehmen, Ebenen, Argus-Import, Lage abschließen.
 */
/** Teile der Verwaltung, wie auf iOS je eine eigene Seite. */
enum class ZentraleTeil(val titel: String) { Geraete("Geräte und Zugangscode"), Ebenen("Ebenen und Pakete"), Argus("Argus Predict") }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ZentraleAnsicht(modell: AppModell, stand: LageStand, teil: ZentraleTeil = ZentraleTeil.Geraete, zurueck: () -> Unit) {
    BackHandler(onBack = zurueck)
    val scope = rememberCoroutineScope()
    var s by remember { mutableStateOf<Verwaltungsstand?>(null) }
    var fehler by remember { mutableStateOf(false) }
    var hinweis by remember { mutableStateOf<String?>(null) }
    var sperren by remember { mutableStateOf<Geraet?>(null) }
    var pajGeraete by remember { mutableStateOf<List<PajGeraet>?>(null) }
    var email by remember { mutableStateOf("") }
    var passwort by remember { mutableStateOf("") }
    var mitZielen by remember { mutableStateOf(false) }
    var abschliessen by remember { mutableStateOf(false) }
    var loeschen by remember { mutableStateOf<String?>(null) }
    val jetzt = System.currentTimeMillis()

    suspend fun neuLaden() {
        val api = modell.api ?: return
        val neu = Zentrale.laden(api)
        fehler = neu == null
        if (neu != null) s = neu
    }
    LaunchedEffect(Unit) { neuLaden() }
    fun aktion(block: suspend (Api) -> Verwaltungsantwort) {
        val api = modell.api ?: return
        scope.launch { hinweis = block(api).text; neuLaden() }
    }

    Column(Modifier.fillMaxSize()) {
        TopAppBar(
            title = { Text(teil.titel) },
            navigationIcon = { IconButton(onClick = zurueck) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Zurück") } },
        )
        val st = s
        if (st == null) {
            if (fehler) Text("Verwaltung nicht erreichbar.", color = MaterialTheme.colorScheme.error, modifier = Modifier.padding(16.dp))
            else LinearProgressIndicator(Modifier.fillMaxWidth().padding(16.dp))
            return@Column
        }
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = 40.dp)) {
            if (teil == ZentraleTeil.Geraete) {
            // Geräte und Zugangscode
            item { ZKopf("Zugangscode") }
            item {
                ListItem(
                    headlineContent = { SelectionContainer { Text(st.zugangscode, fontFamily = FontFamily.Monospace, fontSize = 22.sp) } },
                    supportingContent = { Text("Für neue Geräte und Sentinel Web") },
                    trailingContent = { OutlinedButton(onClick = { aktion { Zentrale.zugangscodeErneuern(it) } }) { Text("Erneuern") } },
                )
            }
            item { ZKopf("Geräte") }
            items(Zentrale.geraete(st), key = { "g" + it.id }) { g ->
                ListItem(
                    headlineContent = { Text(g.name.ifBlank { g.id }) },
                    supportingContent = { Text(Zentrale.geraetUntertitel(g, jetzt)) },
                    trailingContent = { if (!g.revoked) TextButton(onClick = { sperren = g }) { Text("Sperren", color = MaterialTheme.colorScheme.error) } },
                )
            }

            // Tracker übernehmen
            item { ZKopf("Tracker übernehmen") }
            item { ZFuss(Zentrale.empfangText(st)) }
            val unbekannt = Zentrale.unbekannt(stand, st)
            items(unbekannt, key = { "u" + it.kennung }) { u ->
                ListItem(
                    headlineContent = { Text(u.kennung, fontFamily = FontFamily.Monospace) },
                    supportingContent = { Text("Unbekannter SinoTrack, ${de.nglab.sentinel.kern.format.Format.vor(u.zuletzt, jetzt)}") },
                    trailingContent = { FilledTonalButton(onClick = { modell.lage.setzen(Art.Tracker, Lage.neueId(), Zentrale.sinotrackTracker(u)) }) { Text("Übernehmen") } },
                )
            }
            item { ListItem(headlineContent = { Text("PAJ-Konto") }, supportingContent = { Text(Zentrale.pajText(st)) }) }
            if (st.tracker.paj.aktiv) {
                item {
                    Row(Modifier.padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        FilledTonalButton(onClick = { modell.api?.let { api -> scope.launch { pajGeraete = Zentrale.pajGeraete(api) ?: emptyList() } } }) { Text("Geräte abrufen") }
                        OutlinedButton(onClick = { aktion { Zentrale.pajTrennen(it) } }) { Text("Zugang entfernen") }
                    }
                }
                pajGeraete?.let { liste ->
                    val neu = Zentrale.pajNeu(stand, liste)
                    if (neu.isEmpty()) item { ZFuss("Alle Geräte des Kontos sind angelegt.") }
                    items(neu, key = { "p" + it.kennung }) { g ->
                        ListItem(
                            headlineContent = { Text(g.name.ifBlank { g.kennung }) },
                            supportingContent = { Text(g.kennung, fontFamily = FontFamily.Monospace) },
                            trailingContent = { FilledTonalButton(onClick = { modell.lage.setzen(Art.Tracker, Lage.neueId(), Zentrale.pajTracker(g)) }) { Text("Übernehmen") } },
                        )
                    }
                }
            } else {
                item {
                    Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedTextField(email, { email = it }, label = { Text("E-Mail des PAJ-Kontos") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                        OutlinedTextField(passwort, { passwort = it }, label = { Text("Passwort") }, singleLine = true, visualTransformation = PasswordVisualTransformation(), modifier = Modifier.fillMaxWidth())
                        FilledTonalButton(
                            onClick = { val e = email; val p = passwort; passwort = ""; aktion { Zentrale.pajVerbinden(it, e, p) } },
                            enabled = Zentrale.pajFehlt(email, passwort) == null,
                        ) { Text("Verbinden") }
                    }
                }
                item { ZFuss("Sentinel holt die Positionen alle 20 Sekunden beim Hersteller ab. Die Zugangsdaten werden verschlüsselt gespeichert.") }
            }

            }
            if (teil == ZentraleTeil.Ebenen) {
            // Ebenen
            item { ZKopf("Ebenen") }
            items(Zentrale.ebenen(stand), key = { "e" + it.id }) { e ->
                ListItem(
                    headlineContent = { Text(e.name) },
                    supportingContent = { Text(e.untertitel) },
                    trailingContent = {
                        if (!e.fest) Row(verticalAlignment = Alignment.CenterVertically) {
                            TextButton(onClick = { stand.ebenen[e.id]?.let { modell.lage.setzen(Art.Ebene, e.id, Zentrale.umgeschaltet(it)) } }) {
                                Text(if (e.entwurf) "Laden" else "Zurückziehen")
                            }
                            TextButton(onClick = { loeschen = e.id }) { Text("Löschen", color = MaterialTheme.colorScheme.error) }
                        }
                    },
                )
            }
            item { ZFuss("„Laden“ macht ein Paket für alle im Einsatz sichtbar. Pakete anlegen über das Hauptmenü.") }

            }
            // Argus
            if (teil == ZentraleTeil.Argus) item { ArgusImport(st) { p, d, v, b, t -> aktion { Zentrale.argusImportieren(it, p, d, v, b, t) } } }
            if (teil == ZentraleTeil.Ebenen) {

            // Lage abschließen
            item { ZKopf("Lage abschließen") }
            item { ZFuss(Zentrale.ABSCHLUSS_HINWEIS) }
            item {
                ListItem(
                    headlineContent = { Text("Zielpersonen ebenfalls ausblenden") },
                    leadingContent = { Checkbox(mitZielen, { mitZielen = it }) },
                )
            }
            item {
                Row(Modifier.padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(onClick = { Zentrale.bestreifungZuruecksetzen(modell.lage); hinweis = "Bestreifung zurückgesetzt." }) { Text("Bestreifung zurücksetzen") }
                    FilledTonalButton(onClick = { abschliessen = true }) { Text("Lage zurücksetzen", color = MaterialTheme.colorScheme.error) }
                }
            }
            }
        }
    }

    hinweis?.let { AlertDialog(onDismissRequest = { hinweis = null }, text = { Text(it) }, confirmButton = { TextButton(onClick = { hinweis = null }) { Text("OK") } }) }
    sperren?.let { g ->
        AlertDialog(
            onDismissRequest = { sperren = null },
            title = { Text("„${g.name}“ sperren?") },
            text = { Text("Das Gerät wird sofort abgemeldet und braucht danach den Zugangscode, um wieder hineinzukommen.") },
            confirmButton = { TextButton(onClick = { sperren = null; aktion { Zentrale.sperren(it, g) } }) { Text("Sperren", color = MaterialTheme.colorScheme.error) } },
            dismissButton = { TextButton(onClick = { sperren = null }) { Text("Abbrechen") } },
        )
    }
    loeschen?.let { id ->
        AlertDialog(
            onDismissRequest = { loeschen = null },
            title = { Text("Ebene „${stand.ebenen[id]?.data?.name ?: ""}“ samt Inhalt löschen?") },
            confirmButton = { TextButton(onClick = { loeschen = null; modell.lage.loeschen(Art.Ebene, id) }) { Text("Löschen", color = MaterialTheme.colorScheme.error) } },
            dismissButton = { TextButton(onClick = { loeschen = null }) { Text("Abbrechen") } },
        )
    }
    if (abschliessen) {
        AlertDialog(
            onDismissRequest = { abschliessen = false },
            title = { Text("Lage für alle zurücksetzen?") },
            text = { Text("Das kann nicht rückgängig gemacht werden.") },
            confirmButton = {
                TextButton(onClick = { abschliessen = false; Zentrale.lageZuruecksetzen(modell.lage, mitZielen); hinweis = "Lage zurückgesetzt." }) {
                    Text("Zurücksetzen", color = MaterialTheme.colorScheme.error)
                }
            },
            dismissButton = { TextButton(onClick = { abschliessen = false }) { Text("Abbrechen") } },
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ArgusImport(st: Verwaltungsstand, importieren: (de.nglab.sentinel.kern.lage.ArgusProjekt, String, Int, Int, Int) -> Unit) {
    if (!st.argus.verfuegbar || st.argus.projekte.isEmpty()) {
        ZFuss("Der Argus-Datenordner ist auf diesem Server nicht eingebunden.")
        return
    }
    var projekt by remember { mutableStateOf(st.argus.projekte.first().name) }
    var datum by remember { mutableStateOf(LocalDate.now()) }
    var von by remember { mutableStateOf(java.time.LocalTime.now().hour) }
    var bis by remember { mutableStateOf(23) }
    var top by remember { mutableStateOf(40) }
    var kalender by remember { mutableStateOf(false) }
    val p = st.argus.projekte.firstOrNull { it.name == projekt }
    val iso = Zentrale.isoDatum(datum.year, datum.monthValue, datum.dayOfMonth)
    val fehlt = Zentrale.argusFehlt(p, iso, von, bis)
    Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Auswahl("Projekt", st.argus.projekte.map { it.name to it.name }, projekt) { projekt = it }
        OutlinedButton(onClick = { kalender = true }, modifier = Modifier.fillMaxWidth()) { Text("Tag: ${"%02d.%02d.%d".format(datum.dayOfMonth, datum.monthValue, datum.year)}") }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.weight(1f)) { Auswahl("Von", Zentrale.argusStunden.map { it to "$it Uhr" }, von) { von = it } }
            Box(Modifier.weight(1f)) { Auswahl("Bis", Zentrale.argusStunden.map { it to "${it + 1} Uhr" }, bis) { bis = it } }
        }
        Auswahl("Zellen", Zentrale.argusAnzahlen.map { it to "$it auffälligste" }, top) { top = it }
        Text(fehlt ?: "Wird als Paket abgelegt; prüfen und dann in den Einsatz übernehmen.", style = MaterialTheme.typography.bodySmall,
            color = if (fehlt != null) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant)
        FilledTonalButton(onClick = { p?.let { importieren(it, iso, von, bis, top) } }, enabled = fehlt == null) { Text("Importieren") }
    }
    if (kalender) {
        val zustand = rememberDatePickerState(datum.atStartOfDay().toInstant(ZoneOffset.UTC).toEpochMilli())
        DatePickerDialog(
            onDismissRequest = { kalender = false },
            confirmButton = {
                TextButton(onClick = {
                    zustand.selectedDateMillis?.let { datum = Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate() }
                    kalender = false
                }) { Text("Übernehmen") }
            },
            dismissButton = { TextButton(onClick = { kalender = false }) { Text("Abbrechen") } },
        ) { DatePicker(zustand) }
    }
}

@Composable
private fun ZKopf(titel: String) {
    Column {
        HorizontalDivider(Modifier.padding(top = 12.dp))
        Text(titel, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 4.dp))
    }
}

@Composable
private fun ZFuss(text: String) {
    Text(text, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp))
}
