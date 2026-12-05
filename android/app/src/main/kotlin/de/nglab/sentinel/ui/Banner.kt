package de.nglab.sentinel.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.Alignment
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.getValue
import androidx.compose.material3.Icon
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Button
import androidx.compose.material.icons.filled.Report
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.Icons
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import de.nglab.sentinel.kern.lage.Dringlichkeit
import de.nglab.sentinel.kern.lage.Meldung
import de.nglab.sentinel.kern.lage.Meldungen
import kotlinx.coroutines.delay

/**
 * Banner oben für Meldungen wie auf iOS: volle Farbe nach Stufe (grün, gelb mit schwarzer Schrift, rot) mit Symbol,
 * „Öffnen“ bei Meldungen aus einer anderen Instanz; Antippen oder nach oben Wischen schließt, sonst nach der Anzeigedauer.
 */
@Composable
fun Banner(m: Meldung?, oeffnen: (String) -> Unit = {}, weg: () -> Unit) {
    LaunchedEffect(m) {
        val dauer = m?.let { Meldungen.anzeigedauerMs(it) } ?: return@LaunchedEffect
        delay(dauer)
        weg()
    }
    AnimatedVisibility(visible = m != null, enter = slideInVertically { -it }, exit = slideOutVertically { -it }) {
        val meldung = m ?: return@AnimatedVisibility
        val (farbe, schrift, symbol) = when (meldung.dringlichkeit) {
            Dringlichkeit.Hinweis -> Triple(Color(0xFF34C759), Color.White, Icons.Filled.CheckCircle)
            Dringlichkeit.Wichtig -> Triple(Color(0xFFFFCC00), Color.Black, Icons.Filled.Warning)
            else -> Triple(Color(0xFFFF3B30), Color.White, Icons.Filled.Report)
        }
        var zug by remember(meldung) { mutableFloatStateOf(0f) }
        Surface(
            color = farbe, contentColor = schrift,
            shape = RoundedCornerShape(20.dp),
            shadowElevation = 8.dp,
            modifier = Modifier.statusBarsPadding().padding(horizontal = 16.dp, vertical = 4.dp).fillMaxWidth()
                .pointerInput(meldung) {
                    detectVerticalDragGestures(onDragEnd = { if (zug < -10f) weg(); zug = 0f }) { _, d -> zug += d }
                }
                .clickable(onClickLabel = "Schließen", onClick = weg).testTag("Banner"),
        ) {
            Row(Modifier.padding(14.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top) {
                Icon(symbol, null, Modifier.size(28.dp))
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(meldung.titel, fontWeight = FontWeight.Bold)
                    if (meldung.text.isNotBlank()) Text(meldung.text, style = MaterialTheme.typography.bodyMedium, maxLines = 3)
                }
                Meldungen.instanz(meldung)?.let { id ->
                    Button(
                        onClick = { oeffnen(id); weg() },
                        colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = Color.Black),
                    ) { Text("Öffnen", fontWeight = FontWeight.SemiBold) }
                }
            }
        }
    }
}
