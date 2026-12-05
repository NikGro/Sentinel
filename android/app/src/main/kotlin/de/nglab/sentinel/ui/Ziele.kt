package de.nglab.sentinel.ui

import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow

import de.nglab.sentinel.kern.karte.Anlegbar
import de.nglab.sentinel.kern.modell.Zielart
import androidx.compose.material3.Surface
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.material.icons.filled.Directions
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.DirectionsCar
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.Add
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Place
import androidx.compose.material.icons.filled.Search
import de.nglab.sentinel.kern.lage.Zielgruppen
import de.nglab.sentinel.kern.lage.Zielverzeichnis
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.LooksOne
import androidx.compose.material.icons.filled.SettingsInputAntenna
import androidx.compose.material.icons.filled.TouchApp
import androidx.compose.material.icons.filled.LocationOff
import androidx.compose.material.icons.filled.EditLocationAlt
import androidx.compose.material.icons.filled.Map
import androidx.compose.material.icons.filled.MyLocation
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Delete
import de.nglab.sentinel.kern.modell.GeoPunkt
import kotlinx.coroutines.launch
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material.icons.filled.Tram
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.unit.dp
import de.nglab.sentinel.AppModell
import de.nglab.sentinel.karte.bild
import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.karte.KartenObjekt
import de.nglab.sentinel.kern.karte.Objektart
import de.nglab.sentinel.kern.lage.Beziehungen
import de.nglab.sentinel.kern.lage.Kurzinfo
import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.lage.Lage
import de.nglab.sentinel.kern.lage.Zieleditor
import de.nglab.sentinel.kern.modell.Art
import de.nglab.sentinel.kern.modell.Standortquelle
import de.nglab.sentinel.kern.modell.Ziel

/**
 * Ziele-Tab: Suche, nach Gruppen geordnet, Antippen öffnet die Zielansicht. Lange drücken startet den Auswahlmodus
 * (mehrere Ziele einer Gruppe zuordnen). Gruppen lassen sich anlegen, umbenennen, umfärben und löschen.
 */
