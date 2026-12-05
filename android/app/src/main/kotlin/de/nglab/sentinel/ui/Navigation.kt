package de.nglab.sentinel.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.TurnLeft
import androidx.compose.material.icons.filled.TurnRight
import androidx.compose.material.icons.filled.TurnSlightLeft
import androidx.compose.material.icons.filled.TurnSlightRight
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.Navigation
import androidx.compose.material.icons.filled.RoundaboutRight
import androidx.compose.material.icons.filled.Straight
import androidx.compose.material.icons.filled.UTurnLeft
import androidx.compose.material.icons.filled.Tram
import androidx.compose.material.icons.filled.LooksOne
import androidx.compose.material.icons.filled.LooksTwo
import androidx.compose.material.icons.automirrored.filled.LastPage
import androidx.compose.material.icons.filled.GpsFixed
import androidx.compose.material.icons.filled.NorthEast
import androidx.compose.material.icons.filled.AltRoute
import androidx.compose.material.icons.filled.Emergency
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import de.nglab.sentinel.kern.modell.Fortbewegung
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.material.icons.automirrored.filled.DirectionsWalk
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.clickable
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.getValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.navi.Manoever
import de.nglab.sentinel.kern.navi.Naviziel
import de.nglab.sentinel.kern.karte.Objektart
import de.nglab.sentinel.navi.Navistand

/** Bild eines Manövers (Material Symbols). */
fun Manoever.bild(): ImageVector = when (this) {
    Manoever.Geradeaus -> Icons.Filled.Straight
    Manoever.Rechts -> Icons.Filled.TurnRight
    Manoever.LeichtRechts -> Icons.Filled.TurnSlightRight
    Manoever.Links -> Icons.Filled.TurnLeft
    Manoever.LeichtLinks -> Icons.Filled.TurnSlightLeft
    Manoever.Wenden -> Icons.Filled.UTurnLeft
    Manoever.Kreisverkehr -> Icons.Filled.RoundaboutRight
    Manoever.Start -> Icons.Filled.Navigation
    Manoever.Ziel -> Icons.Filled.Flag
}

/** Navi-Leiste oben: nächstes Manöver groß, darunter das übernächste und die Fahrspuren (gleich wie auf iOS). */
@Composable
fun NaviLeisteOben(n: Navistand, luftlinie: Double? = null) {
    // Wie auf iOS und in der früheren App: dunkle Leiste (mit Sonderrechten dunkelrot), Pfeil und Entfernung immer sichtbar.
    val f = n.fortschritt
    val farbe = if (n.info.sonderrechte) Color(0xFF6E1A1A) else Color(0xFF1C1C1E)
    Surface(
        color = farbe,
        contentColor = Color.White,
        shape = RoundedCornerShape(22.dp),
        border = androidx.compose.foundation.BorderStroke(1.dp, Color.White.copy(alpha = 0.08f)),
        shadowElevation = 6.dp,
        modifier = Modifier.statusBarsPadding().padding(horizontal = 12.dp, vertical = 8.dp).fillMaxWidth().testTag("Navileiste"),
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                Icon((f?.manoever ?: Manoever.Geradeaus).bild(), null, Modifier.size(44.dp))
                Column(Modifier.weight(1f)) {
                    if (f?.angekommen != true) {
                        val weite = f?.let { Format.entfernung(it.bisManoever) } ?: luftlinie?.let { Format.entfernung(it) } ?: "–"
                        Text(weite, fontSize = 26.sp, fontWeight = FontWeight.Bold)
                    }
                    Text(f?.anweisung ?: n.fehler ?: "Route wird berechnet …", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, maxLines = 2)
                }
            }
            if (f == null && n.fehler == null) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    androidx.compose.material3.CircularProgressIndicator(Modifier.size(14.dp), color = Color.White, strokeWidth = 2.dp)
                    Text("Route wird berechnet …", style = MaterialTheme.typography.labelLarge, color = Color.White.copy(alpha = 0.85f))
                }
            }
            if (f != null) {
                if (f.spuren.isNotEmpty()) {
                    // Fahrspuren wie auf iOS: nutzbare hell, übrige gedämpft.
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                        modifier = Modifier.semantics(mergeDescendants = true) { contentDescription = "Spuren: ${f.spuren.count { it.aktiv }} von ${f.spuren.size} nutzbar" },
                    ) {
                        for (s in f.spuren) {
                            Box(
                                Modifier.size(26.dp).background(Color.White.copy(alpha = if (s.aktiv) 0.18f else 0.06f), RoundedCornerShape(5.dp)),
                                contentAlignment = Alignment.Center,
                            ) { Icon((s.symbole.firstOrNull() ?: Manoever.Geradeaus).bild(), null, tint = if (s.aktiv) Color.White else Color.White.copy(alpha = 0.35f), modifier = Modifier.size(18.dp)) }
                        }
                    }
                }
                f.danach?.let { d ->
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Icon((f.danachManoever ?: Manoever.Geradeaus).bild(), null, Modifier.size(16.dp), tint = Color.White.copy(alpha = 0.85f))
                        Text("Dann: $d", maxLines = 1, style = MaterialTheme.typography.labelLarge, color = Color.White.copy(alpha = 0.85f))
                    }
                }
            }
        }
    }
}

