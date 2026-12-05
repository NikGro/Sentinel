package de.nglab.sentinel.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.unit.dp
import de.nglab.sentinel.AppModell
import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.karte.Markierungseditor
import de.nglab.sentinel.kern.modell.Form
import de.nglab.sentinel.kern.modell.Markierung
import de.nglab.sentinel.kern.oepnv.LinienTreffer
import de.nglab.sentinel.kern.oepnv.NaherHalt
import de.nglab.sentinel.kern.oepnv.OsmLinie
import de.nglab.sentinel.kern.oepnv.Streckeneditor
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/*
 * ÖPNV-Teil des Markierungs-Editors wie auf iOS (`oepnvAbschnitte`, `linienSuche`, `halteAuswahl`, `oepnvZeiten`,
 * `haltZuordnung`): gleiche Abschnitte, Texte und Regeln aus dem Kern, nur in Material.
 */

@Composable
private fun Kopf(titel: String) {
    Text(titel, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary)
}

@Composable
private fun Fuss(text: String) {
    Text(text, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
}

@Composable
private fun Wertzeile(titel: String, wert: String) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(titel, Modifier.weight(1f))
        Text(wert, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

/** ÖPNV-Abschnitte; `aendern` wendet eine Kern-Änderung auf die bearbeitete Markierung an. */
@Composable
fun OepnvAbschnitte(modell: AppModell, m: Markierung, aendern: ((Markierung) -> Markierung) -> Unit) {
    val ed = Markierungseditor
    var osmLinie by remember { mutableStateOf<OsmLinie?>(null) }
    var linieWaehlen by remember { mutableStateOf(false) }

    if (ed.istEchteFahrt(m)) {
        Kopf("Echte Fahrt")
        m.linie?.let { l ->
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Linienschild(l.ref, l.typ, l.farbe, groesse = 15f)
                Text("Richtung ${l.richtung}")
            }
        }
        val erster = m.haltNamen.firstOrNull()
        val letzter = m.haltNamen.lastOrNull()
        if (erster != null && letzter != null) Wertzeile("Strecke", "$erster → $letzter")
        Fuss("Zeiten und Verspätungen führt der Server laufend nach (Transitous).")
        if (m.typ == Form.OepnvLinie) {
            Kopf("Auf der Karte zeigen")
            val teile = ed.oepnvTeile(m)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                for ((k, t) in listOf("fahrzeug" to "Fahrzeug", "strecke" to "Strecke", "halte" to "Halte")) {
                    val an = k in teile
                    FilterChip(
                        selected = an,
                        onClick = { if (!(an && teile.size == 1)) aendern { ed.mitOepnvTeilen(it, if (an) teile - k else teile + k) } },
                        label = { Text(t) },
                    )
                }
            }
        }
        return
    }

    val l = m.linie
    if (linieWaehlen || l == null) {
        LinienSuche(modell, m) { linie ->
            osmLinie = linie
            aendern { Streckeneditor.mitLinie(it, linie, neu = true) }
            linieWaehlen = false
        }
        return
    }

    Kopf("Linie")
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.widthIn(min = 52.dp)) { Linienschild(l.ref, l.typ, l.farbe, groesse = 15f) }
        Text("Richtung ${l.richtung}", Modifier.weight(1f), maxLines = 2)
        OutlinedButton(onClick = { linieWaehlen = true; osmLinie = null }) { Text("Andere Linie") }
    }
    LaunchedEffect(l.id) {
        if (osmLinie?.id != l.id) osmLinie = modell.api?.let { runCatching { Streckeneditor.linie(it, l.id) }.getOrNull() }
    }
    val linie = osmLinie
    if (m.typ == Form.OepnvFahrzeug && linie != null) HalteAuswahl(m, linie, aendern)
    val erster = m.haltNamen.firstOrNull()
    val letzter = m.haltNamen.lastOrNull()
    if (m.typ == Form.OepnvLinie && erster != null && letzter != null) {
        Kopf("Strecke")
        Wertzeile("Ganze Linie", "$erster → $letzter")
        Wertzeile("Halte", "${m.haltNamen.size}")
    }
    OepnvZeiten(m, aendern)
}

