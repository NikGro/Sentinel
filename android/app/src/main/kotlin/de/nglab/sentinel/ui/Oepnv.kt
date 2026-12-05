package de.nglab.sentinel.ui

import androidx.compose.material.icons.filled.Close
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import de.nglab.sentinel.AppModell
import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.lage.Lage
import de.nglab.sentinel.kern.oepnv.Abfahrt
import de.nglab.sentinel.kern.oepnv.Fahrt
import de.nglab.sentinel.kern.oepnv.LiveHalt
import de.nglab.sentinel.kern.oepnv.Linienart
import de.nglab.sentinel.kern.oepnv.OepnvLive

/**
 * Liniennummer im Schild wie auf iOS (LineBadge): S-Bahn rund, sonst eckig wie auf den HVV-Plänen; helle Farben mit
 * schwarzer Schrift. `groesse` ist die Schriftgröße in sp (9 klein, 15 in Listen, 20 in der Übersicht).
 */
@Composable
fun Linienschild(name: String, mode: String, eigene: String? = null, groesse: Float = 9f) {
    val typ = Linienart.typ(mode)
    val hex = Linienart.farbe(typ, name, eigene)
    val s = groesse / 9f
    val form = RoundedCornerShape(((if (Linienart.art(typ, name) == "s") 7f else 1.5f) * s).dp)
    Box(
        Modifier.defaultMinSize(minWidth = (18 * s).dp, minHeight = (14 * s).dp).background(hexFarbe(hex), form).padding(horizontal = (4 * s).dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(name, color = if (Linienart.hell(hex)) Color.Black else Color.White, fontWeight = FontWeight.Black, fontSize = groesse.sp, maxLines = 1, lineHeight = (groesse * 1.15f).sp)
    }
}

private fun Color.luminanz() = 0.299f * red + 0.587f * green + 0.114f * blue

/**
 * Fahrtverlauf eines ÖPNV-Fahrzeugs (Halte mit Zeiten) und Übernehmen in die Lage mit den Teilen Fahrzeug, Strecke,
 * Haltestellen. Von der ÖPNV-Karte aus bestimmt der Zweck die Aktion; ohne Zweck gibt es alle drei. Gleich wie iOS.
 */
@Composable
fun FahrtAnsicht(modell: AppModell, tripId: String, zweck: de.nglab.sentinel.kern.oepnv.OepnvZweck? = null, fertig: () -> Unit) {
    var fahrt by remember(tripId) { mutableStateOf<Fahrt?>(null) }
    var laedt by remember(tripId) { mutableStateOf(true) }
    var teile by remember { mutableStateOf(setOf("fahrzeug")) }
    LaunchedEffect(tripId) {
        fahrt = modell.api?.let { OepnvLive.fahrt(it, tripId) }
        laedt = false
    }
    val einsteigen = de.nglab.sentinel.kern.oepnv.Einsteigen
    Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        val f = fahrt
        when {
            laedt -> CircularProgressIndicator()
            f == null -> Text("Fahrt konnte nicht geladen werden.", color = MaterialTheme.colorScheme.error)
            else -> {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Linienschild(f.name, f.mode, f.color, groesse = 15f)
                    Text(f.headsign.ifBlank { Linienart.titel(Linienart.typ(f.mode), f.name) }, style = MaterialTheme.typography.titleMedium)
                }
                Text(if (f.realTime) "Mit Echtzeit" else "Nach Fahrplan", color = MaterialTheme.colorScheme.onSurfaceVariant)
                val jetzt = System.currentTimeMillis()
                val stand = modell.lage.stand.value
                fun strecke() = "strecke" in teile
                fun halte() = "halte" in teile
                fun uebernehmen() {
                    OepnvLive.alsStrecke(f, fahrzeug = "fahrzeug" in teile, strecke = strecke(), halte = halte(), jetztMs = jetzt)?.let { modell.lage.markierungSichern(it, Lage.neueId()) }
                    fertig()
                }
                fun selbst() {
                    if (strecke() || halte()) OepnvLive.alsStrecke(f, fahrzeug = true, strecke = strecke(), halte = halte(), jetztMs = jetzt)?.let { modell.lage.markierungSichern(it, Lage.neueId()) }
                    modell.lage.fortbewegungSetzen(de.nglab.sentinel.kern.modell.Fortbewegung.Oepnv, oepnv = einsteigen.eigeneFahrt(f))
                    fertig()
                }
                fun ziel(zielId: String) {
                    einsteigen.zielEinsteigen(modell.lage, stand, f, zielId, strecke(), halte(), jetzt)
                    fertig()
                }
                // Teile wie auf iOS als Pillen (mehrere wählbar)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for ((k, titel) in de.nglab.sentinel.kern.oepnv.OepnvZweck.teile) {
                        FilterChip(selected = k in teile, onClick = { teile = if (k in teile) teile - k else teile + k }, label = { Text(titel) })
                    }
                }
                val gross = Modifier.fillMaxWidth().height(48.dp)
                when (zweck) {
                    is de.nglab.sentinel.kern.oepnv.OepnvZweck.Einsteigen -> Button(onClick = ::selbst, modifier = gross) { Text("Einsteigen") }
                    is de.nglab.sentinel.kern.oepnv.OepnvZweck.Zielperson -> Button(onClick = { ziel(zweck.zielId) }, modifier = gross) { Text("Einsteigen lassen") }
                    else -> {
                        Button(onClick = ::uebernehmen, enabled = teile.isNotEmpty(), modifier = gross) { Text("Übernehmen") }
                        if (zweck == null) {
                            // Von den Details aus: auch einsteigen (selbst oder Zielperson)
                            var zielWahl by remember { mutableStateOf(false) }
                            val personen = einsteigen.personen(stand)
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                OutlinedButton(onClick = ::selbst, modifier = Modifier.weight(1f)) { Text("Selbst einsteigen") }
                                if (personen.isNotEmpty()) OutlinedButton(onClick = { zielWahl = true }, modifier = Modifier.weight(1f)) { Text("Zielperson einsteigen") }
                            }
                            androidx.compose.material3.DropdownMenu(expanded = zielWahl, onDismissRequest = { zielWahl = false }) {
                                for (z in personen) androidx.compose.material3.DropdownMenuItem(text = { Text(z.data.anzeigename) }, onClick = { zielWahl = false; ziel(z.id) })
                            }
                        }
                    }
                }
                HorizontalDivider()
                LazyColumn(Modifier.height(320.dp)) {
                    items(f.stops) { h ->
                        val zeit = h.dep ?: h.arr
                        val vorbei = zeit != null && zeit < jetzt
                        Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            Text(zeit?.let { Format.uhrzeit(it) } ?: "–", modifier = Modifier.width(52.dp), color = if (vorbei) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onSurface)
                            Text(h.name, color = if (vorbei) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onSurface)
                        }
                    }
                }
            }
        }
    }
}

