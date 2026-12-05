package de.nglab.sentinel.ui

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.InsertDriveFile
import androidx.compose.material.icons.filled.AudioFile
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.PhotoCamera
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.filled.SwapHoriz
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.FileProvider
import de.nglab.sentinel.AppModell
import de.nglab.sentinel.kern.lage.Anhaenge
import de.nglab.sentinel.kern.modell.Anhang
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Was nach dem Schließen des Auswahlblatts geschieht (nie zwei Ansichten gleichzeitig). */
private sealed interface AnhangBlatt {
    data object Quellen : AnhangBlatt
    data class Aktionen(val a: Anhang) : AnhangBlatt
}

/**
 * Abschnitt „Fotos und Dateien (n)“ wie auf iOS, in Material: Kacheln für Fotos und Dateien, dazu die gestrichelte
 * Kachel „Hinzufügen“ (Foto aufnehmen, Fotos aus Mediathek, Datei). Antippen bietet Ansehen, Titelbild, Ersetzen und
 * Entfernen; nur zum Ansehen öffnet es direkt. Fotos im Vollbild mit Zoom, Dateien in der passenden App.
 */
@OptIn(ExperimentalLayoutApi::class, ExperimentalMaterial3Api::class)
@Composable
fun AnhangListe(
    modell: AppModell,
    anhaenge: List<Anhang>,
    titelfoto: String? = null,
    nurAnsehen: Boolean = false,
    hinzufuegen: (Anhang) -> Unit,
    ersetzen: ((String, Anhang) -> Unit)? = null,
    entfernen: (String) -> Unit,
    alsTitelfoto: ((String) -> Unit)? = null,
) {
    val kontext = LocalContext.current
    val bereich = rememberCoroutineScope()
    var blatt by remember { mutableStateOf<AnhangBlatt?>(null) }
    var ersetzt by remember { mutableStateOf<String?>(null) }
    var laufend by remember { mutableIntStateOf(0) }
    var fehler by remember { mutableStateOf<String?>(null) }
    var foto by remember { mutableStateOf<Anhang?>(null) }
    var kameraUri by remember { mutableStateOf<Uri?>(null) }

    fun laden(daten: ByteArray, mime: String, name: String) {
        val api = modell.api ?: return
        if (daten.size > Anhaenge.MAX_BYTES) { fehler = Anhaenge.ZU_GROSS; return }
        laufend++
        bereich.launch {
            runCatching { Anhaenge.aus(api.hochladen(daten, mime), name) }
                .onSuccess { neu ->
                    val alt = ersetzt
                    if (alt != null && ersetzen != null) { ersetzen(alt, neu); ersetzt = null } else hinzufuegen(neu)
                    fehler = null
                }
                .onFailure { fehler = it.message ?: "Hochladen fehlgeschlagen." }
            laufend--
        }
    }

    fun foto(uri: Uri, name: String = "Foto.jpg") {
        bereich.launch {
            val daten = withContext(Dispatchers.IO) { Bildspeicher.verkleinern(kontext, uri) }
            if (daten == null) fehler = Anhaenge.UNLESBAR else laden(daten, "image/jpeg", name)
        }
    }

    val mediathek = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia(Anhaenge.MEDIATHEK_AUF_EINMAL)) { uris ->
        (if (ersetzt != null) uris.take(1) else uris).forEach { foto(it) }
    }
    val einzeln = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri -> uri?.let { foto(it) } }
    val kamera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok -> if (ok) kameraUri?.let { foto(it) } }
    val dateien = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        for (uri in uris) {
            val mime = kontext.contentResolver.getType(uri) ?: "application/octet-stream"
            val name = dateiname(kontext, uri)
            if (mime.startsWith("image/")) foto(uri, name) else bereich.launch {
                val daten = withContext(Dispatchers.IO) { runCatching { kontext.contentResolver.openInputStream(uri)?.use { it.readBytes() } }.getOrNull() }
                if (daten == null) fehler = Anhaenge.UNLESBAR else laden(daten, mime, name)
            }
        }
    }

    fun ansehen(a: Anhang) {
        if (Anhaenge.istBild(a)) foto = a else bereich.launch { oeffnen(kontext, modell, a) }
    }

    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(
            Anhaenge.ueberschrift(anhaenge.size),
            style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary,
        )
        if (anhaenge.isNotEmpty() || !nurAnsehen) {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                for (a in anhaenge) {
                    val titel = alsTitelfoto != null && titelfoto == a.blobId && Anhaenge.istBild(a)
                    Kachel(modell, a, titel) { if (nurAnsehen) ansehen(a) else blatt = AnhangBlatt.Aktionen(a) }
                }
                if (!nurAnsehen && Anhaenge.kannHinzufuegen(anhaenge)) {
                    Box(
                        Modifier.size(96.dp).clickable(enabled = laufend == 0) { ersetzt = null; blatt = AnhangBlatt.Quellen }
                            .semantics { contentDescription = "Foto oder Datei hinzufügen" },
                        contentAlignment = Alignment.Center,
                    ) {
                        Fotoplatzhalter()
                        if (laufend > 0) CircularProgressIndicator(Modifier.size(22.dp), strokeWidth = 2.dp)
                        else Text("Hinzufügen", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = 14.dp))
                    }
                }
            }
        }
        fehler?.let {
            ListItem(
                headlineContent = { Text(it) },
                leadingContent = { Icon(Icons.Filled.Warning, null) },
                colors = ListItemDefaults.colors(headlineColor = MaterialTheme.colorScheme.tertiary, leadingIconColor = MaterialTheme.colorScheme.tertiary),
            )
        }
        if (!nurAnsehen && alsTitelfoto != null && anhaenge.any { Anhaenge.istBild(it) }) {
            Text(Anhaenge.TITELBILD_HINWEIS, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }

    blatt?.let { b ->
        ModalBottomSheet(onDismissRequest = { blatt = null }) {
            when (b) {
                AnhangBlatt.Quellen -> {
                    Text(if (ersetzt == null) "Hinzufügen" else "Foto ersetzen", style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(horizontal = 24.dp, vertical = 8.dp))
                    Blattzeile("Foto aufnehmen", Icons.Filled.PhotoCamera) {
                        blatt = null
                        val datei = File(kontext.cacheDir, "fotos").apply { mkdirs() }.let { File(it, "aufnahme-${System.currentTimeMillis()}.jpg") }
                        val uri = FileProvider.getUriForFile(kontext, "${kontext.packageName}.dateien", datei)
                        kameraUri = uri
                        kamera.launch(uri)
                    }
                    Blattzeile(if (ersetzt == null) "Fotos aus Mediathek" else "Foto aus Mediathek", Icons.Filled.PhotoLibrary) {
                        blatt = null
                        val anfrage = PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                        if (ersetzt == null) mediathek.launch(anfrage) else einzeln.launch(anfrage)
                    }
                    if (ersetzt == null) Blattzeile("Datei", Icons.Filled.Description) { blatt = null; dateien.launch(arrayOf("*/*")) }
                }
                is AnhangBlatt.Aktionen -> {
                    val a = b.a
                    Text(Anhaenge.beschriftung(a), style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(horizontal = 24.dp, vertical = 8.dp))
                    Blattzeile("Ansehen", Icons.Filled.Visibility) { blatt = null; ansehen(a) }
                    if (Anhaenge.istBild(a)) {
                        if (alsTitelfoto != null && titelfoto != a.blobId) Blattzeile("Als Titelbild verwenden", Icons.Filled.Star) { blatt = null; alsTitelfoto(a.blobId) }
                        Blattzeile("Ersetzen", Icons.Filled.SwapHoriz) { blatt = null; ersetzt = a.blobId; blatt = AnhangBlatt.Quellen }
                    }
                    Blattzeile("Entfernen", Icons.Filled.Delete, rot = true) { blatt = null; entfernen(a.blobId) }
                }
            }
            Box(Modifier.padding(bottom = 24.dp))
        }
    }

    foto?.let { a -> Fotoansicht(modell, a.blobId, a.name.ifBlank { "Foto" }) { foto = null } }
}

