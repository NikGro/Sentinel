package de.nglab.sentinel.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import de.nglab.sentinel.AppModell
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.oepnv.Oepnvverbindung
import de.nglab.sentinel.kern.oepnv.Verbindungen
import kotlinx.coroutines.delay

/**
 * Zu Fuß mit Bus und Bahn: Verbindungen zum Navigationsziel, dann die Schrittfolge (aktueller Schritt hervorgehoben).
 * Die gewählte Verbindung zeichnet die Karte statt der Fußroute. Gleich aufgebaut wie auf iOS.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun VerbindungenAnsicht(modell: AppModell, von: GeoPunkt?, nach: GeoPunkt?, schliessen: () -> Unit) {
    val gewaehlt by modell.oepnvVerbindung.collectAsStateWithLifecycle()
    var liste by remember { mutableStateOf<List<Oepnvverbindung>?>(null) }
    var jetzt by remember { mutableStateOf(System.currentTimeMillis()) }
    LaunchedEffect(von == null, nach) {
        val api = modell.api
        liste = if (api != null && von != null && nach != null) Verbindungen.laden(api, von, nach) else emptyList()
    }
    LaunchedEffect(Unit) { while (true) { delay(15_000); jetzt = System.currentTimeMillis() } }

    Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 32.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        val v = gewaehlt
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (v != null) IconButton(onClick = { modell.oepnvVerbindung.value = null }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Andere Verbindung") }
            Text(if (v != null) Verbindungen.titel(v) else "Mit Bus und Bahn", style = MaterialTheme.typography.titleLarge)
        }
        if (v == null) {
            val l = liste
            when {
                l == null -> Text("Verbindungen werden gesucht …", color = MaterialTheme.colorScheme.onSurfaceVariant)
                l.isEmpty() -> Text("Keine Verbindung gefunden.", color = MaterialTheme.colorScheme.onSurfaceVariant)
                else -> for (c in l) ListItem(
                    headlineContent = { Text(Verbindungen.titel(c)) },
                    supportingContent = {
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(Verbindungen.untertitel(c))
                            FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                for (a in Verbindungen.linien(c)) Linienschild(a.name, a.mode)
                            }
                        }
                    },
                    modifier = Modifier.clickable { modell.oepnvVerbindung.value = c },
                )
            }
        } else {
            Text(Verbindungen.untertitel(v), color = MaterialTheme.colorScheme.onSurfaceVariant)
            val schritte = Verbindungen.schritte(v)
            val aktuell = Verbindungen.aktuell(schritte, jetzt)
            schritte.forEachIndexed { i, s ->
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top, modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
                    Text(s.zeit, fontWeight = if (i == aktuell) FontWeight.Bold else FontWeight.Normal, modifier = Modifier.padding(top = 2.dp))
                    Box(Modifier.padding(top = 6.dp).size(10.dp).background(hexFarbe(s.farbe), CircleShape))
                    Column(Modifier.weight(1f)) {
                        Text(
                            s.titel, fontWeight = if (i == aktuell) FontWeight.Bold else FontWeight.Normal,
                            color = if (i < aktuell) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onSurface,
                        )
                        if (s.zusatz.isNotBlank()) Text(s.zusatz, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    s.linie?.let { Linienschild(it, s.mode, groesse = 12f) }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(onClick = { modell.oepnvVerbindung.value = null; schliessen() }) { Text("Nur zu Fuß") }
                Button(onClick = schliessen) { Text("Zur Karte") }
            }
        }
    }
}
