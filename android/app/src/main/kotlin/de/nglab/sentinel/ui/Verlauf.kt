package de.nglab.sentinel.ui

import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.getValue
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.spur.Verlauf
import de.nglab.sentinel.kern.spur.Zeitraum

/**
 * Leiste unten im Verlauf: Titel mit Schließen (in der Leiste, nicht oben), Zeitraum, Zusammenfassung, Zeitregler
 * und „Auf der Karte behalten“. Gleich aufgebaut wie auf iOS.
 */
@Composable
fun VerlaufLeiste(
    v: Verlauf,
    stand: Int,
    anteil: Float,
    anteilSetzen: (Float) -> Unit,
    zeitraumWaehlen: (Zeitraum) -> Unit,
    behalten: () -> Unit,
    schliessen: () -> Unit,
    stelle: String? = null,
) {
    var frei by remember { mutableStateOf(false) }
    @Suppress("UNUSED_EXPRESSION") stand // neu zeichnen nach dem Laden
    Surface(shape = RoundedCornerShape(24.dp), tonalElevation = 3.dp, shadowElevation = 4.dp, modifier = Modifier.fillMaxWidth().testTag("Verlaufleiste")) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("Verlauf ${v.titel}", style = MaterialTheme.typography.titleMedium, maxLines = 1)
                    Text(v.zusammenfassung(), color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
                }
                IconButton(onClick = schliessen) { Icon(Icons.Filled.Close, "Verlauf schließen") }
            }
            val jetzt = System.currentTimeMillis()
            val mitternacht = java.time.LocalDate.now().atStartOfDay(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                val vorgaben = Verlauf.zeitraeume(jetzt, mitternacht)
                for (z in vorgaben) {
                    FilterChip(selected = v.zeitraum?.titel == z.titel, onClick = { zeitraumWaehlen(z) }, label = { Text(z.titel) })
                }
                val eigener = v.zeitraum?.takeIf { z -> vorgaben.none { it.titel == z.titel } }
                FilterChip(selected = eigener != null, onClick = { frei = true }, label = { Text(eigener?.titel ?: "Von – bis …") })
            }
            v.zeitBei(anteil.toDouble())?.let { t ->
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(Format.uhrzeit(t), style = MaterialTheme.typography.labelLarge)
                    Slider(value = anteil, onValueChange = anteilSetzen, modifier = Modifier.weight(1f))
                }
                Text(stelle ?: v.werteBei(t) ?: "", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            if (v.spur?.punkte?.isNotEmpty() == true) OutlinedButton(onClick = behalten) { Text("Auf der Karte behalten") }
        }
    }
    if (frei) FreierZeitraum(abbrechen = { frei = false }) { von, bis -> frei = false; zeitraumWaehlen(Verlauf.freierZeitraum(von, bis)) }
}

/** Freier Zeitraum: Tage wählen (von 0:00 bis 24:00, höchstens bis jetzt). */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun FreierZeitraum(abbrechen: () -> Unit, waehlen: (Long, Long) -> Unit) {
    val zustand = androidx.compose.material3.rememberDateRangePickerState()
    androidx.compose.material3.DatePickerDialog(
        onDismissRequest = abbrechen,
        confirmButton = {
            androidx.compose.material3.TextButton(
                enabled = zustand.selectedStartDateMillis != null,
                onClick = {
                    val zone = java.time.ZoneId.systemDefault()
                    fun tag(utc: Long) = java.time.Instant.ofEpochMilli(utc).atZone(java.time.ZoneOffset.UTC).toLocalDate()
                    val von = tag(zustand.selectedStartDateMillis!!).atStartOfDay(zone).toInstant().toEpochMilli()
                    val bisTag = tag(zustand.selectedEndDateMillis ?: zustand.selectedStartDateMillis!!)
                    val bis = minOf(bisTag.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli() - 1, System.currentTimeMillis())
                    waehlen(von, bis)
                },
            ) { Text("Laden") }
        },
        dismissButton = { androidx.compose.material3.TextButton(onClick = abbrechen) { Text("Abbrechen") } },
    ) {
        androidx.compose.material3.DateRangePicker(zustand, title = { Text("Zeitraum", Modifier.padding(start = 24.dp, top = 16.dp)) }, modifier = Modifier.weight(1f))
    }
}
