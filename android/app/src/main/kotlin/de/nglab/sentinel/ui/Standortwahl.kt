package de.nglab.sentinel.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import de.nglab.sentinel.AppModell
import de.nglab.sentinel.karte.KartenSteuerung
import de.nglab.sentinel.karte.LageKarte
import de.nglab.sentinel.kern.karte.Platzierung
import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.lage.Zieleditor
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.netz.Suchtreffer
import kotlinx.coroutines.delay

/**
 * Standort wählen wie auf iOS: eigene Karte, Ort antippen (Vorschau), bei Bedarf per Anschrift hinspringen, dann
 * „Übernehmen“. Ganzer Bildschirm, Titel oben.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Standortwahl(modell: AppModell, titel: String, anfang: GeoPunkt?, zielId: String, schliessen: () -> Unit, waehlen: (GeoPunkt) -> Unit) {
    val leer = Platzierung(Platzierung.Zweck.ZielOrt(zielId))
    var p by remember { mutableStateOf(anfang?.let { leer.copy(punkte = listOf(it)) } ?: leer) }
    val steuerung = remember { KartenSteuerung() }
    var text by remember { mutableStateOf("") }
    var treffer by remember { mutableStateOf<List<Suchtreffer>>(emptyList()) }
    var sucht by remember { mutableStateOf(false) }
    var fehler by remember { mutableStateOf<String?>(null) }
    var gesetzt by remember { mutableStateOf(false) }
    val ort by modell.ort.collectAsStateWithLifecycle()

    fun uebernehmen(t: Suchtreffer) {
        fehler = null
        gesetzt = true
        text = t.titel
        treffer = emptyList()
        steuerung.zeigen(t.punkt, 17.0)
        p = leer.copy(punkte = listOf(t.punkt))
    }

    LaunchedEffect(Unit) {
        delay(400)
        (anfang ?: ort?.let { GeoPunkt(it.lat, it.lon) })?.let { steuerung.zeigen(it, 16.0) }
    }
    LaunchedEffect(text) {
        if (gesetzt) { gesetzt = false; return@LaunchedEffect }
        treffer = emptyList()
        if (text.trim().length < 2) return@LaunchedEffect
        delay(220)
        sucht = true
        val nahe = p.punkte.lastOrNull() ?: ort?.let { GeoPunkt(it.lat, it.lon) }
        runCatching { modell.api?.suche(text, nahe) ?: emptyList() }
            .onSuccess { treffer = it; fehler = null }
            .onFailure { fehler = it.message }
        sucht = false
    }

    Dialog(onDismissRequest = schliessen, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize()) {
            Column(Modifier.fillMaxSize()) {
                TopAppBar(title = { Text(titel) }, navigationIcon = { IconButton(onClick = schliessen) { Icon(Icons.Filled.Close, "Schließen") } })
                Box(Modifier.weight(1f)) {
                    LageKarte(modell, steuerung, Modifier.fillMaxSize(), platzierung = p, beiTipp = { punkt -> p = p.tippen(punkt) }, beiAuswahl = {})
                    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)) {
                        Surface(shape = RoundedCornerShape(28.dp), shadowElevation = 3.dp, color = MaterialTheme.colorScheme.surfaceContainerHigh) {
                            TextField(
                                value = text,
                                onValueChange = { text = it },
                                placeholder = { Text("Adresse, Ort oder Kreuzung") },
                                leadingIcon = { Icon(Icons.Filled.Search, null) },
                                trailingIcon = {
                                    if (sucht) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                                    else if (text.isNotEmpty()) IconButton(onClick = { text = ""; treffer = emptyList() }) { Icon(Icons.Filled.Close, "Eingabe löschen") }
                                },
                                singleLine = true,
                                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Search),
                                keyboardActions = KeyboardActions(onSearch = { treffer.firstOrNull()?.let(::uebernehmen) }),
                                colors = TextFieldDefaults.colors(
                                    focusedContainerColor = Color.Transparent, unfocusedContainerColor = Color.Transparent,
                                    focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent,
                                ),
                                modifier = Modifier.fillMaxWidth(),
                            )
                        }
                        val vorschlaege = treffer.take(6)
                        if (text.isNotBlank() && vorschlaege.isNotEmpty()) {
                            Surface(shape = RoundedCornerShape(18.dp), shadowElevation = 3.dp, color = MaterialTheme.colorScheme.surfaceContainerHigh, modifier = Modifier.padding(top = 8.dp)) {
                                Column {
                                    vorschlaege.forEachIndexed { i, t ->
                                        if (i > 0) HorizontalDivider(Modifier.padding(start = 16.dp))
                                        ListItem(
                                            headlineContent = { Text(t.titel, fontWeight = FontWeight.SemiBold) },
                                            supportingContent = if (t.untertitel.isNotBlank()) ({ Text(t.untertitel) }) else null,
                                            colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                                            modifier = Modifier.clickable { uebernehmen(t) },
                                        )
                                    }
                                }
                            }
                        }
                        fehler?.let { Text(it, color = Color(0xFFFF9500), style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(4.dp)) }
                    }
                    Box(Modifier.align(androidx.compose.ui.Alignment.BottomCenter).padding(bottom = 16.dp)) {
                        Platzierungsleiste(p, zuruecknehmen = {}, abbrechen = schliessen) {
                            p.punkte.lastOrNull()?.let { waehlen(it); schliessen() }
                        }
                    }
                }
            }
        }
    }
}

/** Tracker wählen wie auf iOS: alle GPS-Tracker mit letzter Position, Haken am gewählten, darunter „Tracker lösen“. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Trackerwahl(stand: LageStand, gewaehlt: String?, schliessen: () -> Unit, waehlen: (String?) -> Unit) {
    val jetzt = System.currentTimeMillis()
    val liste = stand.tracker.values.sortedBy { it.data.name.lowercase() }
    ModalBottomSheet(onDismissRequest = schliessen) {
        Text("Tracker wählen", style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(horizontal = 24.dp, vertical = 8.dp))
        if (liste.isEmpty()) {
            Text(
                "Noch kein Tracker angelegt. Tracker werden unter Mehr, GPS-Tracker angelegt.",
                color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(horizontal = 24.dp, vertical = 12.dp),
            )
        }
        for (t in liste) ListItem(
            headlineContent = { Text(t.data.name) },
            supportingContent = { Text(Zieleditor.trackerZeile(stand, t.id, jetzt)) },
            trailingContent = { if (t.id == gewaehlt) Icon(Icons.Filled.Check, "Gewählt", tint = MaterialTheme.colorScheme.primary) },
            modifier = Modifier.clickable { waehlen(t.id); schliessen() },
        )
        if (gewaehlt != null) {
            HorizontalDivider()
            ListItem(
                headlineContent = { Text("Tracker lösen", color = MaterialTheme.colorScheme.error) },
                modifier = Modifier.clickable { waehlen(null); schliessen() },
            )
        }
        Box(Modifier.padding(bottom = 24.dp))
    }
}