@OptIn(ExperimentalMaterial3Api::class, androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
fun Zielliste(modell: AppModell, stand: LageStand, aufKarte: (KartenObjekt) -> Unit, anlegen: (Anlegbar) -> Unit = {}, hinfuehren: (String) -> Unit = {}, oepnvEinsteigen: (String) -> Unit = {}) {
    var offen by rememberSaveable { mutableStateOf<String?>(null) }
    var suche by rememberSaveable { mutableStateOf("") }
    var auswahl by remember { mutableStateOf(setOf<String>()) }
    var gruppeBearbeiten by remember { mutableStateOf<Pair<String?, de.nglab.sentinel.kern.modell.Zielgruppe>?>(null) }
    var zuordnenMenue by remember { mutableStateOf(false) }
    var auswahlAn by remember { mutableStateOf(false) }
    var neuMenue by remember { mutableStateOf(false) }
    var mehrMenue by remember { mutableStateOf(false) }
    offen?.let { id ->
        if (stand.ziele[id] != null) {
            Zielansicht(modell, stand, id, zurueck = { offen = null }, aufKarte = { aufKarte(KartenObjekt(Objektart.Ziel, id)) }, oeffnen = { offen = it }, hinfuehren = { hinfuehren(id) }, oepnvEinsteigen = { oepnvEinsteigen(id) })
            return
        }
    }
    val auswahlModus = auswahlAn || auswahl.isNotEmpty()
    Column(Modifier.fillMaxSize()) {
        if (auswahlModus) {
            TopAppBar(
                title = { Text("${auswahl.size} ausgewählt") },
                navigationIcon = { TextButton(onClick = { auswahl = emptySet(); auswahlAn = false }) { Text("Fertig") } },
                actions = {
                    Box {
                        TextButton(onClick = { zuordnenMenue = true }) { Text("Zur Gruppe") }
                        androidx.compose.material3.DropdownMenu(expanded = zuordnenMenue, onDismissRequest = { zuordnenMenue = false }) {
                            for (g in stand.zielgruppenSortiert) androidx.compose.material3.DropdownMenuItem(text = { Text(g.data.name) }, onClick = {
                                zuordnenMenue = false
                                for ((id, z) in Zielverzeichnis.zuordnen(stand, auswahl.toList(), g.id)) modell.lage.setzen(Art.Ziel, id, z)
                                auswahl = emptySet()
                            })
                            androidx.compose.material3.DropdownMenuItem(text = { Text("Neue Gruppe …") }, onClick = {
                                zuordnenMenue = false
                                gruppeBearbeiten = null to Zielgruppen.neu("", Zielgruppen.vorschlag(stand))
                            })
                            androidx.compose.material3.DropdownMenuItem(text = { Text("Aus der Gruppe nehmen") }, onClick = {
                                zuordnenMenue = false
                                for ((id, z) in Zielverzeichnis.zuordnen(stand, auswahl.toList(), null)) modell.lage.setzen(Art.Ziel, id, z)
                                auswahl = emptySet()
                            })
                        }
                    }
                },
            )
        } else {
            TopAppBar(
                title = { Text("Ziele") },
                actions = {
                    Box {
                        IconButton(onClick = { mehrMenue = true }) { Icon(Icons.Filled.MoreHoriz, "Mehr") }
                        androidx.compose.material3.DropdownMenu(expanded = mehrMenue, onDismissRequest = { mehrMenue = false }) {
                            androidx.compose.material3.DropdownMenuItem(text = { Text("Auswählen") }, onClick = { mehrMenue = false; auswahlAn = true })
                            androidx.compose.material3.DropdownMenuItem(text = { Text("Neue Gruppe") }, onClick = { mehrMenue = false; gruppeBearbeiten = null to Zielgruppen.neu("", Zielgruppen.vorschlag(stand)) })
                        }
                    }
                    Box {
                        IconButton(onClick = { neuMenue = true }, modifier = Modifier.testTag("Neues Ziel")) { Icon(Icons.Filled.Add, "Neues Ziel") }
                        androidx.compose.material3.DropdownMenu(expanded = neuMenue, onDismissRequest = { neuMenue = false }) {
                            for (z in Anlegbar.ziele) androidx.compose.material3.DropdownMenuItem(
                                text = { Text(z.titel) }, leadingIcon = { Icon(z.symbol.bild(), null) },
                                onClick = { neuMenue = false; anlegen(z) },
                            )
                        }
                    }
                },
            )
        }
        OutlinedTextField(
            value = suche, onValueChange = { suche = it },
            placeholder = { Text("Name, Kennzeichen, Anschrift") },
            leadingIcon = { Icon(Icons.Filled.Search, null) },
            trailingIcon = { if (suche.isNotEmpty()) IconButton(onClick = { suche = "" }) { Icon(Icons.Filled.Close, "Leeren") } },
            singleLine = true,
            shape = androidx.compose.foundation.shape.RoundedCornerShape(28.dp),
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
        )
        LazyColumn {
            for (a in Zielverzeichnis.abschnitte(stand, suche)) {
                item(key = "g-${a.gruppeId}-${a.titel}") {
                    Abschnittskopf(a.titel, a.farbe?.let { hexFarbe(it) }, a.art, bearbeiten = a.gruppeId?.let { gid -> { stand.zielgruppen[gid]?.let { gruppeBearbeiten = gid to it.data } } })
                }
                if (a.ziele.isEmpty()) item(key = "leer-${a.gruppeId}-${a.titel}") { Text(a.leer, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp)) }
                items(a.ziele, key = { it.id }) { z ->
                    Zielzeile(
                        modell, stand, z.id,
                        gewaehlt = if (auswahlModus) z.id in auswahl else null,
                        oeffnen = { if (auswahlModus) auswahl = if (z.id in auswahl) auswahl - z.id else auswahl + z.id else offen = z.id },
                        langDruecken = { auswahl = auswahl + z.id },
                        sichtbarSchalter = !auswahlModus,
                    )
                }
            }
            if (stand.ziele.isEmpty()) item { Text("Noch keine Ziele. Über „+“ auf der Karte anlegen.", color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(20.dp)) }
            else if (suche.isNotBlank() && Zielverzeichnis.abschnitte(stand, suche).isEmpty()) item { Text("Kein Ziel passt zu „$suche“.", color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(20.dp)) }
        }
    }
    gruppeBearbeiten?.let { (gid, g) ->
        GruppeBearbeiten(gid != null, g, abbrechen = { gruppeBearbeiten = null }, loeschen = gid?.let { id -> {
            for ((zid, z) in Zielverzeichnis.gruppeLoesen(stand, id)) modell.lage.setzen(Art.Ziel, zid, z)
            modell.lage.loeschen(Art.Zielgruppe, id)
            gruppeBearbeiten = null
        } }) { neu ->
            val id = gid ?: Lage.neueId()
            modell.lage.setzen(Art.Zielgruppe, id, neu)
            if (gid == null && auswahl.isNotEmpty()) {
                for ((zid, z) in Zielverzeichnis.zuordnen(stand, auswahl.toList(), id)) modell.lage.setzen(Art.Ziel, zid, z)
                auswahl = emptySet()
            }
            gruppeBearbeiten = null
        }
    }
}

/** Gruppe anlegen bzw. bearbeiten: Name, Farbe, Löschen (die Ziele bleiben, ohne Gruppe). */
@Composable
private fun GruppeBearbeiten(vorhanden: Boolean, g: de.nglab.sentinel.kern.modell.Zielgruppe, abbrechen: () -> Unit, loeschen: (() -> Unit)?, sichern: (de.nglab.sentinel.kern.modell.Zielgruppe) -> Unit) {
    var name by remember { mutableStateOf(g.name) }
    var farbe by remember { mutableStateOf(g.farbe) }
    AlertDialog(
        onDismissRequest = abbrechen,
        title = { Text(if (vorhanden) "Gruppe bearbeiten" else "Neue Gruppe") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                OutlinedTextField(name, { name = it }, label = { Text("Name") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (f in Zielgruppen.farben) {
                        Box(
                            Modifier.size(28.dp).background(hexFarbe(f), CircleShape)
                                .then(if (f == farbe) Modifier.border(3.dp, MaterialTheme.colorScheme.onSurface, CircleShape) else Modifier)
                                .clickable { farbe = f },
                        )
                    }
                }
                loeschen?.let { TextButton(onClick = it) { Text("Gruppe löschen", color = MaterialTheme.colorScheme.error) } }
            }
        },
        confirmButton = { TextButton(onClick = { sichern(Zielgruppen.aendern(g, name, farbe)) }, enabled = Zielgruppen.gueltig(name)) { Text(if (vorhanden) "Sichern" else "Anlegen") } },
        dismissButton = { TextButton(onClick = abbrechen) { Text("Abbrechen") } },
    )
}

