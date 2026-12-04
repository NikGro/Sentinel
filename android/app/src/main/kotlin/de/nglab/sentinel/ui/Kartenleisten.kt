package de.nglab.sentinel.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.LastPage
import androidx.compose.material.icons.outlined.Map
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.DirectionsCar
import androidx.compose.material.icons.filled.DirectionsWalk
import androidx.compose.material.icons.filled.Directions
import androidx.compose.material.icons.filled.Groups
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Map
import androidx.compose.material.icons.filled.MyLocation
import androidx.compose.material.icons.filled.Navigation
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Public
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.ShareLocation
import androidx.compose.material.icons.filled.Tram
import androidx.compose.material.icons.filled.SettingsInputAntenna
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import de.nglab.sentinel.AppModell
import de.nglab.sentinel.karte.bild
import de.nglab.sentinel.kern.format.Format
import de.nglab.sentinel.kern.karte.Kartenebenen
import de.nglab.sentinel.kern.lage.Kraefteansicht
import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.lage.Objekteintrag
import de.nglab.sentinel.kern.lage.Objektliste
import de.nglab.sentinel.kern.modell.Fortbewegung
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.modell.Zielart
import de.nglab.sentinel.kern.navi.Naviziel
import de.nglab.sentinel.kern.netz.Verbindungszustand
import kotlin.math.cos
import kotlin.math.sin

// Leisten und Knöpfe über der Lagekarte, Aufbau und Wortlaut wie auf iOS, mit Material-Bausteinen:
// Suche oben, Knopfspalte rechts, unten Fortbewegung, A-Position und Lageleiste.

/** Maße der Kartenbedienung (überall gleich). */
object Mass {
    val knopf = 48.dp
    val rand = 16.dp
    val abstand = 8.dp
}

/** Runder Kartenknopf; hervorgehoben in der Akzentfarbe. */
@Composable
fun Rundknopf(titel: String, bild: ImageVector, hervorgehoben: Boolean = false, aktion: () -> Unit) {
    Surface(
        onClick = aktion,
        shape = CircleShape,
        color = if (hervorgehoben) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.surfaceContainerHigh,
        contentColor = if (hervorgehoben) Color.White else MaterialTheme.colorScheme.onSurface,
        shadowElevation = 3.dp,
        modifier = Modifier.size(Mass.knopf).semantics { contentDescription = titel }.testTag(titel),
    ) { Box(contentAlignment = Alignment.Center) { Icon(bild, null) } }
}

