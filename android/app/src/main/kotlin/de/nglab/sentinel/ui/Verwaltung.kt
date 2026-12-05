package de.nglab.sentinel.ui

import androidx.compose.foundation.clickable
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.AddCircle
import androidx.compose.material.icons.filled.Build
import androidx.compose.material.icons.filled.Inventory2
import androidx.compose.material.icons.filled.Layers
import androidx.compose.material.icons.filled.Map
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.PhoneAndroid
import androidx.compose.material.icons.filled.PushPin
import androidx.compose.material.icons.filled.SettingsInputAntenna
import androidx.compose.material.icons.filled.ShowChart
import androidx.compose.material.icons.filled.Fingerprint
import androidx.compose.material.icons.filled.Sensors
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Surface
import androidx.compose.ui.Alignment
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.sp
import androidx.activity.compose.BackHandler
import de.nglab.sentinel.kern.netz.Verbindungszustand
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material.icons.automirrored.filled.ExitToApp
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.GpsFixed
import de.nglab.sentinel.AppModell
import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.lage.AppSperre
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import de.nglab.sentinel.kern.lage.Verwaltung
import de.nglab.sentinel.kern.modell.Art
import de.nglab.sentinel.kern.modell.Instanz
import de.nglab.sentinel.kern.modell.Versioniert

/** Pfeil am Zeilenende für Zeilen, die eine Seite öffnen. */
@Composable
private fun Pfeil() {
    Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = MaterialTheme.colorScheme.outline)
}

/** Listenzeile mit Symbol, Titel, optional Untertitel und Pfeil (wie eine iOS-Navigationszeile). */
@Composable
private fun Menuezeile(titel: String, bild: androidx.compose.ui.graphics.vector.ImageVector, text: String? = null, farbe: Color? = null, aktion: () -> Unit) {
    ListItem(
        modifier = Modifier.clickable(onClick = aktion).testTag(titel),
        leadingContent = { Icon(bild, null, tint = farbe ?: MaterialTheme.colorScheme.primary) },
        headlineContent = { Text(titel) },
        supportingContent = textZeile(text),
        trailingContent = { Pfeil() },
    )
}

/** Rundes Bild einer Kraft: Foto oder der Spitzname auf farbigem Grund. */
@Composable
fun Kraftbild(modell: AppModell, spitzname: String, foto: String?, groesse: Dp = 44.dp, farbe: Color? = null) {
    val f = farbe ?: MaterialTheme.colorScheme.primary
    if (foto != null) ServerBild(modell, foto, Modifier.size(groesse), rund = groesse / 2)
    else Box(Modifier.size(groesse).background(f.copy(alpha = 0.25f), CircleShape), contentAlignment = Alignment.Center) {
        Text(spitzname, color = f, fontWeight = FontWeight.SemiBold, fontSize = (groesse.value * 0.27f).sp, maxLines = 1, overflow = TextOverflow.Clip)
    }
}