/** Liniensuche wie bisher: Linien in der Nähe bzw. per Nummer, jede Fahrtrichtung ein Eintrag. */
@Composable
private fun LinienSuche(modell: AppModell, m: Markierung, gewaehlt: (OsmLinie) -> Unit) {
    var text by remember { mutableStateOf("") }
    var treffer by remember { mutableStateOf<List<LinienTreffer>>(emptyList()) }
    var fehler by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(text) {
        delay(250)
        val api = modell.api ?: return@LaunchedEffect
        treffer = runCatching { Streckeneditor.suchen(api, text, m.punkte.firstOrNull()) }.getOrDefault(emptyList())
        fehler = if (treffer.isEmpty() && text.isNotEmpty()) "Keine passende Linie gefunden." else null
    }
    Kopf(if (text.isEmpty()) "Linien in der Nähe" else "Linien")
    OutlinedTextField(
        value = text, onValueChange = { text = it },
        placeholder = { Text("Liniennummer suchen, z. B. 369, U3, S1") },
        singleLine = true,
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters, autoCorrectEnabled = false),
        trailingIcon = { if (text.isNotEmpty()) IconButton(onClick = { text = "" }) { Icon(Icons.Filled.Cancel, "Leeren") } },
        modifier = Modifier.fillMaxWidth(),
    )
    Column {
        for (t in treffer) {
            ListItem(
                leadingContent = { Box(Modifier.widthIn(min = 52.dp)) { Linienschild(t.ref, t.typ, t.farbe, groesse = 15f) } },
                headlineContent = { Text("Richtung ${t.richtung}", maxLines = 2) },
                trailingContent = { t.meter?.let { Text(Format.entfernung(it), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant) } },
                colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                modifier = Modifier.clickable {
                    scope.launch {
                        val api = modell.api ?: return@launch
                        val linie = runCatching { Streckeneditor.linie(api, t.id) }.getOrNull()
                        if (linie == null) fehler = "Linie konnte nicht geladen werden." else { fehler = null; gewaehlt(linie) }
                    }
                },
            )
        }
    }
    Fuss("Jede Fahrtrichtung ist ein eigener Eintrag.")
    fehler?.let {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(Icons.Filled.Warning, null, tint = Color(0xFFFF9500))
            Text(it, color = Color(0xFFFF9500))
        }
    }
}