/** Abfahrten einer Haltestelle; Antippen zeigt den Fahrtverlauf. Haltestelle selbst lässt sich übernehmen. */
@Composable
fun AbfahrtenAnsicht(modell: AppModell, halt: LiveHalt, fahrtWaehlen: (String) -> Unit, fertig: () -> Unit) {
    var abfahrten by remember(halt.stopId) { mutableStateOf<List<Abfahrt>?>(null) }
    LaunchedEffect(halt.stopId) { abfahrten = modell.api?.let { OepnvLive.abfahrten(it, halt.stopId) } ?: emptyList() }
    Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(halt.name, style = MaterialTheme.typography.titleLarge)
        OutlinedButton(onClick = { modell.lage.markierungSichern(OepnvLive.alsHaltestelle(halt), Lage.neueId()); fertig() }) { Text("Haltestelle übernehmen") }
        val liste = abfahrten
        when {
            liste == null -> CircularProgressIndicator()
            liste.isEmpty() -> Text("Keine Abfahrten in nächster Zeit.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            else -> LazyColumn(Modifier.height(360.dp)) {
                items(liste, key = { it.tripId + it.time }) { a ->
                    val minuten = ((a.time - System.currentTimeMillis()) / 60_000).coerceAtLeast(0)
                    ListItem(
                        leadingContent = { Linienschild(a.name, a.mode, a.color) },
                        headlineContent = { Text(a.headsign) },
                        supportingContent = {
                            val spaet = ((a.time - a.scheduled) / 1000).toInt()
                            Text("${Format.uhrzeit(a.time)} · ${Linienart.verspaetung(spaet, a.realTime)}")
                        },
                        trailingContent = { Text(if (minuten == 0L) "jetzt" else "$minuten Min.", fontWeight = FontWeight.SemiBold) },
                        modifier = Modifier.clickable { fahrtWaehlen(a.tripId) },
                    )
                }
            }
        }
    }
}

