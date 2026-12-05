package de.nglab.sentinel.ui

import androidx.compose.ui.text.font.FontWeight
import androidx.compose.material.icons.filled.DirectionsCar
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Bedtime
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Directions
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.draw.alpha
import android.content.Intent
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.TextButton
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.text.input.KeyboardCapitalization
import de.nglab.sentinel.kern.lage.Fahrzeugeditor
import de.nglab.sentinel.kern.lage.Kraeftesuche
import de.nglab.sentinel.kern.lage.Lage
import de.nglab.sentinel.kern.modell.Art
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import de.nglab.sentinel.AppModell
import de.nglab.sentinel.karte.bild
import de.nglab.sentinel.kern.karte.KartenObjekt
import de.nglab.sentinel.kern.karte.Objektart
import de.nglab.sentinel.kern.lage.Kraefteansicht
import de.nglab.sentinel.kern.lage.Kurzinfo
import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.modell.Fortbewegung

/** Kräfte-Tab: Kräfte, eigenes Fahrzeug, Fahrzeuge der Lage (gleich aufgebaut wie auf iOS). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Kraefteliste(modell: AppModell, stand: LageStand, hinfuehren: (KartenObjekt) -> Unit = {}, aufKarte: (KartenObjekt) -> Unit) {
    var offen by rememberSaveable { mutableStateOf<String?>(null) }
    var fahrzeug by rememberSaveable { mutableStateOf<String?>(null) }
    var suche by rememberSaveable { mutableStateOf("") }
    offen?.let { id ->
        if (stand.fahnder[id] != null) {
            Kraftansicht(modell, stand, id, zurueck = { offen = null }) { aufKarte(KartenObjekt(Objektart.Kraft, id)) }
            return
        }
    }
    var neuesFahrzeug by remember { mutableStateOf<String?>(null) }
    neuesFahrzeug?.let { id -> FahrzeugEditor(modell, stand, id, neu = true) { neuesFahrzeug = null } }
    fahrzeug?.let { id ->
        if (stand.fahrzeuge[id] != null) {
            FahrzeugDetail(modell, stand, id, zurueck = { fahrzeug = null }) { hinfuehren(KartenObjekt(Objektart.Fahrzeug, id)) }
            return
        }
    }
    val jetzt = System.currentTimeMillis()
    val kraefte = Kraeftesuche.kraefte(stand, suche)
    val fahrzeuge = Kraeftesuche.fahrzeuge(stand, suche)
    Column(Modifier.fillMaxSize()) {
        TopAppBar(title = { Text("Kräfte") }, actions = { IconButton(onClick = { neuesFahrzeug = Lage.neueId() }) { Icon(Icons.Filled.Add, "Fahrzeug anlegen") } })
        OutlinedTextField(
            value = suche, onValueChange = { suche = it },
            placeholder = { Text("Spitzname, Funkrufname, Kennzeichen") },
            leadingIcon = { Icon(Icons.Filled.Search, null) },
            trailingIcon = { if (suche.isNotEmpty()) IconButton(onClick = { suche = "" }) { Icon(Icons.Filled.Close, "Leeren") } },
            singleLine = true,
            shape = RoundedCornerShape(28.dp),
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
        )
        LazyColumn {
            // Wie auf iOS: beide Abschnitte immer sichtbar, Leertext aus dem Kern.
            item { Abschnittstitel("Fahnder") }
            if (kraefte.isEmpty()) item { Text(Kraefteansicht.fahnderLeer(suche), color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(horizontal = 20.dp, vertical = 12.dp)) }
            items(kraefte, key = { it.id }) { f ->
                val name = Kraefteansicht.nameZeile(f.data)
                ListItem(
                    leadingContent = {
                        Kraftbild(modell, f.data.spitzname, f.data.fotoBlob, farbe = if (f.data.aktiv && stand.istOnline(f.id)) Color(0xFF34C759) else Color.Gray)
                    },
                    headlineContent = {
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(f.data.spitzname, fontWeight = FontWeight.SemiBold)
                            if (stand.einsatz.a?.memberId == f.id) {
                                Text("A", color = Color.White, fontWeight = FontWeight.Black, style = MaterialTheme.typography.labelSmall,
                                    modifier = Modifier.background(SentinelFarben.aPosition, RoundedCornerShape(50)).padding(horizontal = 6.dp))
                            }
                            if (f.id == stand.ichId) Text("Sie", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    },
                    supportingContent = {
                        Column {
                            if (name.isNotEmpty()) Text(name, maxLines = 1)
                            Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                                Icon(if (f.data.aktiv) fortbewegungBild(f.data.fortbewegung) else Icons.Filled.Bedtime, null, Modifier.size(14.dp))
                                Text(Kraefteansicht.unterwegsZeile(stand, f.data), style = MaterialTheme.typography.labelMedium, maxLines = 1)
                            }
                        }
                    },
                    modifier = Modifier.alpha(if (f.data.aktiv) 1f else 0.6f).clickable { offen = f.id }.testTag("Kraft ${f.data.spitzname}"),
                )
            }
            item { Fusszeile("Jeder Fahnder legt sich beim ersten Start selbst an und schaltet unter Mehr den Ruhemodus.") }

            run {
                item { Abschnittstitel("Fahrzeuge") }
                Kraefteansicht.fahrzeugeLeer(suche)?.takeIf { fahrzeuge.isEmpty() }?.let { leer ->
                    item { Text(leer, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(horizontal = 20.dp, vertical = 12.dp)) }
                }
                items(fahrzeuge, key = { "v-${it.id}" }) { v ->
                    WischAktion("Löschen", Icons.Filled.Delete, { modell.lage.loeschen(Art.Fahrzeug, v.id) }) {
                    ListItem(
                        headlineContent = { Text(v.data.funkrufname, fontWeight = FontWeight.SemiBold) },
                        supportingContent = { Text(Kraefteansicht.fahrzeugStatus(stand, v), maxLines = 2) },
                        trailingContent = { Switch(checked = stand.imEinsatz(v), onCheckedChange = { modell.lage.fahrzeugImEinsatz(v.id, it) }) },
                        leadingContent = {
                            val foto = v.data.fotoBlob
                            if (foto != null) ServerBild(modell, foto, Modifier.size(44.dp), rund = 10.dp)
                            else Box(Modifier.size(44.dp).background(SentinelFarben.kraefte.copy(alpha = 0.2f), RoundedCornerShape(10.dp)), contentAlignment = Alignment.Center) {
                                Icon(Icons.Filled.DirectionsCar, null, tint = SentinelFarben.kraefte)
                            }
                        },
                        modifier = Modifier.alpha(if (stand.imEinsatz(v)) 1f else 0.55f).clickable { fahrzeug = v.id }.testTag("Fahrzeug ${v.data.funkrufname}"),
                    )
                    }
                }
                item { Fusszeile("Fahrzeuge bleiben dauerhaft angelegt; mit dem Schalter kommen sie in den heutigen Einsatz. Steigt der letzte Insasse aus, bleibt das Fahrzeug an Ort und Stelle.") }
            }
        }
    }
}


/** Bild und Einsatzschalter des Fahrzeugs (oben in Detail und Kurzübersicht, wie auf iOS). */
@Composable
fun FahrzeugKopf(modell: AppModell, stand: LageStand, v: de.nglab.sentinel.kern.modell.Versioniert<de.nglab.sentinel.kern.modell.Fahrzeug>) {
    v.data.fotoBlob?.let { ServerBild(modell, it, Modifier.fillMaxWidth().height(190.dp)) }
    androidx.compose.material3.Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("Im heutigen Einsatz", modifier = Modifier.weight(1f))
            Switch(checked = stand.imEinsatz(v), onCheckedChange = { modell.lage.fahrzeugImEinsatz(v.id, it) })
        }
    }
}