/** Fahrzeug: Halt antippen, an dem es abfährt; es fährt bis zur Endhaltestelle. */
@Composable
private fun HalteAuswahl(m: Markierung, linie: OsmLinie, aendern: ((Markierung) -> Markierung) -> Unit) {
    val start = Streckeneditor.startIndex(m, linie)
    val ende = Streckeneditor.endIndex(m, linie)
    Kopf("Halte (${m.punkte.size} gewählt)")
    Column {
        linie.halte.forEachIndexed { i, h ->
            val drin = i in start..ende
            Row(
                Modifier.fillMaxWidth().clickable { aendern { Streckeneditor.mitStarthalt(it, linie, i) } }.padding(vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Box(Modifier.size(10.dp).background(if (drin) hexFarbe(m.farbe) else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.25f), CircleShape))
                Text(h.name.ifEmpty { "Halt ${i + 1}" }, Modifier.weight(1f), color = if (drin) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.onSurfaceVariant)
                if (i == start) Text("Start", style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.primary)
                if (i == ende) Text("Ende", style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.primary)
            }
        }
    }
    Fuss("Halt antippen, an dem das Fahrzeug abfährt; es fährt bis zur Endhaltestelle.")
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun OepnvZeiten(m: Markierung, aendern: ((Markierung) -> Markierung) -> Unit) {
    val ed = Markierungseditor
    var uhr by remember { mutableStateOf(false) }
    if (m.typ == Form.OepnvFahrzeug) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Abfahrt am Start", Modifier.weight(1f))
            TextButton(onClick = { uhr = true }) { Text(Format.uhrzeit(m.zeit ?: System.currentTimeMillis())) }
            OutlinedButton(onClick = { aendern { ed.mitAbfahrt(it, System.currentTimeMillis()) } }) { Text("Jetzt") }
        }
        ed.ankunftMs(m)?.let { Wertzeile("Ankunft Endhalt", Format.uhrzeit(it)) }
        Fuss("Die Position wird nach typischem Tempo geschätzt (keine Echtzeitdaten). Das Fahrzeug löscht sich nach der Ankunft selbst.")
    } else {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Fahrzeuge im Takt einblenden", Modifier.weight(1f))
            Switch(m.takt != null, { an -> aendern { ed.mitTakt(it, if (an) 10 else null, System.currentTimeMillis()) } })
        }
        m.takt?.let { takt ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Alle $takt Minuten", Modifier.weight(1f))
                OutlinedButton(onClick = { aendern { ed.mitTakt(it, takt - 1, System.currentTimeMillis()) } }, enabled = takt > 2) { Text("−") }
                Spacer(Modifier.size(8.dp))
                OutlinedButton(onClick = { aendern { ed.mitTakt(it, takt + 1, System.currentTimeMillis()) } }, enabled = takt < 60) { Text("+") }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Eine Abfahrt am Start", Modifier.weight(1f))
                TextButton(onClick = { uhr = true }) { Text(Format.uhrzeit(m.zeit ?: System.currentTimeMillis())) }
            }
        }
        Fuss("Eingeblendete Fahrzeuge sind nach Takt und typischem Tempo geschätzt (keine Echtzeitdaten). Antippen legt eines als ÖPNV-Fahrzeug an.")
    }
    if (uhr) {
        val z = java.util.Calendar.getInstance().apply { timeInMillis = m.zeit ?: System.currentTimeMillis() }
        val zustand = rememberTimePickerState(z.get(java.util.Calendar.HOUR_OF_DAY), z.get(java.util.Calendar.MINUTE), true)
        AlertDialog(
            onDismissRequest = { uhr = false },
            title = { Text("Abfahrt") },
            text = { TimePicker(zustand) },
            confirmButton = {
                TextButton(onClick = {
                    val neu = java.util.Calendar.getInstance().apply {
                        set(java.util.Calendar.HOUR_OF_DAY, zustand.hour); set(java.util.Calendar.MINUTE, zustand.minute)
                        set(java.util.Calendar.SECOND, 0); set(java.util.Calendar.MILLISECOND, 0)
                    }
                    aendern { ed.mitAbfahrt(it, neu.timeInMillis) }
                    uhr = false
                }) { Text("Übernehmen") }
            },
            dismissButton = { TextButton(onClick = { uhr = false }) { Text("Abbrechen") } },
        )
    }
}

/** Haltestelle von Hand gesetzt: echte Haltestelle in der Nähe zuordnen (Name, genaue Lage, Linien). */
@Composable
fun HaltZuordnung(modell: AppModell, m: Markierung, aendern: ((Markierung) -> Markierung) -> Unit) {
    var halte by remember { mutableStateOf<List<NaherHalt>>(emptyList()) }
    var geladen by remember { mutableStateOf(false) }
    val punkt = remember { m.punkte.firstOrNull() }
    LaunchedEffect(Unit) {
        val api = modell.api
        if (api != null && punkt != null) halte = runCatching { NaherHalt.laden(api, punkt, 400.0) }.getOrDefault(emptyList())
        geladen = true
    }
    Kopf("Echte Haltestelle zuordnen")
    if (!geladen) CircularProgressIndicator(Modifier.size(24.dp))
    else if (halte.isEmpty()) Text("Keine bekannte Haltestelle in der Nähe.", color = MaterialTheme.colorScheme.onSurfaceVariant)
    Column {
        for (h in halte.take(8)) {
            ListItem(
                leadingContent = { Haltzeichen(18) },
                headlineContent = { Text(h.name) },
                supportingContent = {
                    Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) { for (li in h.linien.take(8)) Linienschild(li.ref, li.typ, li.farbe) }
                },
                trailingContent = {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(Format.entfernung(h.meter), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        if (m.titel == h.name) Icon(Icons.Filled.Check, "Gewählt", tint = MaterialTheme.colorScheme.primary)
                    }
                },
                colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                modifier = Modifier.clickable { aendern { Markierungseditor.mitHalt(it, h) } },
            )
        }
    }
    Fuss("Übernimmt Name, genaue Lage und Linien der gewählten Haltestelle.")
}
