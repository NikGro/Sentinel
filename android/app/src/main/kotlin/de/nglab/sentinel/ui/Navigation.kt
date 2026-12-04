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
fun NaviLeisteOben(n: Navistand) {
    val f = n.fortschritt
    val farbe = if (n.info.sonderrechte) SentinelFarben.aPosition else Color(0xFF1C6E3D)
    Surface(
        color = farbe,
        contentColor = Color.White,
        shape = RoundedCornerShape(24.dp),
        shadowElevation = 6.dp,
        modifier = Modifier.statusBarsPadding().padding(horizontal = 12.dp, vertical = 8.dp).fillMaxWidth().testTag("Navileiste"),
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            when {
                f != null -> {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                        Icon(f.manoever.bild(), null, Modifier.size(44.dp))
                        Column(Modifier.weight(1f)) {
                            if (!f.angekommen) Text(Format.entfernung(f.bisManoever), fontSize = 28.sp, fontWeight = FontWeight.Bold)
                            Text(f.anweisung, style = MaterialTheme.typography.titleMedium, maxLines = 2)
                        }
                    }
                    if (f.spuren.size > 1) {
                        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                            for (s in f.spuren) {
                                Box(
                                    Modifier.size(30.dp).background(if (s.aktiv) Color.White else Color.White.copy(alpha = 0.18f), RoundedCornerShape(6.dp)),
                                    contentAlignment = Alignment.Center,
                                ) { Icon((s.symbole.firstOrNull() ?: Manoever.Geradeaus).bild(), null, tint = if (s.aktiv) farbe else Color.White, modifier = Modifier.size(20.dp)) }
                            }
                        }
                    }
                    f.danach?.let { d ->
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text("Dann", color = Color.White.copy(alpha = 0.8f))
                            f.danachManoever?.let { Icon(it.bild(), null, Modifier.size(18.dp)) }
                            Text(d, maxLines = 1, color = Color.White.copy(alpha = 0.9f))
                        }
                    }
                }
                n.fehler != null -> Text(n.fehler, style = MaterialTheme.typography.titleMedium)
                else -> {
                    Text("Route wird berechnet …", style = MaterialTheme.typography.titleMedium)
                    LinearProgressIndicator(Modifier.fillMaxWidth(), color = Color.White, trackColor = Color.White.copy(alpha = 0.3f))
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
    zielImOepnv: Boolean = false, busUndBahn: (() -> Unit)? = null, mitVerbindung: Boolean = false, ueberschlagHinweis: String? = null,
    fortbewegung: Fortbewegung = Fortbewegung.Fahrzeug, fortbewegungWaehlen: (Fortbewegung) -> Unit = {},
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
                    ueberschlagHinweis?.let { Text(it, color = MaterialTheme.colorScheme.primary, style = MaterialTheme.typography.labelMedium) }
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
            } else {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Icon(Icons.Filled.Emergency, null, tint = if (sonderrechte) SentinelFarben.aPosition else MaterialTheme.colorScheme.onSurfaceVariant)
                    Text("Sonderrechte", fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                    androidx.compose.material3.Switch(
                        checked = sonderrechte, onCheckedChange = { sonderrechteUmschalten() },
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