/** Navigationsart als Auswahl wie auf iOS: Schlüssel, Symbol, Wortlaut, Ziel. */
private fun navigationsarten(n: Navistand, zielImOepnv: Boolean): List<Triple<String, Pair<androidx.compose.ui.graphics.vector.ImageVector, String>, Naviziel>> {
    val basis = n.ziel.basis
    if (zielImOepnv) return listOf(
        Triple("direkt", Icons.Filled.Tram to "Zum Fahrzeug", basis),
        Triple("1", Icons.Filled.LooksOne to "1 Halt voraus", Naviziel.HalteVoraus(basis, 1)),
        Triple("2", Icons.Filled.LooksTwo to "2 Halte voraus", Naviziel.HalteVoraus(basis, 2)),
        Triple("ueber", Icons.AutoMirrored.Filled.LastPage to "Überschlagend", Naviziel.Ueberschlagend(basis)),
    )
    val bewegt = basis is Naviziel.APosition || (basis is Naviziel.Objekt && basis.objekt.art in listOf(Objektart.Kraft, Objektart.Fahrzeug, Objektart.Ziel))
    if (!bewegt) return emptyList()
    return listOf(
        Triple("direkt", Icons.Filled.GpsFixed to "Direkt", basis),
        Triple("vorlauf", Icons.Filled.NorthEast to "Vorlauf: zur Kreuzung vor dem Ziel", Naviziel.Vorlauf(basis)),
        Triple("parallel", Icons.Filled.AltRoute to "Parallel: über eine Nebenstrecke zur Kreuzung vor dem Ziel", Naviziel.Parallel(basis)),
    )
}

private fun gewaehlteArt(z: Naviziel): String = when (z) {
    is Naviziel.HalteVoraus -> "${z.halte}"
    is Naviziel.Ueberschlagend -> "ueber"
    is Naviziel.Vorlauf -> "vorlauf"
    is Naviziel.Parallel -> "parallel"
    else -> "direkt"
}