/** Obere Leiste: „Suchen oder navigieren“ und daneben „Zu Objekten navigieren“. */
@Composable
fun Suchleiste(titel: String = "Suchen oder navigieren", suchen: () -> Unit, objekte: (() -> Unit)?) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Mass.abstand), verticalAlignment = Alignment.CenterVertically) {
        Surface(
            onClick = suchen,
            shape = RoundedCornerShape(28.dp),
            color = MaterialTheme.colorScheme.surfaceContainerHigh,
            shadowElevation = 3.dp,
            modifier = Modifier.weight(1f).height(Mass.knopf).testTag("Suchen oder navigieren"),
        ) {
            Row(Modifier.padding(horizontal = 18.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Icon(Icons.Filled.Search, null)
                Text(titel, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        objekte?.let { Rundknopf(Objektliste.TITEL, Icons.Filled.ShareLocation, hervorgehoben = true, aktion = it) }
    }
}

/** Standort und Kompass in einem Knopf: Pfeil in der Mitte (angeheftet gefüllt), darum die Kompassrose. */
@Composable
fun KompassKnopf(angeheftet: Boolean, richtung: Double, aktion: () -> Unit) {
    Surface(
        onClick = aktion,
        shape = CircleShape,
        color = MaterialTheme.colorScheme.surfaceContainerHigh,
        shadowElevation = 3.dp,
        modifier = Modifier.size(Mass.knopf).semantics { contentDescription = "Auf eigenen Standort anheften" },
    ) {
        Box(contentAlignment = Alignment.Center) {
            listOf("N", "O", "S", "W").forEachIndexed { i, b ->
                val w = Math.toRadians(i * 90 - richtung)
                Text(
                    b, fontSize = 8.sp, fontWeight = FontWeight.Black,
                    color = if (b == "N") SentinelFarben.aPosition else MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.offset(x = (sin(w) * 16).dp, y = (-cos(w) * 16).dp),
                )
            }
            Icon(
                if (angeheftet) Icons.Filled.Navigation else Icons.Filled.MyLocation, null,
                tint = if (angeheftet) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
                modifier = Modifier.size(18.dp),
            )
        }
    }
}

/** Kartenstil, 3D und Verkehrslage in einem Menü. */
@Composable
fun KartenstilKnopf(ebenen: Kartenebenen, aendern: (Kartenebenen) -> Unit) {
    var offen by remember { mutableStateOf(false) }
    Box {
        Rundknopf("Kartenstil", grundkarteBild(ebenen.grundkarte)) { offen = true }
        DropdownMenu(expanded = offen, onDismissRequest = { offen = false }) {
            for ((schluessel, titel) in Kartenebenen.grundkarten) {
                DropdownMenuItem(
                    text = { Text(titel) },
                    leadingIcon = { Icon(grundkarteBild(schluessel), null) },
                    trailingIcon = { if (ebenen.grundkarte == schluessel) Icon(Icons.Filled.Check, null) },
                    onClick = { aendern(ebenen.mitGrundkarte(schluessel)); offen = false },
                )
            }
            HorizontalDivider()
            DropdownMenuItem(
                text = { Text("3D-Ansicht") },
                trailingIcon = { Switch(checked = ebenen.dreiD, onCheckedChange = null) },
                onClick = { aendern(ebenen.mitDreiD(!ebenen.dreiD)) },
            )
            DropdownMenuItem(
                text = { Text("Verkehrslage") },
                trailingIcon = { Switch(checked = ebenen.verkehr, onCheckedChange = null) },
                onClick = { aendern(ebenen.mit("verkehr", !ebenen.verkehr)) },
            )
        }
    }
}

private fun grundkarteBild(g: String): ImageVector = when (g) {
    Kartenebenen.SATELLIT -> Icons.Filled.Public
    Kartenebenen.HYBRID -> Icons.Filled.Map
    else -> Icons.Outlined.Map
}

/** Das rote „A“ als Symbol. */
@Composable
fun ASymbol(groesse: Int = 24) {
    Box(Modifier.size(groesse.dp).background(SentinelFarben.aPosition, CircleShape), contentAlignment = Alignment.Center) {
        Text("A", color = Color.White, fontWeight = FontWeight.Black, fontSize = (groesse * 0.6).sp)
    }
}

/** A-Position übernehmen (erster Druck schärft, zweiter übernimmt) und abgeben. */
@Composable
fun AKnopf(modell: AppModell, stand: LageStand, modifier: Modifier = Modifier) {
    val haelt = stand.haeltA
    var scharf by remember { mutableStateOf(false) }
    LaunchedEffect(haelt) { scharf = false }
    LaunchedEffect(scharf) {
        if (scharf) {
            kotlinx.coroutines.delay(4000)
            scharf = false
        }
    }
    val haptik = androidx.compose.ui.platform.LocalHapticFeedback.current
    val beschreibung = if (haelt) "A abgeben" else if (scharf) "A wirklich übernehmen?" else "A übernehmen"
    Button(
        onClick = {
            when {
                haelt -> modell.lage.aFreigeben()
                scharf -> { scharf = false; modell.lage.aUebernehmen() }
                else -> { scharf = true; haptik.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.LongPress) }
            }
        },
        modifier = modifier.height(Mass.knopf).semantics { contentDescription = beschreibung }.testTag(beschreibung),
        colors = ButtonDefaults.buttonColors(
            containerColor = when { haelt -> MaterialTheme.colorScheme.surfaceContainerHigh; scharf -> SentinelFarben.aPosition; else -> MaterialTheme.colorScheme.primary },
            contentColor = if (haelt) SentinelFarben.aPosition else Color.White,
        ),
    ) {
        Text("A", fontWeight = FontWeight.Black, modifier = Modifier.padding(end = 6.dp))
        Text(if (haelt) "abgeben" else if (scharf) "übernehmen?" else "übernehmen", maxLines = 1, fontWeight = FontWeight.SemiBold)
    }
}

/** Fortbewegung auf der Karte: zu Fuß sofort, Fahrzeug und ÖPNV über `waehlen`. */
@Composable
fun Fortbewegungswahl(modell: AppModell, stand: LageStand, modifier: Modifier = Modifier, waehlen: (Fortbewegung) -> Unit) {
    val ich = stand.ich ?: return
    val optionen = listOf(
        Triple(Fortbewegung.Fuss, Icons.Filled.DirectionsWalk, "Zu Fuß"),
        Triple(Fortbewegung.Fahrzeug, Icons.Filled.DirectionsCar, "Fahrzeug"),
        Triple(Fortbewegung.Oepnv, Icons.Filled.Tram, "ÖPNV"),
    )
    SingleChoiceSegmentedButtonRow(modifier.height(Mass.knopf)) {
        optionen.forEachIndexed { i, (art, bild, titel) ->
            SegmentedButton(
                selected = ich.data.fortbewegung == art,
                onClick = { if (art == Fortbewegung.Fuss) modell.lage.fortbewegungSetzen(art) else waehlen(art) },
                shape = SegmentedButtonDefaults.itemShape(i, optionen.size),
                icon = {},
                label = { Icon(bild, titel) },
                modifier = Modifier.testTag(titel),
            )
        }
    }
}

/** Runder Knopf „Zur A“ neben dem A-Knopf, wenn jemand anderes die A hält. */
@Composable
fun ZurAKnopf(stand: LageStand, aktion: () -> Unit) {
    val halter = stand.aHalter ?: return
    if (stand.haeltA) return
    Rundknopf("Zur A-Position von ${halter.data.spitzname} führen", Icons.Filled.Directions, aktion = aktion)
}

/** Lageleiste: Funkkanal, A mit Fortbewegung, Einsatzname, Verbindung und Zahl der verbundenen Kräfte. */
@Composable
fun Lageleiste(modell: AppModell, stand: LageStand, oeffnen: () -> Unit) {
    val zustand by modell.verbindungszustand.collectAsStateWithLifecycle()
    val zugang by modell.zugang.collectAsStateWithLifecycle()
    val verbunden = zustand == Verbindungszustand.Verbunden || zugang?.server == de.nglab.sentinel.kern.lage.Beispiellage.SERVER
    val online = stand.aktiveKraefte.count { stand.istOnline(it.id) }
    val name = stand.aktuelleInstanz?.data?.name ?: ""
    Surface(
        onClick = oeffnen, shape = RoundedCornerShape(24.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh, shadowElevation = 3.dp,
        modifier = Modifier.fillMaxWidth().height(Mass.knopf).testTag("Lageleiste")
            .semantics { contentDescription = "Funkkanal ${stand.einsatz.funkkanal ?: "nicht gesetzt"}, A-Position ${stand.aHalter?.let { stand.beschriftung(it.data) } ?: "frei"}" },
    ) {
        Row(Modifier.padding(horizontal = 18.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Icon(Icons.Filled.SettingsInputAntenna, null, Modifier.size(16.dp))
            Text(stand.einsatz.funkkanal ?: "–", style = MaterialTheme.typography.labelLarge)
            Trenner()
            Text("A", color = SentinelFarben.aPosition, fontWeight = FontWeight.Black, style = MaterialTheme.typography.labelLarge)
            Text(stand.aHalter?.let { stand.beschriftung(it.data) } ?: "frei", style = MaterialTheme.typography.labelLarge, maxLines = 1)
            stand.aHalter?.let { Icon(fortbewegungBild(it.data.fortbewegung), null, Modifier.size(16.dp), tint = SentinelFarben.aPosition) }
            if (name.isNotEmpty()) {
                Trenner()
                Text(name, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, modifier = Modifier.weight(1f, fill = false))
            }
            Spacer(Modifier.weight(1f))
            val farbe = when { verbunden -> Color(0xFF34C759); zustand == Verbindungszustand.Verbinde -> SentinelFarben.setzen; else -> SentinelFarben.aPosition }
            Box(Modifier.size(8.dp).background(farbe, CircleShape))
            Text(if (verbunden) "$online" else if (zustand == Verbindungszustand.Verbinde) "Verbindet" else "Getrennt", style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
            if (verbunden) Icon(Icons.Filled.Groups, null, Modifier.size(16.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun Trenner() {
    Box(Modifier.width(1.dp).height(16.dp).background(MaterialTheme.colorScheme.outlineVariant))
}

fun fortbewegungBild(f: Fortbewegung): ImageVector = when (f) {
    Fortbewegung.Fahrzeug -> Icons.Filled.DirectionsCar
    Fortbewegung.Oepnv -> Icons.Filled.Tram
    Fortbewegung.Fuss -> Icons.Filled.DirectionsWalk
}

/** „Zu Objekten navigieren“: A-Position (und Linie der A) zuerst, dann Kräfte, Ziele, Fahndungsräume und Marker. */
@Composable
fun ObjektlisteAnsicht(modell: AppModell, stand: LageStand, schliessen: () -> Unit, waehlen: (Naviziel) -> Unit) {
    var filter by remember { mutableStateOf("") }
    val ort by modell.ort.collectAsStateWithLifecycle()
    val abschnitte = Objektliste.abschnitte(stand, System.currentTimeMillis(), ort?.let { GeoPunkt(it.lat, it.lon) }, filter)
    Column(Modifier.fillMaxWidth()) {
        Kopfzeile(Objektliste.TITEL, links = "Schließen" to schliessen)
        OutlinedTextField(
            filter, { filter = it }, placeholder = { Text("Objekt filtern") }, singleLine = true,
            leadingIcon = { Icon(Icons.Filled.Search, null) },
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
        )
        LazyColumn(Modifier.fillMaxWidth()) {
            for (a in abschnitte) {
                if (a.titel.isNotEmpty()) item { Abschnittstitel(a.titel) }
                a.eintraege.forEachIndexed { j, e ->
                    item { Objektzeile(e, a.titel.isEmpty() && j == 0) { waehlen(e.ziel); schliessen() } }
                }
                a.fusszeile?.let { f -> item { Fusszeile(f) } }
            }
        }
    }
}

@Composable
private fun Objektzeile(e: Objekteintrag, a: Boolean, aktion: () -> Unit) {
    ListItem(
        modifier = Modifier.clickable(onClick = aktion).testTag(e.titel),
        leadingContent = {
            when {
                a -> ASymbol(40)
                // Wie auf iOS: Überschlagen als blauer Kreis mit Pfeil zur Linie.
                e.ziel is Naviziel.Ueberschlagend -> Box(
                    Modifier.size(30.dp).background(MaterialTheme.colorScheme.primary, CircleShape), contentAlignment = Alignment.Center,
                ) { Icon(Icons.AutoMirrored.Filled.LastPage, null, tint = MaterialTheme.colorScheme.onPrimary, modifier = Modifier.size(18.dp)) }
                else -> Icon(e.symbol.bild(), null, tint = MaterialTheme.colorScheme.primary)
            }
        },
        headlineContent = {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(e.titel, fontWeight = if (a || e.ziel is Naviziel.Ueberschlagend) FontWeight.SemiBold else FontWeight.Normal)
                if (e.live && a) LiveKennzeichen()
            }
        },
        supportingContent = textZeile(e.untertitel),
        trailingContent = {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                if (e.live && !a) LiveKennzeichen()
                e.meter?.let { Text(Format.entfernung(it), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant) }
            }
        },
    )
}

/** Inhalt einer Listenzeile aus Text; `null` bei leerem Text (dann bleibt die Zeile einzeilig). */
fun textZeile(text: String?): (@Composable () -> Unit)? = if (text.isNullOrBlank()) null else ({ Text(text) })

/** Kopfzeile eines Blatts: Titel in der Mitte, links und rechts je ein Textknopf (wie die iOS-Toolbar). */
@Composable
fun Kopfzeile(titel: String, links: Pair<String, () -> Unit>? = null, rechts: Pair<String, () -> Unit>? = null) {
    Box(Modifier.fillMaxWidth().height(52.dp).padding(horizontal = 8.dp)) {
        links?.let { (t, a) -> TextButton(onClick = a, modifier = Modifier.align(Alignment.CenterStart)) { Text(t) } }
        Text(titel, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, modifier = Modifier.align(Alignment.Center))
        rechts?.let { (t, a) -> TextButton(onClick = a, modifier = Modifier.align(Alignment.CenterEnd)) { Text(t, fontWeight = FontWeight.SemiBold) } }
    }
}

@Composable
fun Abschnittstitel(titel: String) {
    Text(titel, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 4.dp))
}

@Composable
fun Fusszeile(text: String) {
    Text(text, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp))
}

/** „Fahrzeug wählen“: Fahrzeuge im Einsatz mit Besatzung oder ein anderes Fahrzeug. */
@Composable
fun FahrzeugWaehlen(modell: AppModell, stand: LageStand, schliessen: () -> Unit) {
    val ich = stand.ich?.data
    fun setzen(id: String?) {
        modell.lage.fortbewegungSetzen(Fortbewegung.Fahrzeug, id)
        schliessen()
    }
    Column(Modifier.fillMaxWidth().padding(bottom = 24.dp)) {
        Kopfzeile("Fahrzeug wählen", links = "Schließen" to schliessen)
        Abschnittstitel("Fahrzeuge im Einsatz")
        val liste = Kraefteansicht.waehlbareFahrzeuge(stand)
        if (liste.isEmpty()) Fusszeile("Kein Fahrzeug aus der Liste aktiv. Fahrzeuge werden unter Kräfte angelegt und für den Einsatz eingeschaltet.")
        for (v in liste) {
            val besatzung = stand.insassen(v.id).map { it.data.spitzname }
            Wahlzeile(v.data.funkrufname, if (besatzung.isEmpty()) "Frei" else "Besetzt: ${besatzung.joinToString(", ")}",
                ich?.fortbewegung == Fortbewegung.Fahrzeug && ich.fahrzeugId == v.id) { setzen(v.id) }
        }
        Abschnittstitel("Sonstiges")
        Wahlzeile("Anderes Fahrzeug", "Nicht in der Liste, z. B. Privat- oder Mietwagen",
            ich?.fortbewegung == Fortbewegung.Fahrzeug && ich.fahrzeugId == null) { setzen(null) }
    }
}

@Composable
private fun Wahlzeile(titel: String, text: String, gewaehlt: Boolean, aktion: () -> Unit) {
    ListItem(
        modifier = Modifier.clickable(onClick = aktion),
        headlineContent = { Text(titel, fontWeight = FontWeight.SemiBold) },
        supportingContent = { Text(text) },
        trailingContent = { if (gewaehlt) Icon(Icons.Filled.Check, null, tint = MaterialTheme.colorScheme.primary) },
    )
}

/** „Kartenebenen“: was diese Karte zeigt (nur auf diesem Gerät). Kartenstil, 3D und Verkehr stehen im Kartenstil-Menü. */
@Composable
fun KartenebenenAnsicht(stand: LageStand, ebenen: Kartenebenen, aendern: (Kartenebenen) -> Unit, fertig: () -> Unit) {
    LazyColumn(Modifier.fillMaxWidth().padding(bottom = 24.dp)) {
        item { Kopfzeile("Kartenebenen", rechts = "Fertig" to fertig) }
        item { Abschnittstitel("Ziele") }
        items(Kartenebenen.zielarten) { (art, titel) ->
            val bild = when (art) { Zielart.Person -> Icons.Filled.Person; Zielart.Fahrzeug -> Icons.Filled.DirectionsCar; else -> Icons.Filled.Home }
            Schalterzeile(titel, bild, ebenen.zielartAn(art)) { aendern(ebenen.mitZielart(art, it)) }
        }
        items(stand.zielgruppenSortiert, key = { it.id }) { g ->
            Schalterzeile(g.data.name, null, ebenen.gruppeAn(g.id), punkt = hexFarbe(g.data.farbe)) { aendern(ebenen.mitGruppe(g.id, it)) }
        }
        item { Abschnittstitel("Fahndungsraum") }
        item { Schalterzeile("Zu Fuß", Icons.Filled.DirectionsWalk, ebenen.an("wegZeitFuss"), farbe = Color(0xFF34C759)) { aendern(ebenen.mit("wegZeitFuss", it)) } }
        item { Schalterzeile("Kfz", Icons.Filled.DirectionsCar, ebenen.an("wegZeitKfz"), farbe = SentinelFarben.aPosition) { aendern(ebenen.mit("wegZeitKfz", it)) } }
        item { Schalterzeile("ÖPNV", Icons.Filled.Tram, ebenen.an("wegZeitOepnv"), farbe = SentinelFarben.akzent) { aendern(ebenen.mit("wegZeitOepnv", it)) } }
        item { Fusszeile("Wie weit die Zielperson seit der letzten Sichtung gekommen sein kann, je Fortbewegungsart.") }
        item { Abschnittstitel("Ebenen") }
        item { Schalterzeile("ÖPNV live", Icons.Filled.Tram, ebenen.an("oepnvLive")) { aendern(ebenen.mit("oepnvLive", it)) } }
        item { Schalterzeile("Bestreifung", Icons.Filled.DirectionsWalk, ebenen.an("bestreifung")) { aendern(ebenen.mit("bestreifung", it)) } }
        item { Fusszeile("Hier bestimmen Sie nur, was Ihre Karte anzeigt. Pakete laden und Argus-Prognosen importieren: Mehr, Ebenen und Pakete.") }
    }
}

@Composable
private fun Schalterzeile(titel: String, bild: ImageVector?, an: Boolean, farbe: Color? = null, punkt: Color? = null, setzen: (Boolean) -> Unit) {
    ListItem(
        modifier = Modifier.clickable { setzen(!an) },
        leadingContent = {
            when {
                bild != null -> Icon(bild, null, tint = farbe ?: MaterialTheme.colorScheme.primary)
                punkt != null -> Box(Modifier.size(10.dp).background(punkt, CircleShape))
            }
        },
        headlineContent = { Text(titel) },
        trailingContent = {
            Switch(
                checked = an, onCheckedChange = setzen,
                colors = farbe?.let { SwitchDefaults.colors(checkedTrackColor = it) } ?: SwitchDefaults.colors(),
            )
        },
    )
}
