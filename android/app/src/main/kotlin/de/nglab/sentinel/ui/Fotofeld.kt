package de.nglab.sentinel.ui

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.PhotoCamera
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import de.nglab.sentinel.AppModell
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Formularzeile für ein einzelnes Foto (wie auf iOS): Vorschau, Titel und Hinweis; Antippen bietet Aufnehmen,
 * Auswählen, Ersetzen oder Entfernen in einem Auswahlblatt an.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Fotofeld(modell: AppModell, titel: String, blobId: String?, aendern: (String?) -> Unit) {
    val kontext = LocalContext.current
    val bereich = rememberCoroutineScope()
    var optionen by remember { mutableStateOf(false) }
    var laedt by remember { mutableStateOf(false) }
    var fehler by remember { mutableStateOf<String?>(null) }
    var kameraUri by remember { mutableStateOf<Uri?>(null) }

    fun laden(uri: Uri) {
        val api = modell.api ?: run { fehler = "Keine Verbindung zum Server."; return }
        laedt = true
        bereich.launch {
            runCatching {
                val daten = withContext(Dispatchers.IO) { Bildspeicher.verkleinern(kontext, uri) } ?: error("Bild konnte nicht geladen werden.")
                api.hochladen(daten, "image/jpeg").id
            }.onSuccess { aendern(it); fehler = null }.onFailure { fehler = it.message ?: "Hochladen fehlgeschlagen." }
            laedt = false
        }
    }

    val mediathek = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri -> uri?.let(::laden) }
    val kamera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok -> if (ok) kameraUri?.let(::laden) }

    Row(
        Modifier.fillMaxWidth().clickable(enabled = !laedt) { optionen = true }.padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Box(Modifier.size(64.dp), contentAlignment = Alignment.Center) {
            if (blobId != null) ServerBild(modell, blobId, Modifier.fillMaxSize()) else Fotoplatzhalter()
            if (laedt) CircularProgressIndicator(Modifier.size(24.dp), strokeWidth = 2.dp)
        }
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(titel)
            Text(
                if (blobId == null) "Tippen, um ein Foto hinzuzufügen" else "Tippen zum Ersetzen oder Entfernen",
                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            fehler?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.error) }
        }
    }

    if (optionen) {
        ModalBottomSheet(onDismissRequest = { optionen = false }) {
            Text(titel, style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(horizontal = 24.dp, vertical = 8.dp))
            ListItem(
                headlineContent = { Text(if (blobId == null) "Foto aufnehmen" else "Neues Foto aufnehmen") },
                leadingContent = { Icon(Icons.Filled.PhotoCamera, null) },
                modifier = Modifier.clickable {
                    optionen = false
                    val datei = File(kontext.cacheDir, "fotos").apply { mkdirs() }.let { File(it, "aufnahme-${System.currentTimeMillis()}.jpg") }
                    val uri = FileProvider.getUriForFile(kontext, "${kontext.packageName}.dateien", datei)
                    kameraUri = uri
                    kamera.launch(uri)
                },
            )
            ListItem(
                headlineContent = { Text(if (blobId == null) "Aus Mediathek wählen" else "Durch Foto aus Mediathek ersetzen") },
                leadingContent = { Icon(Icons.Filled.PhotoLibrary, null) },
                modifier = Modifier.clickable {
                    optionen = false
                    mediathek.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                },
            )
            if (blobId != null) ListItem(
                headlineContent = { Text("Foto entfernen") },
                leadingContent = { Icon(Icons.Filled.Delete, null) },
                colors = ListItemDefaults.colors(headlineColor = MaterialTheme.colorScheme.error, leadingIconColor = MaterialTheme.colorScheme.error),
                modifier = Modifier.clickable { optionen = false; aendern(null) },
            )
            Box(Modifier.padding(bottom = 24.dp))
        }
    }
}

/** Gestrichelte Kachel mit Kamera (wie auf iOS). */
@Composable
fun Fotoplatzhalter() {
    val farbe = MaterialTheme.colorScheme.onSurfaceVariant
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            drawRoundRect(farbe.copy(alpha = 0.12f), cornerRadius = CornerRadius(12.dp.toPx()))
            drawRoundRect(
                farbe.copy(alpha = 0.45f), cornerRadius = CornerRadius(12.dp.toPx()),
                style = Stroke(width = 1.5.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 4.dp.toPx()))),
            )
        }
        Icon(Icons.Filled.PhotoCamera, null, tint = farbe)
    }
}