@Composable
private fun Blattzeile(titel: String, symbol: androidx.compose.ui.graphics.vector.ImageVector, rot: Boolean = false, aktion: () -> Unit) {
    ListItem(
        headlineContent = { Text(titel, fontWeight = FontWeight.Medium) },
        leadingContent = { Icon(symbol, null) },
        colors = if (rot) ListItemDefaults.colors(headlineColor = MaterialTheme.colorScheme.error, leadingIconColor = MaterialTheme.colorScheme.error) else ListItemDefaults.colors(),
        modifier = Modifier.clickable(onClick = aktion),
    )
}

/** Kachel eines Anhangs: Foto füllend, Datei mit Symbol und Name; das Titelbild trägt eine Kapsel unten links. */
@Composable
private fun Kachel(modell: AppModell, a: Anhang, titel: Boolean, tippen: () -> Unit) {
    Box(
        Modifier.size(96.dp).clickable(onClick = tippen).semantics { contentDescription = if (titel) "Titelbild" else Anhaenge.beschriftung(a) },
    ) {
        if (Anhaenge.istBild(a)) {
            ServerBild(modell, a.blobId, Modifier.fillMaxSize())
        } else {
            Surface(Modifier.fillMaxSize(), shape = RoundedCornerShape(12.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh) {
                Column(Modifier.padding(6.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically)) {
                    Icon(if (Anhaenge.istAudio(a)) Icons.Filled.AudioFile else Icons.AutoMirrored.Filled.InsertDriveFile, null)
                    Text(Anhaenge.beschriftung(a), style = MaterialTheme.typography.labelSmall, maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
                }
            }
        }
        if (titel) {
            Surface(Modifier.align(Alignment.BottomStart).padding(5.dp), shape = RoundedCornerShape(50), color = MaterialTheme.colorScheme.surface.copy(alpha = 0.85f)) {
                Text("Titelbild", style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.Bold, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
            }
        }
    }
}

/** Fotoansicht im Vollbild: Schließen und Teilen bleiben sichtbar, Zoomen mit zwei Fingern oder Doppeltipp. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Fotoansicht(modell: AppModell, blobId: String, titel: String, schliessen: () -> Unit) {
    val kontext = LocalContext.current
    var bild by remember(blobId) { mutableStateOf<ImageBitmap?>(null) }
    var massstab by remember { mutableFloatStateOf(1f) }
    var versatz by remember { mutableStateOf(Offset.Zero) }
    LaunchedEffect(blobId) { bild = Bildspeicher.laden(modell, blobId) }
    Dialog(onDismissRequest = schliessen, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Scaffold(
            topBar = {
                TopAppBar(
                    title = { Text(titel, maxLines = 1) },
                    navigationIcon = { IconButton(onClick = schliessen) { Icon(Icons.Filled.Close, "Schließen") } },
                    actions = { bild?.let { b -> IconButton(onClick = { teilen(kontext, b, titel) }) { Icon(Icons.Filled.Share, "Teilen") } } },
                )
            },
        ) { innen ->
            Box(Modifier.fillMaxSize().padding(innen).background(MaterialTheme.colorScheme.surface), contentAlignment = Alignment.Center) {
                val b = bild
                if (b == null) CircularProgressIndicator() else Image(
                    b, titel,
                    Modifier.fillMaxSize()
                        .pointerInput(Unit) {
                            detectTransformGestures { _, schwenk, zoom, _ ->
                                massstab = (massstab * zoom).coerceIn(1f, 6f)
                                versatz = if (massstab > 1f) versatz + schwenk else Offset.Zero
                            }
                        }
                        .pointerInput(Unit) {
                            detectTapGestures(onDoubleTap = {
                                if (massstab > 1f) { massstab = 1f; versatz = Offset.Zero } else massstab = 2.5f
                            })
                        }
                        .graphicsLayer(scaleX = massstab, scaleY = massstab, translationX = versatz.x, translationY = versatz.y),
                    contentScale = ContentScale.Fit,
                )
            }
        }
    }
}

private fun teilen(kontext: Context, bild: ImageBitmap, titel: String) {
    val datei = File(kontext.cacheDir, "fotos").apply { mkdirs() }.let { File(it, "teilen-${System.currentTimeMillis()}.jpg") }
    datei.outputStream().use { bild.asAndroidBitmap().compress(Bitmap.CompressFormat.JPEG, 90, it) }
    val uri = FileProvider.getUriForFile(kontext, "${kontext.packageName}.dateien", datei)
    val absicht = Intent(Intent.ACTION_SEND).setType("image/jpeg").putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    kontext.startActivity(Intent.createChooser(absicht, titel))
}

/** Datei vom Server holen und in der passenden App öffnen (wie die Systemvorschau auf iOS). */
private suspend fun oeffnen(kontext: Context, modell: AppModell, a: Anhang) {
    val api = modell.api ?: return
    val datei = withContext(Dispatchers.IO) {
        runCatching {
            val name = a.name.ifBlank { a.blobId }.replace("/", "_")
            File(kontext.cacheDir, "fotos").apply { mkdirs() }.let { File(it, "${a.blobId.take(8)}-$name") }.also { it.writeBytes(api.datei(a.blobId)) }
        }.getOrNull()
    } ?: return
    val uri = FileProvider.getUriForFile(kontext, "${kontext.packageName}.dateien", datei)
    val mime = a.mime.ifBlank { MimeTypeMap.getSingleton().getMimeTypeFromExtension(datei.extension) ?: "*/*" }
    runCatching { kontext.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, mime).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)) }
}

private fun dateiname(kontext: Context, uri: Uri): String = runCatching {
    kontext.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
}.getOrNull() ?: "Datei"
