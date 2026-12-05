package de.nglab.sentinel.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExposedDropdownMenuAnchorType
import androidx.compose.material3.ExposedDropdownMenuBox
import androidx.compose.material3.ExposedDropdownMenuDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import de.nglab.sentinel.AppModell
import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.lage.Lage
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.oepnv.LinienTreffer
import de.nglab.sentinel.kern.oepnv.Streckenentwurf
import de.nglab.sentinel.kern.oepnv.Streckeneditor
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * ÖPNV-Strecke anlegen: Linie suchen, Richtung wählen, Abschnitt (Start/Ende), Abfahrt und Takt, sichtbare Ebenen.
 * Regeln im Kern (`Streckeneditor`), gleich in iOS und Web.
 */
@OptIn(ExperimentalLayoutApi::class, ExperimentalMaterial3Api::class)
@Composable
fun StreckenEditor(modell: AppModell, nahe: GeoPunkt?, ebene: String, schliessen: () -> Unit) {
    val scope = rememberCoroutineScope()
    var text by remember { mutableStateOf("") }
    var treffer by remember { mutableStateOf<List<LinienTreffer>>(emptyList()) }
    var gewaehlt by remember { mutableStateOf<LinienTreffer?>(null) }
    var entwurf by remember { mutableStateOf<Streckenentwurf?>(null) }
    var laedt by remember { mutableStateOf(false) }
    var uhr by remember { mutableStateOf(false) }

    LaunchedEffect(text) {
        delay(250)
        treffer = modell.api?.let { Streckeneditor.suchen(it, text, nahe) } ?: emptyList()
    }
    fun waehlen(t: LinienTreffer) {
        gewaehlt = t
        laedt = true
        scope.launch {
            entwurf = modell.api?.let { Streckeneditor.linie(it, t.id) }?.let { Streckeneditor.neu(it, nahe, System.currentTimeMillis()) }
            laedt = false
        }
    }

    Column(
        Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 32.dp).verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (gewaehlt != null) IconButton(onClick = { gewaehlt = null; entwurf = null }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Andere Linie") }
            Text("ÖPNV-Strecke", style = MaterialTheme.typography.titleLarge)
        }
        val g = gewaehlt
        if (g == null) {
            OutlinedTextField(
                text, { text = it }, label = { Text("Linie, z. B. U3 oder 269") }, singleLine = true,
                modifier = Modifier.fillMaxWidth().testTag("Liniensuche"),
            )
            if (treffer.isEmpty()) {
                Text(
                    if (text.isBlank()) "Keine Linien in der Nähe. Nummer eingeben." else "Keine Linie „$text“ im eigenen Bereich.",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            for (t in treffer) {
                ListItem(
                    headlineContent = { Text(t.titel) },
                    supportingContent = { Text(t.untertitel) },
                    leadingContent = { Linienschild(t.ref, t.typ, t.farbe, groesse = 15f) },
                    modifier = Modifier.clickable { waehlen(t) },
                )
            }
            return@Column
        }
        val e = entwurf
        if (e == null) {
            Text(if (laedt) "Linie wird geladen …" else "Linie konnte nicht geladen werden.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            return@Column
        }
        val richtungen = Streckeneditor.richtungen(treffer, g)
        if (richtungen.size > 1) {
            Text("Richtung", style = MaterialTheme.typography.titleSmall)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                for (r in richtungen) FilterChip(selected = r.id == g.id, onClick = { if (r.id != g.id) waehlen(r) }, label = { Text("→ ${r.richtung}") })
            }
        }
        Haltauswahl("Start", Streckeneditor.startHalte(e), e.start) { entwurf = Streckeneditor.mitStart(e, it) }
        Haltauswahl("Ende", Streckeneditor.endHalte(e), e.ende) { entwurf = Streckeneditor.mitEnde(e, it) }

        Text("Abfahrt am Start", style = MaterialTheme.typography.titleSmall)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            OutlinedButton(onClick = { uhr = true }) { Text(Format.uhrzeit(e.abfahrtMs)) }
            TextButton(onClick = { entwurf = Streckeneditor.mitAbfahrt(e, Streckeneditor.naechsteMinute(System.currentTimeMillis())) }) { Text("Jetzt") }
        }
        Text("Takt", style = MaterialTheme.typography.titleSmall)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (t in Streckeneditor.takte) FilterChip(selected = Streckeneditor.takt(e) == t, onClick = { entwurf = Streckeneditor.mitTakt(e, t) }, label = { Text(Streckeneditor.taktText(t)) })
        }
        Text("Auf der Karte", style = MaterialTheme.typography.titleSmall)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            FilterChip(e.fahrzeug, { entwurf = Streckeneditor.mitEbenen(e, !e.fahrzeug, e.strecke, e.halte) }, label = { Text("Fahrzeug") })
            FilterChip(e.strecke, { entwurf = Streckeneditor.mitEbenen(e, e.fahrzeug, !e.strecke, e.halte) }, label = { Text("Strecke") })
            FilterChip(e.halte, { entwurf = Streckeneditor.mitEbenen(e, e.fahrzeug, e.strecke, !e.halte) }, label = { Text("Halte") })
        }
        val fehlt = Streckeneditor.fehlt(e)
        Text(fehlt ?: Streckeneditor.zusammenfassung(e), color = if (fehlt != null) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant)
        Button(
            onClick = {
                modell.lage.markierungSichern(Streckeneditor.markierung(e, ebene, System.currentTimeMillis()), Lage.neueId())
                schliessen()
            },
            enabled = fehlt == null,
            modifier = Modifier.fillMaxWidth().testTag("Strecke anlegen"),
        ) { Text("Strecke anlegen") }

        if (uhr) {
            val z = java.util.Calendar.getInstance().apply { timeInMillis = e.abfahrtMs }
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
                        entwurf = Streckeneditor.mitAbfahrt(e, neu.timeInMillis)
                        uhr = false
                    }) { Text("Übernehmen") }
                },
                dismissButton = { TextButton(onClick = { uhr = false }) { Text("Abbrechen") } },
            )
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Haltauswahl(titel: String, halte: List<Pair<Int, String>>, gewaehlt: Int, waehlen: (Int) -> Unit) {
    var offen by remember { mutableStateOf(false) }
    ExposedDropdownMenuBox(expanded = offen, onExpandedChange = { offen = it }) {
        OutlinedTextField(
            value = halte.firstOrNull { it.first == gewaehlt }?.second ?: "",
            onValueChange = {}, readOnly = true, label = { Text(titel) },
            trailingIcon = { ExposedDropdownMenuDefaults.TrailingIcon(offen) },
            modifier = Modifier.fillMaxWidth().menuAnchor(ExposedDropdownMenuAnchorType.PrimaryNotEditable),
        )
        ExposedDropdownMenu(expanded = offen, onDismissRequest = { offen = false }) {
            for ((i, name) in halte) DropdownMenuItem(text = { Text(name) }, onClick = { waehlen(i); offen = false })
        }
    }
}