/** Auswahl auf der ÖPNV-Karte: Fahrzeug (Fahrt) oder Haltestelle. */
sealed class OepnvAuswahl {
    data class Fahrzeug(val tripId: String) : OepnvAuswahl()
    data class Halt(val halt: LiveHalt) : OepnvAuswahl()
}

/**
 * Karte unten auf der ÖPNV-Karte wie auf iOS: angetipptes Fahrzeug mit Linienschild, Richtung und Echtzeitstand, Teilen
 * und „Übernehmen“ bzw. „Einsteigen“; angetippte Haltestelle mit den nächsten Abfahrten.
 */
@Composable
fun OepnvAuswahlKarte(
    modell: AppModell, auswahl: OepnvAuswahl, live: OepnvLive, zweck: de.nglab.sentinel.kern.oepnv.OepnvZweck?,
    waehlen: (OepnvAuswahl?) -> Unit, fertig: () -> Unit,
) {
    var fahrt by remember(auswahl) { mutableStateOf<Fahrt?>(null) }
    var abfahrten by remember(auswahl) { mutableStateOf<List<Abfahrt>>(emptyList()) }
    var teile by remember(auswahl) { mutableStateOf(setOf("fahrzeug")) }
    LaunchedEffect(auswahl) {
        val api = modell.api ?: return@LaunchedEffect
        when (auswahl) {
            is OepnvAuswahl.Fahrzeug -> fahrt = OepnvLive.fahrt(api, auswahl.tripId)
            is OepnvAuswahl.Halt -> abfahrten = runCatching { OepnvLive.abfahrten(api, auswahl.halt.stopId) }.getOrDefault(emptyList())
        }
    }
    val einsteigen = de.nglab.sentinel.kern.oepnv.Einsteigen
    val gross = Modifier.fillMaxWidth().height(48.dp)
    androidx.compose.material3.Surface(shape = RoundedCornerShape(22.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh, shadowElevation = 6.dp) {
        Column(Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            val schliessen: @Composable () -> Unit = {
                androidx.compose.material3.FilledTonalIconButton(onClick = { waehlen(null) }) {
                    androidx.compose.material3.Icon(androidx.compose.material.icons.Icons.Filled.Close, "Auswahl aufheben")
                }
            }
            when (auswahl) {
                is OepnvAuswahl.Fahrzeug -> {
                    val a = live.abschnitt(auswahl.tripId)
                    val f = fahrt
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        if (a != null) Linienschild(a.name, a.mode, groesse = 15f) else if (f != null) Linienschild(f.name, f.mode, f.color, groesse = 15f)
                        Column(Modifier.weight(1f)) {
                            Text(f?.headsign?.ifBlank { null } ?: a?.to?.name ?: "Fahrt", style = MaterialTheme.typography.titleMedium, maxLines = 1)
                            if (a != null) {
                                val st = Linienart.livestand(a)
                                Text(st.text, style = MaterialTheme.typography.bodySmall, color = when (st.art) {
                                    "verspaetet" -> Color(0xFFFF9500)
                                    "puenktlich" -> Color(0xFF34C759)
                                    else -> MaterialTheme.colorScheme.onSurfaceVariant
                                })
                            }
                        }
                        schliessen()
                    }
                    if (f == null) CircularProgressIndicator(Modifier.align(Alignment.CenterHorizontally))
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        for ((k, titel) in de.nglab.sentinel.kern.oepnv.OepnvZweck.teile) {
                            FilterChip(selected = k in teile, onClick = { teile = if (k in teile) teile - k else teile + k }, label = { Text(titel) })
                        }
                    }
                    val jetzt = System.currentTimeMillis()
                    val stand = modell.lage.stand.value
                    when (zweck) {
                        is de.nglab.sentinel.kern.oepnv.OepnvZweck.Einsteigen -> Button(onClick = {
                            f ?: return@Button
                            if ("strecke" in teile || "halte" in teile) OepnvLive.alsStrecke(f, fahrzeug = true, strecke = "strecke" in teile, halte = "halte" in teile, jetztMs = jetzt)?.let { modell.lage.markierungSichern(it, Lage.neueId()) }
                            modell.lage.fortbewegungSetzen(de.nglab.sentinel.kern.modell.Fortbewegung.Oepnv, oepnv = einsteigen.eigeneFahrt(f))
                            fertig()
                        }, enabled = f != null, modifier = gross) { Text("Einsteigen") }
                        is de.nglab.sentinel.kern.oepnv.OepnvZweck.Zielperson -> Button(onClick = {
                            f ?: return@Button
                            einsteigen.zielEinsteigen(modell.lage, stand, f, zweck.zielId, "strecke" in teile, "halte" in teile, jetzt)
                            fertig()
                        }, enabled = f != null, modifier = gross) { Text("Einsteigen lassen") }
                        else -> Button(onClick = {
                            f ?: return@Button
                            OepnvLive.alsStrecke(f, fahrzeug = "fahrzeug" in teile, strecke = "strecke" in teile, halte = "halte" in teile, jetztMs = jetzt)?.let { modell.lage.markierungSichern(it, Lage.neueId()) }
                            fertig()
                        }, enabled = f != null && teile.isNotEmpty(), modifier = gross) { Text("Übernehmen") }
                    }
                }
                is OepnvAuswahl.Halt -> {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Haltzeichen(22)
                        Text(auswahl.halt.name, style = MaterialTheme.typography.titleMedium, maxLines = 1, modifier = Modifier.weight(1f))
                        schliessen()
                    }
                    if (abfahrten.isEmpty()) Text("Abfahrten werden geladen …", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    else LazyColumn(Modifier.heightIn(max = 180.dp)) {
                        items(abfahrten.take(8)) { d ->
                            Row(Modifier.fillMaxWidth().clickable { waehlen(OepnvAuswahl.Fahrzeug(d.tripId)) }.padding(vertical = 4.dp),
                                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                Linienschild(d.name, d.mode, d.color)
                                Text(d.headsign, maxLines = 1, modifier = Modifier.weight(1f))
                                Text(Format.uhrzeit(d.time), fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace)
                                val min = ((d.time - d.scheduled) / 60_000).toInt()
                                if (d.realTime && min > 0) Text("+$min", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold, color = Color(0xFFFF9500))
                            }
                        }
                    }
                    val mitfahren = zweck is de.nglab.sentinel.kern.oepnv.OepnvZweck.Einsteigen || zweck is de.nglab.sentinel.kern.oepnv.OepnvZweck.Zielperson
                    if (!mitfahren) Button(onClick = {
                        modell.lage.markierungSichern(OepnvLive.alsHaltestelle(auswahl.halt), Lage.neueId())
                        fertig()
                    }, modifier = gross) { Text("Haltestelle übernehmen") }
                }
            }
        }
    }
}

/** Haltestellenzeichen wie auf iOS: grünes H auf gelbem Kreis. */
@Composable
fun Haltzeichen(groesse: Int = 24) {
    val gruen = Color(0xFF0B5D1E)
    Box(
        Modifier.size(groesse.dp).background(Color(0xFFF5C400), androidx.compose.foundation.shape.CircleShape)
            .border(2.dp, gruen, androidx.compose.foundation.shape.CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        Text("H", color = gruen, fontWeight = FontWeight.Black, fontSize = (groesse * 0.55f).sp, lineHeight = (groesse * 0.6f).sp)
    }
}