/** Navi-Leiste unten wie auf iOS: Restzeit groß, Entfernung und Ankunft, Ziel, Beenden; darunter Fortbewegung und Navigationsart. */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
fun NaviLeisteUnten(
    n: Navistand, sonderrechte: Boolean, sonderrechteUmschalten: () -> Unit, modusWaehlen: (Naviziel) -> Unit, beenden: () -> Unit,
    zielImOepnv: Boolean = false, busUndBahn: (() -> Unit)? = null, mitVerbindung: Boolean = false, routing: Boolean = true,
    fortbewegung: Fortbewegung = Fortbewegung.Fahrzeug, fortbewegungWaehlen: (Fortbewegung) -> Unit = {},
    /** Im ÖPNV: Verbindungskarte wie auf iOS. */
    verbindungskarte: (@Composable () -> Unit)? = null,
) {
    val f = n.fortschritt
    val jetzt = System.currentTimeMillis()
    val arten = navigationsarten(n, zielImOepnv)
    val gewaehlt = gewaehlteArt(n.ziel)
    Surface(shape = RoundedCornerShape(22.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh, shadowElevation = 4.dp, modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                Column(Modifier.weight(1f)) {
                    if (f != null && !f.angekommen) {
                        Text(Format.dauer(f.restSekunden), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                        Text("${Format.entfernung(f.restMeter)} · Ankunft ${Format.uhrzeit(f.ankunftMs(jetzt))}", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    } else Text("Route wird berechnet …")
                    Text(n.titel.ifBlank { "Ziel" }, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1)
                    if (n.info.verkehr) Text("Umfährt Stau oder Sperrung", color = MaterialTheme.colorScheme.primary, style = MaterialTheme.typography.labelMedium)
                }
                Button(
                    onClick = beenden,
                    colors = ButtonDefaults.buttonColors(containerColor = SentinelFarben.aPosition, contentColor = Color.White),
                    modifier = Modifier.height(44.dp).testTag("Navigation beenden"),
                ) { Text("Beenden", fontWeight = FontWeight.SemiBold) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                val fort = listOf(Fortbewegung.Fuss to "Zu Fuß", Fortbewegung.Fahrzeug to "Fahrzeug", Fortbewegung.Oepnv to "ÖPNV")
                SingleChoiceSegmentedButtonRow(Modifier.weight(1f)) {
                    fort.forEachIndexed { i, (art, titel) ->
                        SegmentedButton(selected = fortbewegung == art, onClick = { fortbewegungWaehlen(art) }, shape = SegmentedButtonDefaults.itemShape(i, fort.size), icon = {}) {
                            Icon(fortbewegungBild(art), titel)
                        }
                    }
                }
                if (arten.isNotEmpty()) SingleChoiceSegmentedButtonRow(Modifier.weight(1f)) {
                    arten.forEachIndexed { i, (k, bild, ziel) ->
                        SegmentedButton(selected = gewaehlt == k, onClick = { modusWaehlen(ziel) }, shape = SegmentedButtonDefaults.itemShape(i, arten.size), icon = {}) {
                            Icon(bild.first, bild.second)
                        }
                    }
                }
                n.tempolimit?.let { Tempolimit(it) }
            }
            if (gewaehlt != "direkt") arten.firstOrNull { it.first == gewaehlt }?.let {
                Text(it.second.second, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            if (busUndBahn != null) {
                androidx.compose.material3.FilledTonalButton(onClick = busUndBahn) {
                    Icon(Icons.Filled.Tram, null, Modifier.size(18.dp))
                    Text(if (mitVerbindung) "Verbindung mit Bus und Bahn" else "Bus und Bahn", Modifier.padding(start = 8.dp))
                }
            }
            verbindungskarte?.invoke()
            // Wie auf iOS: Sonderrechte außer zu Fuß, gesperrt ohne Routing auf dem Server.
            if (fortbewegung != Fortbewegung.Fuss) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Icon(Icons.Filled.Emergency, null, tint = if (sonderrechte) SentinelFarben.aPosition else MaterialTheme.colorScheme.onSurfaceVariant)
                    Text("Sonderrechte", fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                    androidx.compose.material3.Switch(
                        checked = sonderrechte, onCheckedChange = { sonderrechteUmschalten() }, enabled = routing,
                        colors = androidx.compose.material3.SwitchDefaults.colors(checkedTrackColor = SentinelFarben.aPosition),
                    )
                }
            }
        }
    }
}

/** Tempolimit-Schild (rot umrandet, wie im Straßenverkehr). */
@Composable
fun Tempolimit(kmh: Int) {
    Box(
        Modifier.size(40.dp).background(Color.White, androidx.compose.foundation.shape.CircleShape)
            .border(4.dp, Color(0xFFE2001A), androidx.compose.foundation.shape.CircleShape),
        contentAlignment = Alignment.Center,
    ) { Text("$kmh", color = Color.Black, fontWeight = FontWeight.Bold, fontSize = 14.sp) }
}

/**
 * Verbindung mit Bus und Bahn in der Navi-Leiste (wie auf iOS): Zeit und Umstiege, aufklappbar zu den Schritten
 * (Fußweg in einer Zeile; Fahrt mit Richtung, Ab, An mit Halten und Echtzeit), eingeklappt die Abschnitte in einer Reihe.
 */
@Composable
fun NaviVerbindungskarte(modell: de.nglab.sentinel.AppModell, nach: de.nglab.sentinel.kern.modell.GeoPunkt?) {
    val v = de.nglab.sentinel.kern.oepnv.Verbindungen
    val c by modell.oepnvVerbindung.collectAsStateWithLifecycle()
    var laedt by remember { mutableStateOf(true) }
    var offen by remember { mutableStateOf(false) }
    androidx.compose.runtime.LaunchedEffect(nach?.lat, nach?.lon) {
        laedt = true
        val api = modell.api
        val o = modell.ort.value
        if (api != null && o != null && nach != null) {
            modell.oepnvVerbindung.value = v.laden(api, de.nglab.sentinel.kern.modell.GeoPunkt(o.lat, o.lon), nach).firstOrNull()
        }
        laedt = false
    }
    androidx.compose.runtime.DisposableEffect(Unit) { onDispose { modell.oepnvVerbindung.value = null } }
    val uhr = java.time.format.DateTimeFormatter.ofPattern("HH:mm")
    fun zeit(ms: Long) = java.time.Instant.ofEpochMilli(ms).atZone(java.time.ZoneId.systemDefault()).format(uhr)
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        val verbindung = c
        when {
            verbindung != null -> {
                Row(Modifier.fillMaxWidth().clickable { offen = !offen }, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(v.titel(verbindung), fontWeight = FontWeight.SemiBold)
                    Text(if (verbindung.transfers == 0) "ohne Umstieg" else "${verbindung.transfers}× umsteigen", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f))
                    Text(if (offen) "Weniger" else "Schritte", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.primary)
                }
                if (offen) {
                    for (s in v.naviSchritte(verbindung)) Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Box(Modifier.width(32.dp), contentAlignment = Alignment.TopCenter) {
                            val linie = s.linie
                            if (linie != null) Linienschild(linie, s.mode, groesse = 12f) else Icon(Icons.AutoMirrored.Filled.DirectionsWalk, null, Modifier.size(20.dp))
                        }
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            if (s.linie == null) Text(s.titel, style = MaterialTheme.typography.bodyMedium) else {
                                Text(s.titel, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold, maxLines = 1)
                                Text(s.ab, style = MaterialTheme.typography.bodySmall)
                                Text(s.an, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                if (s.echtzeit) Text("Echtzeit", style = MaterialTheme.typography.labelSmall, color = Color(0xFF34C759))
                            }
                        }
                    }
                } else {
                    Row(Modifier.horizontalScroll(rememberScrollState()), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        verbindung.legs.forEachIndexed { i, a ->
                            if (i > 0) Text("›", color = MaterialTheme.colorScheme.onSurfaceVariant)
                            if (a.zuFuss) Text("${v.minuten(a)} Min. zu Fuß", style = MaterialTheme.typography.labelMedium)
                            else Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                                Linienschild(a.name, a.mode)
                                Text("${zeit(a.from.time)} ${a.from.name}", style = MaterialTheme.typography.labelMedium, maxLines = 1)
                            }
                        }
                    }
                }
            }
            laedt -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                androidx.compose.material3.CircularProgressIndicator(Modifier.size(16.dp), strokeWidth = 2.dp)
                Text("Verbindung wird gesucht …")
            }
            else -> Text("Keine Verbindung gefunden.")
        }
    }
}
