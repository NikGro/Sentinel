package de.nglab.sentinel.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Apartment
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.LocationCity
import androidx.compose.material.icons.filled.Place
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.SwapCalls
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.unit.dp
import de.nglab.sentinel.AppModell
import de.nglab.sentinel.kern.karte.KartenObjekt
import de.nglab.sentinel.kern.karte.Objektart
import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.netz.Suchtreffer
import kotlinx.coroutines.delay
import de.nglab.sentinel.kern.lage.Objektsuche
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import android.speech.RecognizerIntent
import androidx.compose.foundation.layout.Row
import androidx.compose.material.icons.filled.Mic
import androidx.compose.ui.platform.LocalContext

/** Was die Suche zurückgibt: ein Ort (Anschrift, Kreuzung, Einrichtung) oder ein Objekt der Lage. */
sealed interface Suchergebnis {
    data class Ort(val treffer: Suchtreffer) : Suchergebnis
    data class Objekt(val objekt: KartenObjekt, val punkt: GeoPunkt?) : Suchergebnis
    /** ÖPNV live: alle Fahrzeuge einer Linie im Ausschnitt. */
    data class Linie(val name: String) : Suchergebnis
    /** ÖPNV live: Haltestelle. */
    data class Halt(val halt: de.nglab.sentinel.kern.oepnv.HaltTreffer) : Suchergebnis
    /** Gesprochenes Ziel: Objekt der Lage direkt ansteuern (wie auf iOS). */
    data class Navi(val ziel: de.nglab.sentinel.kern.navi.Naviziel) : Suchergebnis
}

/**
 * Suche wie in einer Navi-App: Objekte der Lage (A-Position zuerst, Kräfte, Ziele, Markierungen) und Orte aus der eigenen
 * Ortssuche (Anschriften, Kreuzungen, Orte, Einrichtungen). Gleicher Aufbau wie auf iOS.
 */