@Composable
private fun Abschnittskopf(titel: String, farbe: Color?, art: Zielart?, bearbeiten: (() -> Unit)? = null) {
    Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp, top = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        farbe?.let { Box(Modifier.size(10.dp).background(it, CircleShape)) }
        if (art != null) {
            Icon(zielartBild(art), null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(titel, style = MaterialTheme.typography.titleLarge, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f).padding(vertical = 8.dp))
        } else Text(titel, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.weight(1f).padding(vertical = 10.dp))
        bearbeiten?.let { IconButton(onClick = it) { Icon(Icons.Filled.Edit, "Gruppe bearbeiten", tint = MaterialTheme.colorScheme.onSurfaceVariant) } }
    }
}

fun zielartBild(art: Zielart) = when (art) {
    Zielart.Person -> Icons.Filled.Person
    Zielart.Fahrzeug -> Icons.Filled.DirectionsCar
    else -> Icons.Filled.Home
}

@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
private fun Zielzeile(modell: AppModell, stand: LageStand, id: String, gewaehlt: Boolean? = null, oeffnen: () -> Unit, langDruecken: () -> Unit = {}, sichtbarSchalter: Boolean = true) {
    val info = Kurzinfo.fuer(stand, KartenObjekt(Objektart.Ziel, id), System.currentTimeMillis(), null) ?: return
    val z = stand.ziele[id]?.data ?: return
    val heute = java.time.LocalDate.now()
    val unter = Zielverzeichnis.unterzeile(z, heute.year, heute.monthValue, heute.dayOfMonth)
    ListItem(
        headlineContent = { Text(info.titel, fontWeight = FontWeight.SemiBold) },
        supportingContent = textZeile(unter),
        leadingContent = {
            val foto = de.nglab.sentinel.kern.lage.Anhaenge.titelfoto(z)
            if (foto != null) ServerBild(modell, foto, Modifier.size(40.dp), rund = 10.dp)
            else Box(Modifier.size(40.dp).background(hexFarbe(info.farbe).copy(alpha = 0.18f), androidx.compose.foundation.shape.RoundedCornerShape(10.dp)), contentAlignment = Alignment.Center) {
                Icon(info.symbol.bild(), null, tint = hexFarbe(info.farbe), modifier = Modifier.size(22.dp))
            }
        },
        trailingContent = {
            if (gewaehlt != null) androidx.compose.material3.Checkbox(checked = gewaehlt, onCheckedChange = { oeffnen() })
            else if (sichtbarSchalter) Switch(checked = stand.zielEingeblendet(id), onCheckedChange = { modell.lage.zielEinblenden(id, it) })
        },
        modifier = Modifier.combinedClickable(onClick = oeffnen, onLongClick = langDruecken).testTag("Ziel ${info.titel}"),
    )
}