/**
 * Fahrzeug wie auf iOS: Hinführen, Bild, Einsatzschalter, Abschnitte „Fahrzeug“ und „Standort“ (aus dem Kern);
 * „Bearbeiten“ öffnet den Editor.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun FahrzeugDetail(modell: AppModell, stand: LageStand, id: String, zurueck: () -> Unit, hinfuehren: () -> Unit) {
    val v = stand.fahrzeuge[id] ?: return
    val info = Kurzinfo.fuer(stand, KartenObjekt(Objektart.Fahrzeug, id), System.currentTimeMillis(), null) ?: return
    var bearbeiten by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        TopAppBar(
            title = { Text(v.data.funkrufname, maxLines = 1) },
            navigationIcon = { IconButton(onClick = zurueck) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Zurück") } },
            actions = { TextButton(onClick = { bearbeiten = true }) { Text("Bearbeiten") } },
        )
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (stand.ortung(v) != null) Button(onClick = hinfuehren, modifier = Modifier.fillMaxWidth().height(48.dp)) {
                Icon(Icons.Filled.Directions, null)
                Text("Hinführen", modifier = Modifier.padding(start = 8.dp), fontWeight = FontWeight.SemiBold)
            }
            FahrzeugKopf(modell, stand, v)
            Kurzabschnitte(info)
        }
    }
    if (bearbeiten) FahrzeugEditor(modell, stand, id, neu = false) { bearbeiten = false }
}

/**
 * Fahrzeug anlegen bzw. bearbeiten wie auf iOS: Funkrufname, Kennzeichen, Beschreibung, Fahrzeugbild, Einsatz und
 * GPS-Tracker; Regeln (Format des Funkrufnamens, Sichern) aus dem Kern.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FahrzeugEditor(modell: AppModell, stand: LageStand, id: String, neu: Boolean, schliessen: () -> Unit) {
    val vorhanden = stand.fahrzeuge[id]
    var funkrufname by remember(id) { mutableStateOf(vorhanden?.data?.funkrufname ?: "") }
    var kennzeichen by remember(id) { mutableStateOf(vorhanden?.data?.kennzeichen ?: "") }
    var beschreibung by remember(id) { mutableStateOf(vorhanden?.data?.let { Fahrzeugeditor.beschreibung(it) } ?: "") }
    var foto by remember(id) { mutableStateOf(vorhanden?.data?.fotoBlob) }
    var trackerId by remember(id) { mutableStateOf(vorhanden?.data?.trackerId) }
    var imEinsatz by remember(id) { mutableStateOf(vorhanden?.let { stand.imEinsatz(it) } ?: true) }
    var loeschen by remember { mutableStateOf(false) }
    var trackerWahl by remember { mutableStateOf(false) }
    val entwurf = (vorhanden?.data ?: Fahrzeugeditor.neu()).let {
        Fahrzeugeditor.mitTracker(Fahrzeugeditor.mitFoto(Fahrzeugeditor.mitBeschreibung(Fahrzeugeditor.mitKennzeichen(Fahrzeugeditor.mitFunkrufname(it, funkrufname), kennzeichen), beschreibung), foto), trackerId)
    }
    androidx.compose.ui.window.Dialog(onDismissRequest = schliessen, properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)) {
        androidx.compose.material3.Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.surface) {
            Column(Modifier.fillMaxSize()) {
                TopAppBar(
                    title = { Text(if (neu) "Neues Fahrzeug" else "Fahrzeug bearbeiten") },
                    navigationIcon = { TextButton(onClick = schliessen) { Text("Abbrechen") } },
                    actions = {
                        Button(
                            onClick = {
                                if (modell.lage.setzen(Art.Fahrzeug, id, Fahrzeugeditor.fertig(entwurf))) {
                                    val vorher = vorhanden?.let { stand.imEinsatz(it) } ?: false
                                    if (imEinsatz != vorher || neu) modell.lage.fahrzeugImEinsatz(id, imEinsatz)
                                    schliessen()
                                }
                            },
                            enabled = Fahrzeugeditor.fehlt(entwurf) == null,
                            modifier = Modifier.padding(end = 8.dp).testTag("Sichern"),
                        ) { Text("Sichern") }
                    },
                )
                Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    OutlinedTextField(
                        value = funkrufname, onValueChange = { funkrufname = it }, singleLine = true,
                        placeholder = { Text("Funkrufname, z. B. P 35/24") },
                        trailingIcon = { if (funkrufname.isNotEmpty()) IconButton(onClick = { funkrufname = "" }) { Icon(Icons.Filled.Close, "Feld leeren") } },
                        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters, autoCorrectEnabled = false),
                        modifier = Modifier.fillMaxWidth(),
                    )
                    OutlinedTextField(
                        value = kennzeichen, onValueChange = { kennzeichen = it }, singleLine = true,
                        placeholder = { Text("Kennzeichen") },
                        trailingIcon = { if (kennzeichen.isNotEmpty()) IconButton(onClick = { kennzeichen = "" }) { Icon(Icons.Filled.Close, "Feld leeren") } },
                        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters, autoCorrectEnabled = false),
                        modifier = Modifier.fillMaxWidth(),
                    )
                    OutlinedTextField(
                        value = beschreibung, onValueChange = { beschreibung = it }, minLines = 1, maxLines = 4,
                        placeholder = { Text("Beschreibung, z. B. Golf grau, Dachbox") },
                        trailingIcon = { if (beschreibung.isNotEmpty()) IconButton(onClick = { beschreibung = "" }) { Icon(Icons.Filled.Close, "Feld leeren") } },
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Fotofeld(modell, "Fahrzeugbild", foto) { foto = it }
                    Fahrzeugeditor.formatHinweis(entwurf)?.let { Fusszeile(it) }
                    HorizontalDivider()
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("Im heutigen Einsatz", modifier = Modifier.weight(1f))
                        Switch(checked = imEinsatz, onCheckedChange = { imEinsatz = it })
                    }
                    val tracker = stand.tracker.values.sortedBy { it.data.name }
                    Box {
                        Row(Modifier.fillMaxWidth().clickable { trackerWahl = true }.padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text("GPS-Tracker", modifier = Modifier.weight(1f))
                            Text(trackerId?.let { t -> stand.tracker[t]?.let { de.nglab.sentinel.kern.lage.Trackeranzeige.titel(it.data) } } ?: "Keiner", color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        androidx.compose.material3.DropdownMenu(expanded = trackerWahl, onDismissRequest = { trackerWahl = false }) {
                            androidx.compose.material3.DropdownMenuItem(text = { Text("Keiner") }, onClick = { trackerId = null; trackerWahl = false })
                            for (t in tracker) androidx.compose.material3.DropdownMenuItem(text = { Text(de.nglab.sentinel.kern.lage.Trackeranzeige.titel(t.data)) }, onClick = { trackerId = t.id; trackerWahl = false })
                        }
                    }
                    Fusszeile("Mit Tracker meldet das Fahrzeug seinen Standort selbst, auch wenn niemand eingetragen ist.")
                    if (!neu) {
                        HorizontalDivider()
                        TextButton(onClick = { loeschen = true }, modifier = Modifier.fillMaxWidth()) {
                            Icon(Icons.Filled.Delete, null, tint = MaterialTheme.colorScheme.error)
                            Text("Fahrzeug löschen", color = MaterialTheme.colorScheme.error, modifier = Modifier.padding(start = 8.dp))
                        }
                    }
                }
            }
        }
    }
    if (loeschen) {
        AlertDialog(
            onDismissRequest = { loeschen = false },
            title = { Text("Fahrzeug für alle löschen?") },
            confirmButton = { TextButton(onClick = { modell.lage.loeschen(Art.Fahrzeug, id); loeschen = false; schliessen() }) { Text("Löschen", color = MaterialTheme.colorScheme.error) } },
            dismissButton = { TextButton(onClick = { loeschen = false }) { Text("Abbrechen") } },
        )
    }
}

@Composable
private fun Kopf(titel: String) {
    Text(titel, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp))
}

/** Kraftansicht: Kurzinfo aus dem Kern, Anrufen, auf der Karte zeigen. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Kraftansicht(modell: AppModell, stand: LageStand, id: String, zurueck: () -> Unit, aufKarte: () -> Unit) {
    val kontext = LocalContext.current
    val info = Kurzinfo.fuer(stand, KartenObjekt(Objektart.Kraft, id), System.currentTimeMillis(), modell.ort.value?.let { de.nglab.sentinel.kern.modell.GeoPunkt(it.lat, it.lon) }) ?: return
    Column(Modifier.fillMaxSize()) {
        TopAppBar(title = { Text(info.titel) }, navigationIcon = { IconButton(onClick = zurueck) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Zurück") } })
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (info.untertitel.isNotBlank()) Text(info.untertitel, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                if (info.ort != null) Button(onClick = aufKarte, modifier = Modifier.weight(1f)) { Text("Auf der Karte") }
                info.telefon?.let { t ->
                    OutlinedButton(onClick = { kontext.startActivity(Intent(Intent.ACTION_DIAL, Uri.parse("tel:$t"))) }, modifier = Modifier.weight(1f)) { Text("Anrufen") }
                }
            }
            for (z in info.zeilen) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(z.titel, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(0.4f))
                    Text(z.wert, modifier = Modifier.weight(0.6f))
                }
            }
            info.telefon?.let { Text("Telefon: $it", color = MaterialTheme.colorScheme.onSurfaceVariant) }
        }
    }
}