/** Mehr-Tab im Dienst wie auf iOS: Weg ins Hauptmenü, Einsatz (Funkkanal, Ebenen und Pakete), Version. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Mehr(modell: AppModell, stand: LageStand, hauptmenue: () -> Unit) {
    var lage by remember { mutableStateOf(false) }
    var ebenen by remember { mutableStateOf(false) }
    if (ebenen) { ZentraleAnsicht(modell, stand, ZentraleTeil.Ebenen) { ebenen = false }; return }
    val kontext = LocalContext.current
    val version = runCatching { kontext.packageManager.getPackageInfo(kontext.packageName, 0).versionName }.getOrNull() ?: ""
    val name = stand.aktuelleInstanz?.data?.name ?: ""
    Column(Modifier.fillMaxSize()) {
        TopAppBar(title = { Text("Mehr") })
        LazyColumn {
            item { Menuezeile("Hauptmenü", Icons.Filled.Layers, "Im Dienst · Geöffnet: $name", aktion = hauptmenue) }
            item { Fusszeile("Ihr Standort wird mit den eigenen Kräften geteilt, auch im Hintergrund, und nur an den eigenen Sentinel-Server übertragen.") }
            item { Abschnittstitel("Einsatz") }
            item { Menuezeile("Funkkanal und Einsatzinformationen", Icons.Filled.SettingsInputAntenna) { lage = true } }
            item { Menuezeile("Ebenen und Pakete", Icons.Filled.Layers) { ebenen = true } }
            item { Abschnittstitel("Über") }
            item { ListItem(headlineContent = { Text("Version") }, trailingContent = { Text(version) }) }
        }
    }
    if (lage) LageDialog(modell, stand) { lage = false }
}

/** Mehr im Hauptmenü: eigenes Profil, Verwaltung, Sicherheit, Verbindung. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun HauptmenueMehr(modell: AppModell, stand: LageStand) {
    var profil by remember { mutableStateOf(false) }
    var abmelden by remember { mutableStateOf(false) }
    // Unterseiten: Verwaltungsteil, "tracker" (Liste) bzw. "tracker:<id>" (ein Tracker).
    var teil by remember { mutableStateOf<ZentraleTeil?>(null) }
    var seite by remember { mutableStateOf<String?>(null) }
    teil?.let { t -> ZentraleAnsicht(modell, stand, t) { teil = null }; return }
    when {
        seite == "tracker" -> { BackHandler { seite = null }; TrackerListe(modell, stand, { seite = null }) { seite = "tracker:$it" }; return }
        seite?.startsWith("tracker:") == true -> { TrackerDetail(modell, stand, seite!!.removePrefix("tracker:")) { seite = "tracker" }; return }
    }
    val zustand by modell.verbindungszustand.collectAsStateWithLifecycle()
    val zugang by modell.zugang.collectAsStateWithLifecycle()
    val sperre by modell.sperreAn.collectAsStateWithLifecycle()
    val frist by modell.sperreFrist.collectAsStateWithLifecycle()
    Column(Modifier.fillMaxSize()) {
        TopAppBar(title = { Text("Mehr") })
        LazyColumn {
            stand.ich?.let { ich ->
                item {
                    ListItem(
                        modifier = Modifier.clickable { profil = true },
                        leadingContent = { Kraftbild(modell, ich.data.spitzname, ich.data.fotoBlob, 52.dp) },
                        headlineContent = { Text(ich.data.spitzname, style = MaterialTheme.typography.titleLarge) },
                        supportingContent = { Text(listOf(ich.data.name, ich.data.dienststelle).filter { it.isNotBlank() }.joinToString(", ")) },
                        trailingContent = { Pfeil() },
                    )
                }
                item { Fusszeile("Profil bearbeiten: Spitzname, Name, Dienststelle und Foto.") }
            }
            item { Abschnittstitel("Verwaltung") }
            item { Menuezeile("Geräte und Zugangscode", Icons.Filled.PhoneAndroid) { teil = ZentraleTeil.Geraete } }
            item { Menuezeile("GPS-Tracker", Icons.Filled.Sensors) { seite = "tracker" } }
            item { Menuezeile("Argus Predict", Icons.Filled.ShowChart) { teil = ZentraleTeil.Argus } }
            item { Abschnittstitel("Sicherheit") }
            item {
                ListItem(
                    leadingContent = { Icon(Icons.Filled.Fingerprint, null, tint = MaterialTheme.colorScheme.primary) },
                    headlineContent = { Text("App-Sperre") },
                    trailingContent = { androidx.compose.material3.Switch(checked = sperre, onCheckedChange = { modell.sperreSetzen(it, frist) }) },
                )
            }
            if (sperre) item {
                Box(Modifier.padding(horizontal = 16.dp)) {
                    Auswahl("Sperren", AppSperre.fristen.map { it.sekunden to it.titel }, frist) { modell.sperreSetzen(true, it) }
                }
            }
            item { Fusszeile("Beim Verlassen wird die App gesperrt und erst nach Fingerabdruck, Gesicht oder Gerätecode wieder freigegeben." + if (android.os.Build.VERSION.SDK_INT >= 33) " In der App-Übersicht sind nie Einsatzdaten zu sehen." else "") }
            item { Abschnittstitel("Verbindung") }
            item { ListItem(headlineContent = { Text("Server") }, trailingContent = { Text(zugang?.server?.let { runCatching { java.net.URI(it).host }.getOrNull() } ?: "–") }) }
            item {
                ListItem(headlineContent = { Text("Zustand") }, trailingContent = {
                    Text(when (zustand) { Verbindungszustand.Verbunden -> "Verbunden"; Verbindungszustand.Verbinde -> "Verbindet"; else -> "Getrennt" })
                })
            }
            item { Abschnittstitel("Über") }
            item {
                val kontext = LocalContext.current
                val version = runCatching { kontext.packageManager.getPackageInfo(kontext.packageName, 0).let { "${it.versionName} (${it.longVersionCode})" } }.getOrNull() ?: ""
                ListItem(headlineContent = { Text("Version") }, trailingContent = { Text(version) })
            }
            item { ListItem(headlineContent = { Text("Gerät abmelden", color = MaterialTheme.colorScheme.error) }, modifier = Modifier.clickable { abmelden = true }) }
        }
    }
    if (profil) stand.ich?.let { ich -> ProfilDialog(modell, ich.id, ich.data) { profil = false } }
    if (abmelden) {
        AlertDialog(
            onDismissRequest = { abmelden = false },
            title = { Text("Abmelden?") },
            text = { Text("Die Anmeldung und alle Einsatzdaten werden von diesem Gerät entfernt.") },
            confirmButton = { TextButton(onClick = { abmelden = false; modell.abmelden() }) { Text("Abmelden", color = MaterialTheme.colorScheme.error) } },
            dismissButton = { TextButton(onClick = { abmelden = false }) { Text("Abbrechen") } },
        )
    }
}

/** Eigenes Profil wie auf iOS: Pflichtangaben, optional Profilbild und Handynummer, darunter „Dieses Gerät abmelden“. */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun ProfilDialog(modell: AppModell, id: String, f: de.nglab.sentinel.kern.modell.Fahnder, schliessen: () -> Unit) {
    var name by remember { mutableStateOf(f.name) }
    var spitzname by remember { mutableStateOf(f.spitzname) }
    var dienststelle by remember { mutableStateOf(f.dienststelle) }
    var telefon by remember { mutableStateOf(f.telefon) }
    var foto by remember { mutableStateOf(f.fotoBlob) }
    var abmelden by remember { mutableStateOf(false) }
    val fehlt = Verwaltung.profilFehlt(spitzname)
    androidx.compose.ui.window.Dialog(onDismissRequest = schliessen, properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)) {
        androidx.compose.material3.Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.surface) {
            Column(Modifier.fillMaxSize()) {
                androidx.compose.material3.TopAppBar(
                    title = { Text("Profil") },
                    navigationIcon = { TextButton(onClick = schliessen) { Text("Abbrechen") } },
                    actions = {
                        androidx.compose.material3.Button(
                            onClick = { modell.lage.setzen(Art.Fahnder, id, Verwaltung.profilMitFoto(Verwaltung.profil(f, name, spitzname, dienststelle, telefon), foto)); schliessen() },
                            enabled = fehlt == null, modifier = Modifier.padding(end = 8.dp),
                        ) { Text("Sichern") }
                    },
                )
                Column(Modifier.verticalScroll(androidx.compose.foundation.rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Abschnittstitel("Pflichtangaben")
                    OutlinedTextField(name, { name = it }, placeholder = { Text("Name") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                    OutlinedTextField(spitzname, { spitzname = it }, placeholder = { Text("Spitzname") }, singleLine = true, isError = fehlt != null, modifier = Modifier.fillMaxWidth())
                    OutlinedTextField(dienststelle, { dienststelle = it }, placeholder = { Text("Dienststelle") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                    Fusszeile("Der Spitzname erscheint auf der Karte, solange Sie zu Fuß unterwegs sind. Im Fahrzeug steht dort dessen Funkrufname.")
                    Abschnittstitel("Optional")
                    Fotofeld(modell, "Profilbild", foto) { foto = it }
                    OutlinedTextField(
                        telefon, { telefon = it }, placeholder = { Text("Handynummer") }, singleLine = true, modifier = Modifier.fillMaxWidth(),
                        keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Phone),
                    )
                    androidx.compose.material3.HorizontalDivider()
                    TextButton(onClick = { abmelden = true }, modifier = Modifier.fillMaxWidth()) { Text("Dieses Gerät abmelden", color = MaterialTheme.colorScheme.error) }
                }
            }
        }
    }
    if (abmelden) AlertDialog(
        onDismissRequest = { abmelden = false },
        title = { Text("Dieses Gerät vom Server abmelden?") },
        text = { Text("Alle Einsatzdaten werden von diesem Gerät entfernt. Für eine erneute Anmeldung wird der Zugangscode benötigt.") },
        confirmButton = { TextButton(onClick = { abmelden = false; modell.abmelden() }) { Text("Abmelden", color = MaterialTheme.colorScheme.error) } },
        dismissButton = { TextButton(onClick = { abmelden = false }) { Text("Abbrechen") } },
    )
}

@Composable
private fun LageDialog(modell: AppModell, stand: LageStand, schliessen: () -> Unit) {
    var kanal by remember { mutableStateOf(stand.einsatz.funkkanal ?: "") }
    var titel by remember { mutableStateOf(stand.einsatz.titel) }
    var hinweise by remember { mutableStateOf(stand.einsatz.hinweise) }
    AlertDialog(
        onDismissRequest = schliessen,
        title = { Text("Funkkanal und Lage") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(kanal, { kanal = it }, label = { Text("Funkkanal") }, singleLine = true)
                OutlinedTextField(titel, { titel = it }, label = { Text("Lage") }, singleLine = true)
                OutlinedTextField(hinweise, { hinweise = it }, label = { Text("Hinweise") }, minLines = 3)
            }
        },
        confirmButton = {
            TextButton(onClick = {
                if (kanal.trim() != (stand.einsatz.funkkanal ?: "")) modell.lage.funkkanalSetzen(kanal.trim().ifBlank { null })
                if (titel != stand.einsatz.titel || hinweise != stand.einsatz.hinweise) modell.lage.lageSetzen(titel.trim(), hinweise)
                schliessen()
            }) { Text("Sichern") }
        },
        dismissButton = { TextButton(onClick = schliessen) { Text("Abbrechen") } },
    )
}

/** Hauptmenü wie auf iOS: Tabs „Instanzen“ und „Mehr“. */
@Composable
fun Hauptmenue(modell: AppModell, stand: LageStand, schliessen: () -> Unit) {
    var tab by remember { mutableStateOf(0) }
    Scaffold(bottomBar = {
        NavigationBar {
            NavigationBarItem(selected = tab == 0, onClick = { tab = 0 }, icon = { Icon(Icons.Filled.Layers, null) }, label = { Text("Instanzen") }, modifier = Modifier.testTag("Tab Instanzen"))
            NavigationBarItem(selected = tab == 1, onClick = { tab = 1 }, icon = { Icon(Icons.Filled.MoreHoriz, null) }, label = { Text("Mehr") }, modifier = Modifier.testTag("Tab Mehr"))
        }
    }) { innen ->
        Box(Modifier.fillMaxSize().padding(innen)) {
            if (tab == 0) Instanzen(modell, stand, schliessen) else HauptmenueMehr(modell, stand)
        }
    }
}

/** Instanzen öffnen, beitreten, anlegen, umbenennen, löschen; Sonderbereiche (dauerhafte Orte, Pakete). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Instanzen(modell: AppModell, stand: LageStand, schliessen: () -> Unit) {
    var neu by remember { mutableStateOf<Boolean?>(null) } // true = Paket, false = Instanz
    var umbenennen by remember { mutableStateOf<Versioniert<Instanz>?>(null) }
    var loeschen by remember { mutableStateOf<Versioniert<Instanz>?>(null) }
    var pakete by remember { mutableStateOf(false) }
    if (pakete) {
        BackHandler { pakete = false }
        PaketListe(modell, stand, zurueck = { pakete = false }, schliessen = schliessen, neu = { neu = true }, umbenennen = { umbenennen = it }, loeschen = { loeschen = it })
    } else Column(Modifier.fillMaxSize()) {
        TopAppBar(title = { Text("Hauptmenü") }, actions = { if (stand.imDienst) TextButton(onClick = schliessen) { Text("Zur Lage") } })
        LazyColumn(Modifier.fillMaxSize()) {
            item { Abschnittstitel("Meine Instanzen") }
            items(stand.eigeneInstanzen, key = { it.id }) { i ->
                // Wie auf iOS: Antippen öffnet, nach links wischen verlässt (auch die Standardinstanz).
                WischAktion("Verlassen", Icons.AutoMirrored.Filled.ExitToApp, { modell.lage.instanzVerlassen(i.id) }) {
                    InstanzZeile(stand, i, oeffnen = {
                        if (i.id != stand.instanz || !stand.imDienst) modell.lage.instanzWechseln(i.id)
                        schliessen()
                    }, umbenennen = { umbenennen = i }, loeschen = { loeschen = i }, verlassen = { modell.lage.instanzVerlassen(i.id) })
                }
            }
            item {
                ListItem(
                    modifier = Modifier.clickable { neu = false }.testTag("Neue Instanz"),
                    leadingContent = { Icon(Icons.Filled.AddCircle, null, tint = MaterialTheme.colorScheme.primary) },
                    headlineContent = { Text("Neue Instanz", color = MaterialTheme.colorScheme.primary) },
                )
            }
            item { Fusszeile("Antippen öffnet, nach links wischen verlässt. Jede Instanz hat ihre eigene Lage, eigene Ziele, Chats, A-Position und Notrufe. Geöffnet ist immer genau eine. Aus den anderen kommen A-Position und Notruf als Hinweis. Löschen lässt sich eine Instanz nach dem Verlassen unter „Weitere Instanzen“.") }
            if (stand.andereInstanzen.isNotEmpty()) {
                item { Abschnittstitel("Weitere Instanzen") }
                items(stand.andereInstanzen, key = { it.id }) { i ->
                    // Antippen tritt bei, nach links wischen löscht.
                    val zeile = @Composable {
                        ListItem(
                            modifier = Modifier.clickable { modell.lage.instanzBeitreten(i.id) },
                            headlineContent = { Text(i.data.name) },
                            supportingContent = { Text(Verwaltung.mitglieder(i)) },
                            trailingContent = { Pfeil() },
                        )
                    }
                    if (Verwaltung.darfLoeschen(i)) WischAktion("Löschen", Icons.Filled.Delete, { loeschen = i }) { zeile() } else zeile()
                }
                item { Fusszeile("Antippen tritt bei, nach links wischen löscht.") }
            }
            item { Abschnittstitel("Sonderbereiche") }
            item {
                Surface(color = SentinelFarben.sonderbereich.copy(alpha = 0.12f), shape = androidx.compose.foundation.shape.RoundedCornerShape(16.dp), modifier = Modifier.padding(horizontal = 12.dp)) {
                    Column {
                        Sonderzeile("Dauerhafte Orte bearbeiten", "Gilt in allen Instanzen. Nur Werkzeuge für Markierungen.", Icons.Filled.PushPin) {
                            modell.dauerhaftOffen.value = true
                            schliessen()
                        }
                        HorizontalDivider()
                        Sonderzeile("Paket vorbereiten", "Pakete anlegen und bearbeiten, dann in einen Einsatz übernehmen.", Icons.Filled.Inventory2) { pakete = true }
                    }
                }
            }
            item { Spacer(Modifier.size(24.dp)) }
        }
    }
    neu?.let { paket ->
        NamenDialog(if (paket) "Neues Paket" else "Neue Instanz", "", "") { name, beschreibung ->
            if (name != null) modell.lage.instanzErstellen(name.trim(), beschreibung.trim(), paket)
            neu = null
        }
    }
    umbenennen?.let { i ->
        NamenDialog("Umbenennen", i.data.name, i.data.beschreibung) { name, beschreibung ->
            if (name != null) modell.lage.instanzBearbeiten(i.id, name.trim(), beschreibung.trim())
            umbenennen = null
        }
    }
    loeschen?.let { i ->
        AlertDialog(
            onDismissRequest = { loeschen = null },
            title = { Text("„${i.data.name}“ löschen?") },
            text = { Text("Lage, Ziele, Chats und Bestreifung dieser Instanz werden für alle Mitglieder gelöscht. Das lässt sich nicht rückgängig machen.") },
            confirmButton = { TextButton(onClick = { modell.lage.instanzLoeschen(i.id); loeschen = null }) { Text("Löschen", color = MaterialTheme.colorScheme.error) } },
            dismissButton = { TextButton(onClick = { loeschen = null }) { Text("Abbrechen") } },
        )
    }
}

/** Zeile eines Sonderbereichs im Hauptmenü (violett). */
@Composable
private fun Sonderzeile(titel: String, text: String, bild: androidx.compose.ui.graphics.vector.ImageVector, aktion: () -> Unit) {
    ListItem(
        modifier = Modifier.clickable(onClick = aktion).testTag(titel),
        colors = androidx.compose.material3.ListItemDefaults.colors(containerColor = Color.Transparent),
        leadingContent = { Icon(bild, null, tint = SentinelFarben.sonderbereich) },
        headlineContent = { Text(titel, fontWeight = FontWeight.SemiBold) },
        supportingContent = { Text(text) },
        trailingContent = { Pfeil() },
    )
}

/** Pakete: vorbereiten (öffnet das Paket auf der Karte), in den Einsatz übernehmen, umbenennen, löschen. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun PaketListe(
    modell: AppModell, stand: LageStand, zurueck: () -> Unit, schliessen: () -> Unit,
    neu: () -> Unit, umbenennen: (Versioniert<Instanz>) -> Unit, loeschen: (Versioniert<Instanz>) -> Unit,
) {
    Column(Modifier.fillMaxSize()) {
        TopAppBar(
            title = { Text("Pakete") },
            navigationIcon = { IconButton(onClick = zurueck) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Zurück") } },
        )
        LazyColumn {
            items(stand.pakete, key = { it.id }) { p ->
                var menue by remember { mutableStateOf(false) }
                Box {
                    ListItem(
                        modifier = Modifier.clickable { menue = true },
                        leadingContent = { Icon(Icons.Filled.Inventory2, null, tint = SentinelFarben.sonderbereich) },
                        headlineContent = { Text(p.data.name) },
                        supportingContent = textZeile(p.data.beschreibung),
                    )
                    DropdownMenu(expanded = menue, onDismissRequest = { menue = false }) {
                        DropdownMenuItem(text = { Text("Vorbereiten") }, onClick = {
                            menue = false
                            if (!stand.istPaketbereich) modell.vorherigeInstanz = stand.instanz
                            modell.lage.instanzWechseln(p.id)
                            schliessen()
                        })
                        stand.aktuelleInstanz?.takeIf { !it.data.istPaket }?.let { ziel ->
                            DropdownMenuItem(text = { Text("In „${ziel.data.name}“ übernehmen") }, onClick = { menue = false; modell.lage.paketUebernehmen(p.id) })
                        }
                        if (Verwaltung.darfBearbeiten(stand, p)) {
                            DropdownMenuItem(text = { Text("Umbenennen") }, onClick = { menue = false; umbenennen(p) })
                            DropdownMenuItem(text = { Text("Löschen", color = MaterialTheme.colorScheme.error) }, onClick = { menue = false; loeschen(p) })
                        }
                    }
                }
            }
            item {
                ListItem(
                    modifier = Modifier.clickable(onClick = neu),
                    leadingContent = { Icon(Icons.Filled.AddCircle, null, tint = MaterialTheme.colorScheme.primary) },
                    headlineContent = { Text("Neues Paket", color = MaterialTheme.colorScheme.primary) },
                )
            }
        }
    }
}

@Composable
private fun InstanzZeile(stand: LageStand, i: Versioniert<Instanz>, oeffnen: () -> Unit, umbenennen: () -> Unit, loeschen: () -> Unit, verlassen: () -> Unit) {
    var menue by remember { mutableStateOf(false) }
    val offen = i.id == stand.instanz && stand.imDienst
    val b = Verwaltung.beschreibung(stand, i)
    val unterzeile: (@Composable () -> Unit)? =
        if (offen) ({ Text("Geöffnet", color = Color(0xFF34C759), fontWeight = FontWeight.SemiBold) }) else textZeile(b)
    ListItem(
        leadingContent = { Icon(if (i.id == Instanz.HAUPT) Icons.Filled.Map else Icons.Filled.GpsFixed, null) },
        headlineContent = { Text(i.data.name, fontWeight = if (offen) FontWeight.SemiBold else FontWeight.Normal) },
        supportingContent = unterzeile,
        trailingContent = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box {
                    IconButton(onClick = { menue = true }) { Icon(Icons.Filled.MoreVert, "Aktionen") }
                    DropdownMenu(expanded = menue, onDismissRequest = { menue = false }) {
                        if (Verwaltung.darfLoeschen(i)) DropdownMenuItem(text = { Text("Umbenennen") }, onClick = { menue = false; umbenennen() })
                        DropdownMenuItem(text = { Text("Verlassen") }, onClick = { menue = false; verlassen() })
                    }
                }
                Pfeil()
            }
        },
        modifier = Modifier.clickable(onClick = oeffnen).testTag("instanz-oeffnen"),
    )
}

/** Zeile mit Wischaktion nach links (rot), wie die Wischaktionen in iOS-Listen; die Zeile bleibt stehen. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun WischAktion(titel: String, bild: androidx.compose.ui.graphics.vector.ImageVector, aktion: () -> Unit, inhalt: @Composable () -> Unit) {
    val zustand = androidx.compose.material3.rememberSwipeToDismissBoxState(
        confirmValueChange = { wert ->
            if (wert == androidx.compose.material3.SwipeToDismissBoxValue.EndToStart) aktion()
            false
        },
    )
    androidx.compose.material3.SwipeToDismissBox(
        state = zustand,
        enableDismissFromStartToEnd = false,
        backgroundContent = {
            Row(
                Modifier.fillMaxSize().background(MaterialTheme.colorScheme.error).padding(horizontal = 20.dp),
                horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(bild, null, tint = MaterialTheme.colorScheme.onError)
                Spacer(Modifier.size(8.dp))
                Text(titel, color = MaterialTheme.colorScheme.onError, fontWeight = FontWeight.SemiBold)
            }
        },
    ) { Surface { inhalt() } }
}

/** Name und Beschreibung eingeben; `fertig(null, …)` = abgebrochen. */
@Composable
private fun NamenDialog(titel: String, name0: String, beschreibung0: String, fertig: (String?, String) -> Unit) {
    var name by remember { mutableStateOf(name0) }
    var beschreibung by remember { mutableStateOf(beschreibung0) }
    val fehlt = Verwaltung.nameFehlt(name)
    AlertDialog(
        onDismissRequest = { fertig(null, "") },
        title = { Text(titel) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(name, { name = it }, label = { Text("Name") }, singleLine = true)
                OutlinedTextField(beschreibung, { beschreibung = it }, label = { Text("Beschreibung (optional)") })
            }
        },
        confirmButton = { TextButton(onClick = { fertig(name, beschreibung) }, enabled = fehlt == null) { Text("Sichern") } },
        dismissButton = { TextButton(onClick = { fertig(null, "") }) { Text("Abbrechen") } },
    )
}