/** Zielansicht wie auf iOS: Hinführen, Standort mit Quelle, Unterwegs, Karte mit Kurzangaben, Angaben, Beziehungen. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Zielansicht(modell: AppModell, stand: LageStand, id: String, zurueck: () -> Unit, aufKarte: () -> Unit, standortSetzen: (() -> Unit)? = null, oeffnen: ((String) -> Unit)? = null, hinfuehren: (() -> Unit)? = null, oepnvEinsteigen: (() -> Unit)? = null) {
    val v = stand.ziele[id] ?: return
    var bearbeiten by remember(id) { mutableStateOf(false) }
    var standortWahl by remember(id) { mutableStateOf(false) }
    var trackerWahl by remember(id) { mutableStateOf(false) }
    if (bearbeiten) {
        ZielEditor(modell, stand, id, zurueck = { bearbeiten = false }, aufKarte = aufKarte, standortSetzen = standortSetzen, oeffnen = oeffnen)
        return
    }
    androidx.activity.compose.BackHandler(onBack = zurueck)
    val z = v.data
    val jetzt = System.currentTimeMillis()
    val heute = java.time.LocalDate.now()
    val o = stand.ortung(v, jetzt)
    Column(Modifier.fillMaxSize()) {
        TopAppBar(
            title = { Text(z.anzeigename, maxLines = 1) },
            navigationIcon = { IconButton(onClick = zurueck) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Zurück") } },
            actions = { TextButton(onClick = { bearbeiten = true }, modifier = Modifier.testTag("Bearbeiten")) { Text("Bearbeiten") } },
        )
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (hinfuehren != null && o != null) {
                Button(onClick = hinfuehren, modifier = Modifier.fillMaxWidth().height(52.dp)) {
                    Icon(Icons.Filled.Directions, null)
                    Text("Hinführen", fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(start = 8.dp))
                }
            }
            // Standort wie auf iOS: drei Kacheln (Von Hand, A-Position, Tracker), darunter, was gerade gilt.
            val quellen = Zieleditor.quellen(z)
            val gebunden = z.bindung?.let { it.art != de.nglab.sentinel.kern.modell.BindungsArt.Fuss && it.zielId != null } ?: false
            if (quellen.size > 1 && !gebunden) {
                Feldtitel("Standort")
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (q in quellen) {
                        val aktiv = z.gewaehlteQuelle == q
                        val (titel, bild) = when (q) {
                            Standortquelle.APosition -> "A-Position" to Icons.Filled.LooksOne
                            Standortquelle.Tracker -> "Tracker" to Icons.Filled.SettingsInputAntenna
                            else -> "Von Hand" to Icons.Filled.TouchApp
                        }
                        Surface(
                            onClick = {
                                when (q) {
                                    Standortquelle.Hand -> standortWahl = true
                                    Standortquelle.Tracker -> Zieleditor.trackerKachel(z)?.let { modell.lage.setzen(Art.Ziel, id, it) } ?: run { trackerWahl = true }
                                    else -> modell.lage.setzen(Art.Ziel, id, Zieleditor.mitQuelle(z, q, z.trackerId ?: stand.tracker.keys.firstOrNull()))
                                }
                            },
                            shape = androidx.compose.foundation.shape.RoundedCornerShape(12.dp),
                            color = if (aktiv) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.surfaceContainerHigh,
                            contentColor = if (aktiv) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurface,
                            modifier = Modifier.weight(1f).height(56.dp),
                        ) {
                            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                                Icon(bild, null, modifier = Modifier.size(20.dp))
                                Text(titel, style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.SemiBold, maxLines = 1)
                            }
                        }
                    }
                }
                Text(Zieleditor.quelleText(stand, z, jetzt), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1)
            } else if (z.art == de.nglab.sentinel.kern.modell.Zielart.Objekt && o == null) {
                Feldtitel("Standort")
                Text("Noch kein Standort. Unter Bearbeiten die Anschrift wählen.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            if (standortWahl) Standortwahl(modell, "Standort setzen", z.standort?.let { GeoPunkt(it.lat, it.lon) } ?: o?.punkt, id, schliessen = { standortWahl = false }) { p ->
                stand.ziele[id]?.data?.let { modell.lage.setzen(Art.Ziel, id, Zieleditor.standortSetzen(it, p, System.currentTimeMillis())) }
            }
            if (trackerWahl) Trackerwahl(stand, z.trackerId, schliessen = { trackerWahl = false }) { t ->
                stand.ziele[id]?.data?.let { modell.lage.setzen(Art.Ziel, id, Zieleditor.mitTracker(it, t)) }
            }

            // Unterwegs: sofort wirksam
            val bindungen = Zieleditor.bindungsziele(stand, id)
            val oepnv = oepnvEinsteigen.takeIf { z.art == de.nglab.sentinel.kern.modell.Zielart.Person }
            if (bindungen.size > 1 || oepnv != null) Feldtitel("Unterwegs")
            if (bindungen.size > 1) {
                val aktuell = Zieleditor.aktuelleBindung(stand, id)
                Auswahl("Wo ist die Person?", bindungen.map { it.schluessel to it.titel }, aktuell?.schluessel) { s ->
                    val b = bindungen.first { it.schluessel == s }
                    Zieleditor.binden(stand, id, b, System.currentTimeMillis())?.let { neu -> modell.lage.setzen(Art.Ziel, id, neu) }
                }
            }
            // Wie auf iOS: Fahrt auf der ÖPNV-Karte wählen, das Fahrzeug kommt in die Lage.
            oepnv?.let { OutlinedButton(onClick = it) { Icon(androidx.compose.material.icons.Icons.Filled.Tram, null); Text("  In Bus oder Bahn einsteigen lassen") } }
            Zieleditor.unterwegsHinweis(stand, z)?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }

            // Karte: Bild, Name, Art, Kurzangaben
            Surface(shape = androidx.compose.foundation.shape.RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh) {
                Row(Modifier.fillMaxWidth().padding(14.dp), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    val foto = de.nglab.sentinel.kern.lage.Anhaenge.titelfoto(z)
                    if (foto != null) ServerBild(modell, foto, Modifier.size(96.dp), rund = 14.dp)
                    else Box(Modifier.size(96.dp).background(SentinelFarben.ziele.copy(alpha = 0.18f), androidx.compose.foundation.shape.RoundedCornerShape(14.dp)), contentAlignment = Alignment.Center) {
                        Icon(zielartBild(z.art), null, tint = SentinelFarben.ziele, modifier = Modifier.size(36.dp))
                    }
                    Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text(z.anzeigename, style = MaterialTheme.typography.titleLarge)
                        Text(Zieleditor.artTitel(z.art), style = MaterialTheme.typography.labelMedium, color = SentinelFarben.ziele, fontWeight = FontWeight.SemiBold)
                        for (t in Zieleditor.kurzangaben(z, heute.year, heute.monthValue, heute.dayOfMonth)) Text(t, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }

            // Angaben
            val felder = Zieleditor.felder(z.art)
            val einzeilig = felder.filter { !it.mehrzeilig && !Zieleditor.inKurzangaben(it.schluessel) }
                .map { it.titel to Zieleditor.wert(z, it.schluessel) }.filter { it.second.isNotBlank() }
            if (einzeilig.isNotEmpty()) {
                Feldtitel("Angaben")
                Surface(shape = androidx.compose.foundation.shape.RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh) {
                    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
                        einzeilig.forEachIndexed { i, (t, w) ->
                            if (i > 0) HorizontalDivider()
                            Row(Modifier.padding(vertical = 10.dp)) {
                                Text(t, modifier = Modifier.weight(1f))
                                Text(w, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                    }
                }
            }
            for (f in felder.filter { it.mehrzeilig }) {
                val t = Zieleditor.wert(z, f.schluessel)
                if (t.isNotBlank()) { Feldtitel(f.titel); Text(t) }
            }

            // Beziehungen
            val verbunden = stand.verbundeneZiele(id)
            if (verbunden.isNotEmpty()) {
                Feldtitel("Beziehungen")
                for (b in verbunden) ListItem(
                    headlineContent = { Text(b.anderes.data.anzeigename) },
                    trailingContent = { Text(b.beziehung.data.bezeichnung, color = MaterialTheme.colorScheme.onSurfaceVariant) },
                    modifier = if (oeffnen != null) Modifier.clickable { oeffnen(b.anderes.id) } else Modifier,
                )
            }

            // Fotos und Dateien zum Ansehen (wie auf iOS)
            if (z.anhaenge.isNotEmpty()) AnhaengeAbschnitt(modell, z, nurAnsehen = true) { }

            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Auf der Karte zeigen", modifier = Modifier.weight(1f))
                Switch(checked = stand.zielEingeblendet(id), onCheckedChange = { modell.lage.zielEinblenden(id, it) })
            }
        }
    }
}

/**
 * Zielansicht: alle Angaben eines Ziels, Standortquelle, Unterwegs (Personen), Gruppe, Beziehungen, Sichtbarkeit.
 * Felder und Regeln kommen aus dem Kern (gleich wie auf iOS). Änderungen gelten erst mit „Sichern“.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ZielEditor(modell: AppModell, stand: LageStand, id: String, zurueck: () -> Unit, aufKarte: () -> Unit, standortSetzen: (() -> Unit)? = null, oeffnen: ((String) -> Unit)? = null) {
    val v = stand.ziele[id] ?: return
    androidx.activity.compose.BackHandler(onBack = zurueck)
    var z by remember(id) { mutableStateOf(v.data) }
    val geaendert = z != v.data
    var loeschen by remember { mutableStateOf(false) }
    var beziehungNeu by remember { mutableStateOf(false) }
    var standortMenue by remember { mutableStateOf(false) }
    var standortWahl by remember { mutableStateOf(false) }
    var sucheAnschrift by remember { mutableStateOf(false) }
    var ortFehler by remember { mutableStateOf<String?>(null) }
    val bereich = androidx.compose.runtime.rememberCoroutineScope()
    val meinOrt by modell.ort.collectAsStateWithLifecycle()
    val fehlt = Zieleditor.fehlt(z)
    val jetzt = System.currentTimeMillis()

    Column(Modifier.fillMaxSize()) {
        TopAppBar(
            title = { Text("${Zieleditor.artTitel(v.data.art)} bearbeiten", maxLines = 1) },
            navigationIcon = { TextButton(onClick = zurueck) { Text("Abbrechen") } },
            actions = {
                Button(
                    onClick = { modell.lage.setzen(Art.Ziel, id, Zieleditor.fertig(z)); zurueck() },
                    enabled = geaendert && fehlt == null,
                    modifier = Modifier.padding(end = 8.dp).testTag("Sichern"),
                ) { Text("Sichern") }
            },
        )
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            fehlt?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            de.nglab.sentinel.kern.lage.Anhaenge.titelfoto(z)?.let { ServerBild(modell, it, Modifier.fillMaxWidth().height(220.dp)) }

            // Ort und Quelle
            Feldtitel("Standort")
            Surface(shape = androidx.compose.foundation.shape.RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh) {
                Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
                    val tracker = z.trackerId?.let { stand.tracker[it]?.data }
                    if (tracker != null) ListItem(
                        headlineContent = { Text("Tracker ${de.nglab.sentinel.kern.lage.Trackeranzeige.titel(tracker)}") },
                        leadingContent = { Icon(Icons.Filled.SettingsInputAntenna, null) },
                        trailingContent = { Text("live") },
                        colors = androidx.compose.material3.ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                    )
                    z.standort?.let { s ->
                        ListItem(
                            headlineContent = { Text("Von Hand gesetzt") },
                            leadingContent = { Icon(Icons.Filled.Place, null) },
                            trailingContent = { Text(Format.vor(s.ts, jetzt)) },
                            colors = androidx.compose.material3.ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                            modifier = Modifier.clickable(onClick = aufKarte),
                        )
                    }
                    if (tracker == null && z.standort == null) ListItem(
                        headlineContent = { Text("Kein Standort, das Ziel erscheint noch nicht auf der Karte.", color = MaterialTheme.colorScheme.onSurfaceVariant) },
                        leadingContent = { Icon(Icons.Filled.LocationOff, null) },
                        colors = androidx.compose.material3.ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                    )
                    ortFehler?.let { Text(it, color = androidx.compose.ui.graphics.Color(0xFFFF9500), modifier = Modifier.padding(vertical = 6.dp)) }
                    HorizontalDivider()
                    Box {
                        ListItem(
                            headlineContent = { Text(if (z.standort == null && z.trackerId == null) "Standort festlegen" else "Standort ändern", color = MaterialTheme.colorScheme.primary) },
                            leadingContent = { Icon(Icons.Filled.EditLocationAlt, null, tint = MaterialTheme.colorScheme.primary) },
                            trailingContent = { if (sucheAnschrift) androidx.compose.material3.CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp) },
                            colors = androidx.compose.material3.ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                            modifier = Modifier.clickable { standortMenue = true },
                        )
                        androidx.compose.material3.DropdownMenu(expanded = standortMenue, onDismissRequest = { standortMenue = false }) {
                            androidx.compose.material3.DropdownMenuItem(text = { Text("Auf der Karte oder per Adresse wählen …") }, leadingIcon = { Icon(Icons.Filled.Map, null) }, onClick = { standortMenue = false; standortWahl = true })
                            if (z.anschrift.isNotBlank()) androidx.compose.material3.DropdownMenuItem(text = { Text("Anschrift als Standort") }, leadingIcon = { Icon(Icons.Filled.Home, null) }, onClick = {
                                standortMenue = false
                                bereich.launch {
                                    sucheAnschrift = true
                                    val t = runCatching { modell.api?.suche(z.anschrift, meinOrt?.let { GeoPunkt(it.lat, it.lon) }) }.getOrNull()?.firstOrNull()
                                    if (t != null) { ortFehler = null; z = Zieleditor.standortSetzen(z, t.punkt, System.currentTimeMillis()) } else ortFehler = "Anschrift nicht gefunden."
                                    sucheAnschrift = false
                                }
                            })
                            meinOrt?.let { m ->
                                androidx.compose.material3.DropdownMenuItem(text = { Text("Mein Standort") }, leadingIcon = { Icon(Icons.Filled.MyLocation, null) }, onClick = {
                                    standortMenue = false
                                    z = Zieleditor.standortSetzen(z, GeoPunkt(m.lat, m.lon), System.currentTimeMillis())
                                })
                            }
                            if (Zieleditor.quellen(z).size > 1) {
                                HorizontalDivider()
                                Text("GPS-Tracker", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp))
                                androidx.compose.material3.DropdownMenuItem(text = { Text("Kein Tracker") }, trailingIcon = { if (z.trackerId == null) Icon(Icons.Filled.Check, null) }, onClick = {
                                    standortMenue = false; z = Zieleditor.mitTracker(z, null)
                                })
                                for (t in stand.tracker.values.sortedBy { it.data.name }) androidx.compose.material3.DropdownMenuItem(
                                    text = { Text(de.nglab.sentinel.kern.lage.Trackeranzeige.titel(t.data)) },
                                    trailingIcon = { if (z.trackerId == t.id) Icon(Icons.Filled.Check, null) },
                                    onClick = { standortMenue = false; z = Zieleditor.mitTracker(z, t.id) },
                                )
                            }
                            if (z.standort != null) {
                                HorizontalDivider()
                                androidx.compose.material3.DropdownMenuItem(
                                    text = { Text("Von Hand gesetzten Standort entfernen", color = MaterialTheme.colorScheme.error) },
                                    leadingIcon = { Icon(Icons.Filled.Delete, null, tint = MaterialTheme.colorScheme.error) },
                                    onClick = { standortMenue = false; z = Zieleditor.ohneStandort(z) },
                                )
                            }
                        }
                    }
                }
            }
            Text(
                "Mit Tracker erscheint das Ziel live auf der Karte; der von Hand gesetzte Standort tritt dann zurück. Tracker werden unter Mehr, Tracker verwaltet.",
                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            if (standortWahl) Standortwahl(modell, "Standort wählen", z.standort?.let { GeoPunkt(it.lat, it.lon) }, id, schliessen = { standortWahl = false }) { p ->
                z = Zieleditor.standortSetzen(z, p, System.currentTimeMillis())
            }

            // Unterwegs: sofort wirksam, unabhängig von „Sichern“
            val bindungen = Zieleditor.bindungsziele(stand, id)
            if (bindungen.size > 1) {
                Feldtitel("Unterwegs")
                val aktuell = Zieleditor.aktuelleBindung(stand, id)
                Auswahl("Wo ist die Person?", bindungen.map { it.schluessel to it.titel }, aktuell?.schluessel) { s ->
                    val b = bindungen.first { it.schluessel == s }
                    Zieleditor.binden(stand, id, b, System.currentTimeMillis())?.let { neu ->
                        modell.lage.setzen(Art.Ziel, id, neu)
                        z = z.copy(bindung = neu.bindung, quelle = neu.quelle, standort = neu.standort)
                    }
                }
            }

            // Angaben
            Feldtitel("Angaben")
            for (f in Zieleditor.felder(z.art)) {
                if (Zieleditor.mitVorschlaegen(f.schluessel)) {
                    AnschriftFeld(modell, f.titel, z.anschrift, aendern = { z = Zieleditor.setzen(z, f.schluessel, it) }) { t -> z = Zieleditor.anschriftUebernehmen(z, t, System.currentTimeMillis()) }
                    continue
                }
                OutlinedTextField(
                    value = Zieleditor.wert(z, f.schluessel),
                    onValueChange = { z = Zieleditor.setzen(z, f.schluessel, it) },
                    label = { Text(f.titel) },
                    placeholder = { if (f.hinweis.isNotBlank()) Text(f.hinweis) },
                    singleLine = !f.mehrzeilig,
                    minLines = if (f.mehrzeilig) 4 else 1,
                    keyboardOptions = KeyboardOptions(capitalization = if (f.grossbuchstaben) KeyboardCapitalization.Characters else KeyboardCapitalization.Sentences),
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            if (z.art == de.nglab.sentinel.kern.modell.Zielart.Person) {
                val heute = java.time.LocalDate.now()
                Zieleditor.alter(z.geburtsdatum, heute.year, heute.monthValue, heute.dayOfMonth)?.let { Text("$it Jahre", color = MaterialTheme.colorScheme.onSurfaceVariant) }
            }

            // Fotos und Dateien: sofort wirksam
            AnhaengeAbschnitt(modell, z) { aenderung ->
                stand.ziele[id]?.data?.let { modell.lage.setzen(Art.Ziel, id, aenderung(it)) }
                z = aenderung(z)
            }

            // Gruppe
            if (stand.zielgruppen.isNotEmpty()) {
                Auswahl("Gruppe", listOf<Pair<String?, String>>(null to "Keine") + stand.zielgruppenSortiert.map { it.id to it.data.name }, z.gruppeId) { g -> z = z.copy(gruppeId = g) }
            }

            // Sichtbarkeit: sofort wirksam
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Auf der Karte zeigen", modifier = Modifier.weight(1f))
                Switch(checked = stand.zielEingeblendet(id), onCheckedChange = { modell.lage.zielEinblenden(id, it) })
            }

            // Aufzeichnung: sofort wirksam
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("Standort aufzeichnen")
                    Text("Für den Verlauf", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                Switch(checked = v.data.aufzeichnung, onCheckedChange = { an ->
                    modell.lage.setzen(Art.Ziel, id, Zieleditor.mitAufzeichnung(v.data, an))
                    z = Zieleditor.mitAufzeichnung(z, an)
                })
            }

            // Insassen (Zielfahrzeug, Zielobjekt)
            val insassen = Zielverzeichnis.insassen(stand, id)
            if (z.art != de.nglab.sentinel.kern.modell.Zielart.Person) {
                Feldtitel(if (z.art == de.nglab.sentinel.kern.modell.Zielart.Fahrzeug) "Insassen" else "Im Gebäude")
                if (insassen.isEmpty()) Text("Niemand bekannt.", color = MaterialTheme.colorScheme.onSurfaceVariant)
                for (p in insassen) ListItem(
                    headlineContent = { Text(p.data.anzeigename) },
                    modifier = if (oeffnen != null) Modifier.clickable { oeffnen(p.id) } else Modifier,
                )
            }

            // Beziehungen: sofort wirksam
            Feldtitel("Beziehungen")
            val verbunden = stand.verbundeneZiele(id)
            if (verbunden.isEmpty()) Text("Keine. Halter, Fahrer, Bewohner usw. als eigene Ziele anlegen und hier verbinden.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            for (b in verbunden) {
                ListItem(
                    headlineContent = { Text(b.anderes.data.anzeigename) },
                    supportingContent = { Text(listOf(b.beziehung.data.bezeichnung, Beziehungen.statusTitel(b.beziehung.data.status)).filter { it.isNotBlank() }.joinToString(" · ")) },
                    trailingContent = { TextButton(onClick = { modell.lage.loeschen(Art.Beziehung, b.beziehung.id) }) { Text("Lösen") } },
                )
            }
            if (Beziehungen.kandidaten(stand, id).isNotEmpty()) OutlinedButton(onClick = { beziehungNeu = true }) { Text("Verbinden") }

            HorizontalDivider()
            OutlinedButton(onClick = { loeschen = true }, modifier = Modifier.fillMaxWidth()) { Text("Ziel löschen", color = MaterialTheme.colorScheme.error) }
            Text("Zuletzt geändert von ${stand.name(v.updatedBy)}, ${Format.vor(v.updatedAt, jetzt)}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }

    if (loeschen) {
        AlertDialog(
            onDismissRequest = { loeschen = false },
            title = { Text("Ziel löschen?") },
            text = { Text("„${v.data.anzeigename}“ wird für alle entfernt.") },
            confirmButton = { TextButton(onClick = { modell.lage.loeschen(Art.Ziel, id); loeschen = false; zurueck() }) { Text("Löschen", color = MaterialTheme.colorScheme.error) } },
            dismissButton = { TextButton(onClick = { loeschen = false }) { Text("Abbrechen") } },
        )
    }
    if (beziehungNeu) BeziehungAnlegen(stand, id, abbrechen = { beziehungNeu = false }) { b ->
        modell.lage.setzen(Art.Beziehung, Lage.neueId(), b)
        beziehungNeu = false
    }
}

@Composable
private fun BeziehungAnlegen(stand: LageStand, id: String, abbrechen: () -> Unit, sichern: (de.nglab.sentinel.kern.modell.Beziehung) -> Unit) {
    val kandidaten = Beziehungen.kandidaten(stand, id)
    var anderes by remember { mutableStateOf(kandidaten.firstOrNull()?.id) }
    var bezeichnung by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = abbrechen,
        title = { Text("Verbinden") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Auswahl("Mit", kandidaten.map { it.id to it.data.anzeigename }, anderes) { anderes = it }
                OutlinedTextField(bezeichnung, { bezeichnung = it }, label = { Text("Beziehung") }, placeholder = { Text("z. B. Halter, Fahrer, Bewohner") }, singleLine = true)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    for (v in Beziehungen.vorschlaege.take(3)) androidx.compose.material3.AssistChip(onClick = { bezeichnung = v }, label = { Text(v) })
                }
            }
        },
        confirmButton = { TextButton(onClick = { anderes?.let { sichern(Beziehungen.neu(id, it, bezeichnung, stand.ichId)) } }, enabled = anderes != null) { Text("Verbinden") } },
        dismissButton = { TextButton(onClick = abbrechen) { Text("Abbrechen") } },
    )
}

/**
 * Anschrift mit Vorschlägen aus der Ortssuche (wie auf iOS): bis zu drei Zeilen, Löschknopf beim Tippen, Vorschläge
 * nur solange das Feld aktiv ist und nahe dem eigenen Standort; ein Vorschlag übernimmt Anschrift und Standort.
 */