@Composable
fun Suche(modell: AppModell, stand: LageStand, live: de.nglab.sentinel.kern.oepnv.OepnvLive?, schliessen: () -> Unit, waehlen: (Suchergebnis) -> Unit) {
    var text by remember { mutableStateOf("") }
    var orte by remember { mutableStateOf<List<Suchtreffer>>(emptyList()) }
    var fehler by remember { mutableStateOf<String?>(null) }
    var halte by remember { mutableStateOf<List<de.nglab.sentinel.kern.oepnv.HaltTreffer>>(emptyList()) }
    val fokus = remember { FocusRequester() }
    val ort = modell.ort.value?.let { GeoPunkt(it.lat, it.lon) }

    LaunchedEffect(Unit) { fokus.requestFocus() }
    LaunchedEffect(text) {
        orte = emptyList()
        fehler = null
        if (text.trim().length < 2) return@LaunchedEffect
        delay(220)
        runCatching { modell.api?.suche(text, ort) ?: emptyList() }
            .onSuccess { orte = it }
            .onFailure { fehler = it.message }
    }
    // ÖPNV live an: Linien im Ausschnitt und Haltestellen
    LaunchedEffect(text, live != null) {
        halte = emptyList()
        val api = modell.api ?: return@LaunchedEffect
        if (live == null) return@LaunchedEffect
        delay(300)
        halte = de.nglab.sentinel.kern.oepnv.OepnvLive.haltestellen(api, text, ort)
    }
    val linien = remember(text, live) { live?.linienTreffer(text) ?: emptyList() }

    val objekte = remember(text, stand) { Objektsuche.treffer(stand, text, System.currentTimeMillis()) }
    // Spracheingabe (Spracherkennung des Systems, Deutsch)
    val sprache = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { r ->
        // Gesprochenes Ziel wie auf iOS: Objekt der Lage (A-Position, Kraft, Fahrzeug, Ziel) direkt ansteuern, sonst Adresse suchen.
        r.data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()?.let { gesagt ->
            val ziel = de.nglab.sentinel.kern.navi.Sprachziel.objekt(gesagt, stand)
            if (ziel != null) waehlen(Suchergebnis.Navi(ziel)) else text = de.nglab.sentinel.kern.navi.Sprachziel.bereinigt(gesagt)
        }
    }
    val kontext = LocalContext.current
    val spracheMoeglich = remember { RecognizerIntent.ACTION_RECOGNIZE_SPEECH.let { a -> android.content.Intent(a).resolveActivity(kontext.packageManager) != null } }

    Column(Modifier.fillMaxSize()) {
        OutlinedTextField(
            value = text,
            onValueChange = { text = it },
            placeholder = { Text(if (live != null) "Adresse, Objekt, Linie oder Haltestelle" else "Adresse, Kreuzung, Ort oder Objekt") },
            leadingIcon = { Icon(Icons.Filled.Search, null) },
            trailingIcon = {
                Row {
                    if (spracheMoeglich) IconButton(onClick = {
                        sprache.launch(
                            android.content.Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                                .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                                .putExtra(RecognizerIntent.EXTRA_LANGUAGE, "de-DE")
                                .putExtra(RecognizerIntent.EXTRA_PROMPT, "Adresse, Kreuzung oder Objekt"),
                        )
                    }) { Icon(Icons.Filled.Mic, "Spracheingabe") }
                    IconButton(onClick = { if (text.isEmpty()) schliessen() else text = "" }) { Icon(Icons.Filled.Close, "Leeren") }
                }
            },
            singleLine = true,
            modifier = Modifier.fillMaxWidth().padding(16.dp).focusRequester(fokus),
        )
        LazyColumn(Modifier.fillMaxSize()) {
            if (linien.isNotEmpty() || halte.isNotEmpty()) {
                item { Text("Bus und Bahn", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) }
                items(linien, key = { "l" + it.name }) { l ->
                    ListItem(
                        headlineContent = { Text("Alle Fahrzeuge der Linie ${l.name}") },
                        leadingContent = { Linienschild(l.name, l.typ, l.farbe) },
                        modifier = Modifier.clickable { waehlen(Suchergebnis.Linie(l.name)) },
                    )
                }
                items(halte, key = { "h" + it.name + it.lat }) { h ->
                    ListItem(
                        headlineContent = { Text(h.name) },
                        supportingContent = { if (h.meter > 0) Text(de.nglab.sentinel.kern.format.Format.entfernung(h.meter)) },
                        leadingContent = { Icon(Icons.Filled.Place, null) },
                        modifier = Modifier.clickable { waehlen(Suchergebnis.Halt(h)) },
                    )
                }
                item { HorizontalDivider() }
            }
            if (objekte.isNotEmpty()) {
                item { Text("In der Lage", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) }
                items(objekte, key = { it.objekt.schluessel }) { t ->
                    ListItem(
                        headlineContent = { Text(t.titel) },
                        supportingContent = { Text(t.art) },
                        leadingContent = { Icon(Icons.Filled.Place, null) },
                        trailingContent = { if (t.live) LiveKennzeichen() },
                        modifier = Modifier.clickable { waehlen(Suchergebnis.Objekt(t.objekt, t.punkt)) },
                    )
                }
                item { HorizontalDivider() }
            }
            items(orte, key = { it.id }) { t ->
                ListItem(
                    headlineContent = { Text(t.titel) },
                    supportingContent = { if (t.untertitel.isNotBlank()) Text(t.untertitel) },
                    leadingContent = {
                        Icon(when (t.art) {
                            "kreuzung" -> Icons.Filled.SwapCalls
                            "adresse" -> Icons.Filled.Home
                            "ort" -> Icons.Filled.LocationCity
                            "poi" -> Icons.Filled.Apartment
                            else -> Icons.Filled.Place
                        }, null)
                    },
                    modifier = Modifier.clickable { waehlen(Suchergebnis.Ort(t)) },
                )
            }
            fehler?.let { item { Text(it, color = MaterialTheme.colorScheme.error, modifier = Modifier.padding(16.dp)) } }
        }
    }
}

/** Kennzeichen „live“ für bewegte Treffer (Position wird laufend nachgeführt). */
@Composable
fun LiveKennzeichen() {
    // Wie auf iOS: grüner Punkt und „live“ in grüner Schrift auf zart grüner Kapsel.
    val gruen = androidx.compose.ui.graphics.Color(0xFF34C759)
    androidx.compose.foundation.layout.Row(
        Modifier.background(gruen.copy(alpha = 0.12f), androidx.compose.foundation.shape.CircleShape).padding(horizontal = 6.dp, vertical = 2.dp),
        verticalAlignment = androidx.compose.ui.Alignment.CenterVertically,
        horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(4.dp),
    ) {
        androidx.compose.foundation.layout.Box(Modifier.size(6.dp).background(gruen, androidx.compose.foundation.shape.CircleShape))
        Text(Objektsuche.LIVE_TEXT, style = MaterialTheme.typography.labelSmall, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold, color = gruen)
    }
}