@Composable
private fun AnschriftFeld(modell: AppModell, titel: String, wert: String, aendern: (String) -> Unit, waehlen: (de.nglab.sentinel.kern.netz.Suchtreffer) -> Unit) {
    var tippt by remember { mutableStateOf(false) }
    var fokus by remember { mutableStateOf(false) }
    var vorschlaege by remember { mutableStateOf(emptyList<de.nglab.sentinel.kern.netz.Suchtreffer>()) }
    val fokusSteuerung = androidx.compose.ui.platform.LocalFocusManager.current
    androidx.compose.runtime.LaunchedEffect(wert, tippt) {
        if (!tippt || wert.trim().length < 3) { vorschlaege = emptyList(); return@LaunchedEffect }
        kotlinx.coroutines.delay(300)
        val nahe = modell.ort.value?.let { de.nglab.sentinel.kern.modell.GeoPunkt(it.lat, it.lon) }
        vorschlaege = runCatching { modell.api?.suche(wert, nahe) ?: emptyList() }.getOrDefault(emptyList()).filter { it.art != "objekt" }.take(5)
    }
    Column {
        OutlinedTextField(
            value = wert, onValueChange = { tippt = true; aendern(it) }, label = { Text(titel) }, maxLines = 3,
            trailingIcon = if (fokus && wert.isNotEmpty()) {
                { IconButton(onClick = { aendern(""); vorschlaege = emptyList() }) { Icon(Icons.Filled.Cancel, "Feld leeren") } }
            } else null,
            modifier = Modifier.fillMaxWidth().onFocusChanged { f ->
                fokus = f.isFocused
                if (!f.isFocused) { vorschlaege = emptyList(); tippt = false }
            },
        )
        if (fokus) for (t in vorschlaege) ListItem(
            headlineContent = { Text(t.titel) },
            supportingContent = { if (t.untertitel.isNotBlank()) Text(t.untertitel) },
            modifier = Modifier.clickable { tippt = false; vorschlaege = emptyList(); fokusSteuerung.clearFocus(); waehlen(t) },
        )
    }
}

@Composable
private fun Feldtitel(titel: String) {
    Text(titel, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.padding(top = 8.dp))
}

/** Auswahlfeld (aufklappbar) mit Titel; gleiche Bedienung wie im Markierungseditor. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun <T> Auswahl(titel: String, optionen: List<Pair<T, String>>, wert: T, waehlen: (T) -> Unit) {
    var offen by remember { mutableStateOf(false) }
    androidx.compose.material3.ExposedDropdownMenuBox(expanded = offen, onExpandedChange = { offen = it }) {
        OutlinedTextField(
            value = optionen.firstOrNull { it.first == wert }?.second ?: "",
            onValueChange = {},
            readOnly = true,
            label = { Text(titel) },
            trailingIcon = { androidx.compose.material3.ExposedDropdownMenuDefaults.TrailingIcon(offen) },
            modifier = Modifier.fillMaxWidth().menuAnchor(androidx.compose.material3.ExposedDropdownMenuAnchorType.PrimaryNotEditable),
        )
        ExposedDropdownMenu(expanded = offen, onDismissRequest = { offen = false }) {
            for ((w, t) in optionen) androidx.compose.material3.DropdownMenuItem(text = { Text(t) }, onClick = { waehlen(w); offen = false })
        }
    }
}
