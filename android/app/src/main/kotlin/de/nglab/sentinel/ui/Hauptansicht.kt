package de.nglab.sentinel.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.DirectionsCar
import androidx.compose.material.icons.filled.DirectionsWalk
import androidx.compose.material.icons.filled.Explore
import androidx.compose.material.icons.filled.Groups
import androidx.compose.material.icons.filled.Map
import androidx.compose.material.icons.filled.NearMe
import androidx.compose.material.icons.filled.Navigation
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.PersonSearch
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Traffic
import androidx.compose.material.icons.filled.Layers
import androidx.compose.material.icons.filled.Tram
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalIconButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.foundation.verticalScroll
import de.nglab.sentinel.kern.lage.Sonderbereich
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import de.nglab.sentinel.AppModell
import kotlinx.coroutines.launch
import de.nglab.sentinel.karte.KartenSteuerung
import de.nglab.sentinel.karte.LageKarte
import de.nglab.sentinel.kern.karte.Anheftung
import de.nglab.sentinel.kern.karte.KartenObjekt
import de.nglab.sentinel.kern.modell.GeoPunkt
import de.nglab.sentinel.kern.karte.Objektart
import androidx.compose.material.icons.filled.QuestionMark
import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.modell.Fortbewegung
import de.nglab.sentinel.kern.karte.Anlegbar
import de.nglab.sentinel.kern.lage.Kurzaktion
import de.nglab.sentinel.kern.navi.Naviziel
import de.nglab.sentinel.kern.lage.Kurzinfo
import de.nglab.sentinel.karte.bild
import de.nglab.sentinel.kern.karte.Platzierung
import de.nglab.sentinel.kern.lage.Lage
import de.nglab.sentinel.kern.modell.Art
import de.nglab.sentinel.kern.modell.Ebene
import de.nglab.sentinel.kern.modell.Markierung
import de.nglab.sentinel.kern.modell.Ziel

private enum class Tab(val titel: String, val bild: ImageVector) {
    Lage("Lage", Icons.Filled.Map), Ziele("Ziele", Icons.Filled.PersonSearch), Kraefte("Kräfte", Icons.Filled.Groups), Mehr("Mehr", Icons.Filled.MoreHoriz)
}

/** Außer Dienst nur das Hauptmenü (Instanzen); im Dienst die Tabs Lage, Ziele, Kräfte und Mehr. */
@Composable
fun Hauptansicht(modell: AppModell) {
    val stand by modell.lage.stand.collectAsStateWithLifecycle()
    val hauptmenue by modell.hauptmenueOffen.collectAsStateWithLifecycle()
    val dauerhaft by modell.dauerhaftOffen.collectAsStateWithLifecycle()
    if ((!stand.imDienst && !dauerhaft) || hauptmenue) {
        Hauptmenue(modell, stand) { modell.hauptmenueOffen.value = false }
        return
    }
    var tab by rememberSaveable { mutableStateOf(Tab.Lage) }
    // Objekt, das die Karte beim Wechsel zum Lage-Tab zeigen soll (z. B. aus der Zielansicht)
    var fokus by remember { mutableStateOf<KartenObjekt?>(null) }
    // Auftrag aus einem anderen Tab: auf der Karte anlegen bzw. hinführen
    var auftrag by remember { mutableStateOf<Anlegeauftrag?>(null) }
    Scaffold(
        bottomBar = {
            NavigationBar {
                for (t in Tab.entries) {
                    NavigationBarItem(selected = tab == t, onClick = { tab = t }, icon = { Icon(t.bild, null) }, label = { Text(t.titel) })
                }
            }
        },
        contentWindowInsets = WindowInsets(0),
    ) { innen ->
        Box(Modifier.fillMaxSize().padding(innen)) {
            when (tab) {
                Tab.Lage -> Lagebildschirm(modell, stand, fokus, auftrag, auftragErledigt = { auftrag = null }) { fokus = null }
                Tab.Ziele -> Zielliste(
                    modell, stand, aufKarte = { fokus = it; tab = Tab.Lage },
                    anlegen = { auftrag = Anlegeauftrag(was = it); tab = Tab.Lage },
                    hinfuehren = { id -> auftrag = Anlegeauftrag(ziel = Naviziel.Objekt(KartenObjekt(Objektart.Ziel, id))); tab = Tab.Lage },
                    oepnvEinsteigen = { id -> auftrag = Anlegeauftrag(oepnv = de.nglab.sentinel.kern.oepnv.OepnvZweck.Zielperson(id)); tab = Tab.Lage },
                )
                Tab.Kraefte -> Kraefteliste(modell, stand, hinfuehren = { o -> auftrag = Anlegeauftrag(ziel = Naviziel.Objekt(o)); tab = Tab.Lage }) { fokus = it; tab = Tab.Lage }
                Tab.Mehr -> Mehr(modell, stand) { modell.hauptmenueOffen.value = true }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class, androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
private fun Lagebildschirm(modell: AppModell, stand: LageStand, fokus: KartenObjekt?, auftrag: Anlegeauftrag?, auftragErledigt: () -> Unit, fokusErledigt: () -> Unit) {
    val steuerung = remember { KartenSteuerung() }
    var auswahl by remember { mutableStateOf<KartenObjekt?>(null) }
    // Zuschaltbare Ebenen (Verkehr, ÖPNV live, Bestreifung, Weg-Zeit)
    val kontextFuerEbenen = androidx.compose.ui.platform.LocalContext.current
    // Auswahl der Kartenebenen bleibt auf dem Gerät gemerkt (wie auf iOS).
    val einstellungen = remember { kontextFuerEbenen.getSharedPreferences("sentinel", android.content.Context.MODE_PRIVATE) }
    var ebenen by remember { mutableStateOf(de.nglab.sentinel.kern.karte.Kartenebenen.ausText(einstellungen.getString("kartenebenen", null))) }
    androidx.compose.runtime.LaunchedEffect(ebenen) { einstellungen.edit().putString("kartenebenen", ebenen.alsText()).apply() }
    var ebenenWahl by remember { mutableStateOf(false) }
    var objekteOffen by remember { mutableStateOf(false) }
    var fahrzeugWahl by remember { mutableStateOf(false) }
    var verlaufWahl by remember { mutableStateOf(false) }
    val flaechen = remember { de.nglab.sentinel.kern.karte.Lageflaechen() }
    var flaechenStand by remember { mutableStateOf(0) }
    androidx.compose.runtime.LaunchedEffect(ebenen.verkehr) { steuerung.verkehr(ebenen.verkehr) }
    androidx.compose.runtime.LaunchedEffect(ebenen) {
        while (true) {
            val api = modell.api
            if (api != null && flaechen.aktualisieren(api, modell.lage.stand.value, ebenen, System.currentTimeMillis())) flaechenStand++
            kotlinx.coroutines.delay(de.nglab.sentinel.kern.karte.Lageflaechen.TAKT_MS)
        }
    }
    var sucht by remember { mutableStateOf(false) }
    var ortTreffer by remember { mutableStateOf<de.nglab.sentinel.kern.netz.Suchtreffer?>(null) }
    // Anlegen: Plus-Menü (optional an einem Ort), Platzierungsmodus, danach Editor
    var plus by remember { mutableStateOf(false) }
    var plusOrt by remember { mutableStateOf<GeoPunkt?>(null) }
    var streckeNahe by remember { mutableStateOf<GeoPunkt?>(null) }
    var streckeOffen by remember { mutableStateOf(false) }
    var verbindungenOffen by remember { mutableStateOf(false) }
    val verbindung by modell.oepnvVerbindung.collectAsStateWithLifecycle()
    var platzierung by remember { mutableStateOf<Platzierung?>(null) }
    var editor by remember { mutableStateOf<Markierungsbearbeitung?>(null) }
    var neuesZiel by remember { mutableStateOf<Ziel?>(null) }
    var lageUebersicht by remember { mutableStateOf(false) }
    // Tempolimit an der eigenen Position, auch ohne Navigation (Straßenverzeichnis, gedrosselt im Kern)
    val tempolimitAbfrage = remember { de.nglab.sentinel.kern.navi.Tempolimitabfrage() }
    var tempolimitJetzt by remember { mutableStateOf<Int?>(null) }
    val ortFuerTempo by modell.ort.collectAsStateWithLifecycle()
    androidx.compose.runtime.LaunchedEffect(ortFuerTempo) {
        val o = ortFuerTempo ?: return@LaunchedEffect
        val api = modell.api ?: return@LaunchedEffect
        if ((o.tempo ?: 0.0) * 3.6 < 5 && tempolimitJetzt == null) return@LaunchedEffect
        if (tempolimitAbfrage.aktualisieren(api, GeoPunkt(o.lat, o.lon), System.currentTimeMillis())) tempolimitJetzt = tempolimitAbfrage.kmh
    }
    var zielansicht by remember { mutableStateOf<String?>(null) }
    // ÖPNV live: Fahrzeuge und Haltestellen im Kartenausschnitt
    val liveAn = ebenen.oepnvLive
    val live = remember { de.nglab.sentinel.kern.oepnv.OepnvLive() }
    var liveStand by remember { mutableStateOf(0) }
    var liveAnstoss by remember { mutableStateOf(0) }
    // Linienfilter der Live-Ansicht (aus der Suche), mit Chip zum Aufheben.
    var linienFilter by remember { mutableStateOf<String?>(null) }
    var fahrtAnsicht by remember { mutableStateOf<String?>(null) }
    var fahrzeugBearbeitung by remember { mutableStateOf<String?>(null) }
    var oepnvAuswahl by remember { mutableStateOf<OepnvAuswahl?>(null) }
    // ÖPNV-Karte (wie auf iOS eine Ansicht über der Lagekarte): Zweck, solange offen; Live-Ebene davor.
    var oepnvZweck by remember { mutableStateOf<de.nglab.sentinel.kern.oepnv.OepnvZweck?>(null) }
    var liveVorher by remember { mutableStateOf(false) }
    fun oepnvKarteOeffnen(zweck: de.nglab.sentinel.kern.oepnv.OepnvZweck, ort: GeoPunkt? = null) {
        if (oepnvZweck == null) liveVorher = ebenen.oepnvLive
        ebenen = ebenen.copy(oepnvLive = true)
        oepnvZweck = zweck
        ort?.let { steuerung.zeigen(it, 15.0) }
    }
    fun oepnvKarteSchliessen() {
        if (oepnvZweck == null) return
        oepnvZweck = null
        oepnvAuswahl = null
        if (!liveVorher) ebenen = ebenen.copy(oepnvLive = false)
    }
    // Verlauf eines Objekts und Spur-Markierungen
    var verlauf by remember { mutableStateOf<de.nglab.sentinel.kern.spur.Verlauf?>(null) }
    var verlaufStand by remember { mutableStateOf(0) }
    var verlaufAnteil by remember { mutableStateOf(1f) }
    var verlaufStelle by remember { mutableStateOf<String?>(null) }
    // Zuletzt angetippte Stelle der Karte (für den Wert an der Stelle einer Linie oder Spur).
    var tippPunkt by remember { mutableStateOf<GeoPunkt?>(null) }
    var spurenStand by remember { mutableStateOf(0) }
    val bereich = androidx.compose.runtime.rememberCoroutineScope()
    androidx.compose.runtime.LaunchedEffect(Unit) {
        while (true) {
            val api = modell.api
            if (api != null && modell.spuren.aktualisieren(api, modell.lage.stand.value, System.currentTimeMillis())) spurenStand++
            kotlinx.coroutines.delay(10_000)
        }
    }
    val spurenJson = remember(spurenStand, verlaufStand, stand) { modell.spuren.geoJson(stand, verlauf) }

    fun verlaufLaden(v: de.nglab.sentinel.kern.spur.Verlauf, z: de.nglab.sentinel.kern.spur.Zeitraum) {
        val api = modell.api ?: return
        bereich.launch {
            v.laden(api, z)
            verlaufAnteil = 1f
            verlaufStand++
            v.rahmen()?.let { steuerung.einpassen(it) }
        }
    }
    var abfahrten by remember { mutableStateOf<de.nglab.sentinel.kern.oepnv.LiveHalt?>(null) }
    androidx.compose.runtime.LaunchedEffect(liveAn, liveAnstoss) {
        if (!liveAn) { live.leeren(); live.linienFilter = null; linienFilter = null; liveStand++; return@LaunchedEffect }
        while (true) {
            val b = steuerung.ausschnitt()
            val api = modell.api
            if (b != null && api != null) {
                live.laden(api, b[0], b[1], b[2], b[3], b[4])
                liveStand++
            }
            kotlinx.coroutines.delay(de.nglab.sentinel.kern.oepnv.OepnvLive.AKTUALISIEREN_MS)
        }
    }
    // Navigation
    val navi by modell.navigator.stand.collectAsStateWithLifecycle()
    var sonderrechte by rememberSaveable { mutableStateOf(false) }
    val ortJetzt by modell.ort.collectAsStateWithLifecycle()

    fun hinfuehren(ziel: Naviziel) {
        de.nglab.sentinel.kern.navi.Ueberschlag.abgleichen(modell.lage, modell.navigator.stand.value?.ziel, ziel)
        modell.navigator.starten(ziel, sonderrechte, zuFuss = stand.ich?.data?.fortbewegung == Fortbewegung.Fuss) { modell.lage.stand.value }
        steuerung.navigation(ortJetzt?.let { GeoPunkt(it.lat, it.lon) })
    }

    fun naviBeenden() {
        de.nglab.sentinel.kern.navi.Ueberschlag.abgleichen(modell.lage, modell.navigator.stand.value?.ziel, null)
        modell.oepnvVerbindung.value = null
        modell.navigator.stoppen()
        steuerung.navigation(null)
    }

    // Sonderbereich: dauerhafte Orte bearbeiten bzw. Paket vorbereiten (gelbe Leiste, kein Einsatzbetrieb)
    val dauerhaftOffen by modell.dauerhaftOffen.collectAsStateWithLifecycle()
    val sonderbereich = Sonderbereich.aktuell(stand, dauerhaftOffen)
    val einsatz = Sonderbereich.einsatzbetrieb(sonderbereich)

    var sichtungsfrage by remember { mutableStateOf<Platzierung.Ergebnis.Verschoben?>(null) }
    sichtungsfrage?.let { e ->
        androidx.compose.material3.AlertDialog(
            onDismissRequest = { sichtungsfrage = null; modell.lage.markierungSichern(e.markierung, e.id) },
            title = { Text(Platzierung.SICHTUNG_FRAGE) },
            text = { Text(Platzierung.SICHTUNG_TEXT) },
            confirmButton = { androidx.compose.material3.TextButton(onClick = {
                sichtungsfrage = null
                modell.lage.markierungSichern(Platzierung.sichtung(e, true, System.currentTimeMillis()), e.id)
            }) { Text(Platzierung.SICHTUNG_JETZT) } },
            dismissButton = { androidx.compose.material3.TextButton(onClick = {
                sichtungsfrage = null
                modell.lage.markierungSichern(e.markierung, e.id)
            }) { Text(Platzierung.SICHTUNG_BEHALTEN) } },
        )
    }

    var taktfahrzeug by remember { mutableStateOf<de.nglab.sentinel.kern.karte.Taktfahrzeug?>(null) }
    /** Taktfahrzeug als eigenes ÖPNV-Fahrzeug sichern; liefert dessen Id. */
    fun taktfahrzeugAnlegen(t: de.nglab.sentinel.kern.karte.Taktfahrzeug): String? {
        val m = de.nglab.sentinel.kern.karte.Markierungseditor.fahrzeugAusTakt(modell.lage.stand.value, t) ?: return null
        val id = Lage.neueId()
        modell.lage.markierungSichern(m, id)
        return id
    }
    taktfahrzeug?.let { t ->
        ModalBottomSheet(onDismissRequest = { taktfahrzeug = null }) {
            Column(Modifier.padding(horizontal = 24.dp, vertical = 4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(t.titel, style = MaterialTheme.typography.titleMedium)
                Text(t.hinweis, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            ListItem(
                headlineContent = { Text("Als ÖPNV-Fahrzeug anlegen") },
                modifier = Modifier.clickable { taktfahrzeug = null; taktfahrzeugAnlegen(t) },
            )
            ListItem(
                headlineContent = { Text("Hinführen") },
                modifier = Modifier.clickable {
                    taktfahrzeug = null
                    taktfahrzeugAnlegen(t)?.let { hinfuehren(Naviziel.Objekt(KartenObjekt(Objektart.Markierung, it))) }
                },
            )
            Spacer(Modifier.height(24.dp))
        }
    }

    fun ergebnis(e: Platzierung.Ergebnis?) {
        when (e) {
            is Platzierung.Ergebnis.NeueMarkierung -> editor = Markierungsbearbeitung(Lage.neueId(), e.markierung, neu = true)
            is Platzierung.Ergebnis.NeuesZiel -> neuesZiel = e.ziel
            is Platzierung.Ergebnis.Verschoben ->
                if (Platzierung.fragtSichtungszeit(e)) sichtungsfrage = e else modell.lage.markierungSichern(e.markierung, e.id)
            is Platzierung.Ergebnis.ZielVersetzt -> modell.lage.setzen(Art.Ziel, e.id, e.ziel)
            null -> Unit
        }
    }

    fun anlegen(was: Anlegbar) {
        plus = false
        if (was == Anlegbar.Standortspur) {
            val o = modell.ort.value
            val m = o?.let { de.nglab.sentinel.kern.spur.Verlauf.standortspur(stand, GeoPunkt(it.lat, it.lon), System.currentTimeMillis()) }
            if (m != null) modell.lage.markierungSichern(m, Lage.neueId())
            plusOrt = null
            return
        }
        if (was == Anlegbar.Standortverlauf) {
            plusOrt = null
            steuerung.markieren(null)
            verlaufWahl = true
            return
        }
        if (was == Anlegbar.OepnvStrecke) {
            oepnvKarteOeffnen(de.nglab.sentinel.kern.oepnv.OepnvZweck.Uebernehmen, plusOrt)
            plusOrt = null
            steuerung.markieren(null)
            return
        }
        val ort = plusOrt
        plusOrt = null
        steuerung.markieren(null)
        val p = Platzierung.anlegen(was, ort)
        // Einzelner Ort schon bekannt (Suchtreffer): direkt weiter, sonst Platzierungsmodus.
        if (ort != null && !p.mehrpunkt) ergebnis(p.bestaetigen(System.currentTimeMillis(), Sonderbereich.zielEbene(stand, sonderbereich))) else platzierung = p
    }

    Box(Modifier.fillMaxSize()) {
        LageKarte(
            modell, steuerung, Modifier.fillMaxSize().testTag("Lagekarte"),
            platzierung = platzierung,
            beiTipp = { punkt ->
                if (platzierung != null) platzierung = platzierung?.tippen(punkt)
                else {
                    tippPunkt = punkt
                    verlauf?.stelle(punkt, 60.0)?.let { st ->
                        // Angetippte Stelle der Spur: Regler dorthin, Werte anzeigen
                        verlaufAnteil = st.anteil.toFloat(); verlaufStelle = st.text; steuerung.markieren(st.punkt)
                    }
                }
            },
            beiLangemDruck = { punkt ->
                if (platzierung == null && navi == null) {
                    steuerung.markieren(punkt)
                    bereich.launch { ortTreffer = de.nglab.sentinel.kern.netz.Ortsauswahl.aufloesen(modell.api, punkt) }
                }
            },
            live = if (liveAn) live else null,
            liveStand = liveStand,
            ebenen = ebenen,
            beiKameraRuhe = { if (liveAn) liveAnstoss++ },
            spurenJson = spurenJson,
            wegZeitJson = remember(flaechenStand) { flaechen.wegZeitGeoJson() },
            bestreifungJson = remember(flaechenStand) { flaechen.bestreifungGeoJson(System.currentTimeMillis()) },
        ) { o ->
            // Auf der ÖPNV-Karte: Fahrzeug bzw. Haltestelle zeigt die Karte unten (wie auf iOS)
            when {
                // Im Takt eingeblendetes Fahrzeug: wie auf iOS Rückfrage, ob es als eigenes Fahrzeug angelegt wird.
                oepnvZweck == null && o.art == Objektart.OepnvFahrzeug -> taktfahrzeug = de.nglab.sentinel.kern.karte.Markierungseditor.taktfahrzeug(stand, o.id)
                oepnvZweck == null -> auswahl = o
                o.art == Objektart.OepnvLive -> oepnvAuswahl = OepnvAuswahl.Fahrzeug(o.id)
                o.art == Objektart.HaltLive -> live.halt(o.id)?.let { oepnvAuswahl = OepnvAuswahl.Halt(it) }
            }
        }

        linienFilter?.let { l ->
            androidx.compose.material3.InputChip(
                selected = true,
                onClick = { live.linienFilter = null; linienFilter = null; liveStand++ },
                label = { Text("Linie $l") },
                trailingIcon = { Icon(Icons.Filled.Close, "Filter aufheben", Modifier.size(18.dp)) },
                modifier = Modifier.align(Alignment.TopCenter).statusBarsPadding().padding(top = if (oepnvZweck != null) 136.dp else 64.dp),
            )
        }

        platzierung?.let { p ->
            Platzierungsleiste(
                p,
                zuruecknehmen = { platzierung = p.zuruecknehmen() },
                abbrechen = { platzierung = null },
                fertig = {
                    platzierung = null
                    val z = p.zweck
                    ergebnis(p.bestaetigen(
                        System.currentTimeMillis(), Sonderbereich.zielEbene(stand, sonderbereich),
                        markierung = (z as? Platzierung.Zweck.Verschieben)?.let { stand.markierungen[it.markierungId]?.data },
                        ziel = (z as? Platzierung.Zweck.ZielOrt)?.let { stand.ziele[it.zielId]?.data },
                    ))
                },
            )
        }

        navi?.let { n ->
            if (platzierung == null) {
                val hier by modell.ort.collectAsStateWithLifecycle()
                val luftlinie = hier?.let { o ->
                    de.nglab.sentinel.kern.navi.Navizielaufloesung.aufloesen(n.ziel, stand, System.currentTimeMillis())?.let { GeoPunkt(o.lat, o.lon).distanz(it.punkt) }
                }
                NaviLeisteOben(n, luftlinie)
            }
        }
        if (platzierung == null && navi == null) Sonderbereich.leiste(stand, sonderbereich)?.let { text ->
            Bereichsleiste(text, Sonderbereich.hinweis(sonderbereich)) {
                if (sonderbereich == de.nglab.sentinel.kern.lage.Bereich.Paket) modell.lage.instanzWechseln(Sonderbereich.zurueck(stand, modell.vorherigeInstanz))
                modell.dauerhaftOffen.value = false
                modell.hauptmenueOffen.value = true
            }
        }

        // Notruf-Leiste (rot), solange ein Notruf läuft: wer, und direkt hinführen
        val notruf = stand.fremderNotruf
        if (notruf != null && platzierung == null) {
            Surface(
                color = SentinelFarben.aPosition, contentColor = Color.White, shape = RoundedCornerShape(20.dp), shadowElevation = 6.dp,
                modifier = Modifier.align(Alignment.TopCenter).statusBarsPadding().padding(top = if (navi != null) 150.dp else 68.dp).padding(horizontal = 16.dp).fillMaxWidth().testTag("Notrufleiste"),
            ) {
                Row(Modifier.padding(start = 16.dp, end = 8.dp).height(48.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("NOTRUF: ${notruf.data.spitzname}", fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                    androidx.compose.material3.TextButton(onClick = { hinfuehren(Naviziel.Objekt(KartenObjekt(Objektart.Kraft, notruf.id))) }) {
                        Text("Hinführen", color = Color.White, fontWeight = FontWeight.Bold)
                    }
                }
            }
        }

        // Oben: „Suchen oder navigieren“ und „Zu Objekten navigieren“
        val oz = oepnvZweck
        if (oz != null) Column(Modifier.statusBarsPadding().padding(vertical = Mass.abstand)) {
            Box(Modifier.padding(horizontal = Mass.rand)) { Suchleiste(titel = "Linie oder Haltestelle suchen", suchen = { sucht = true }, objekte = null) }
            OepnvLeiste(oz, abbrechen = { oepnvKarteSchliessen() }) {
                val b = steuerung.ausschnitt()
                streckeNahe = b?.let { GeoPunkt((it[0] + it[2]) / 2, (it[1] + it[3]) / 2) }
                oepnvKarteSchliessen()
                streckeOffen = true
            }
        } else if (platzierung == null && navi == null) Box(Modifier.statusBarsPadding().padding(horizontal = Mass.rand, vertical = Mass.abstand)) {
            Suchleiste(suchen = { sucht = true }, objekte = if (einsatz) ({ objekteOffen = true }) else null)
        }

        // Rechts: SOS, Kompass, Kartenstil, Ebenen, A-Position zeigen, Hinzufügen
        // Wie auf iOS: Die Knopfspalte bleibt auch in der Navigation; in der ÖPNV-Karte und beim Platzieren nur SOS und Kompass.
        val voll = oepnvZweck == null && platzierung == null
        Column(
            Modifier.align(Alignment.TopEnd).statusBarsPadding().padding(top = if (navi != null) 160.dp else 72.dp, end = Mass.rand),
            verticalArrangement = Arrangement.spacedBy(Mass.abstand),
            horizontalAlignment = Alignment.End,
        ) {
            if (einsatz) SosKnopf(stand.eigenerNotruf, ausloesen = { modell.lage.notrufAusloesen() }, beenden = { modell.lage.notrufBeenden() })
            val ort by modell.ort.collectAsStateWithLifecycle()
            KompassKnopf(steuerung.anheftung != Anheftung.Frei, steuerung.richtung) { steuerung.anheftenUmschalten(ort?.let { GeoPunkt(it.lat, it.lon) }) }
            if (voll) {
                KartenstilKnopf(ebenen) { ebenen = it }
                Rundknopf("Ebenen", Icons.Filled.Layers) { ebenenWahl = true }
            }
            val aPos = stand.aPosition
            if (voll && einsatz && aPos != null && !stand.haeltA) {
                Surface(onClick = { steuerung.zeigen(aPos.punkt, 17.0) }, shape = CircleShape, color = MaterialTheme.colorScheme.surfaceContainerHigh, shadowElevation = 3.dp,
                    modifier = Modifier.size(Mass.knopf).testTag("A-Position zeigen")) { Box(contentAlignment = Alignment.Center) { ASymbol(26) } }
            }
            if (voll) Rundknopf("Hinzufügen", Icons.Filled.Add, hervorgehoben = true) { plusOrt = null; plus = true }
        }

        // Unten: in der Navigation die Navi-Leiste und darunter die Lageleiste (wie auf iOS), sonst A-Position, Fortbewegung und Lageleiste
        navi?.let { n ->
            Column(Modifier.align(Alignment.BottomCenter).padding(horizontal = 16.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(Mass.abstand)) {
                NaviLeisteUnten(n, sonderrechte, sonderrechteUmschalten = {
                    sonderrechte = !sonderrechte
                    hinfuehren(n.ziel)
                }, modusWaehlen = { hinfuehren(it) }, beenden = ::naviBeenden,
                    zielImOepnv = de.nglab.sentinel.kern.navi.Navizielaufloesung.oepnvFahrzeug(n.ziel, stand) != null,
                    busUndBahn = if (stand.ich?.data?.fortbewegung == de.nglab.sentinel.kern.modell.Fortbewegung.Fuss) ({ verbindungenOffen = true }) else null,
                    verbindungskarte = if (stand.ich?.data?.fortbewegung == de.nglab.sentinel.kern.modell.Fortbewegung.Oepnv) ({ NaviVerbindungskarte(modell, n.route.lastOrNull()) }) else null,
                    mitVerbindung = verbindung != null,
                    routing = stand.routing,
                    fortbewegung = stand.ich?.data?.fortbewegung ?: Fortbewegung.Fahrzeug,
                    fortbewegungWaehlen = { art ->
                        if (art == Fortbewegung.Fahrzeug) fahrzeugWahl = true
                        else {
                            modell.lage.fortbewegungSetzen(art, oepnv = if (art == Fortbewegung.Oepnv) stand.ich?.data?.oepnv else null)
                            if (art == Fortbewegung.Fuss) hinfuehren(n.ziel)
                        }
                    })
                if (einsatz && platzierung == null) Lageleiste(modell, stand) { lageUebersicht = true }
            }
        }
        verlauf?.let { v ->
            Box(Modifier.align(Alignment.BottomCenter).padding(horizontal = 16.dp, vertical = 12.dp)) {
                VerlaufLeiste(
                    v, verlaufStand, verlaufAnteil,
                    anteilSetzen = { a -> verlaufAnteil = a; verlaufStelle = null; v.zeitBei(a.toDouble())?.let { t -> steuerung.markieren(v.ort(t)) } },
                    zeitraumWaehlen = { verlaufLaden(v, it) },
                    behalten = { v.alsMarkierung()?.let { modell.lage.markierungSichern(it, Lage.neueId()) }; verlauf = null; steuerung.markieren(null) },
                    schliessen = { verlauf = null; verlaufStand++; steuerung.markieren(null) },
                    stelle = verlaufStelle,
                )
            }
        }
        val oa = oepnvAuswahl
        if (oepnvZweck != null && oa != null) Box(Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(Mass.rand)) {
            OepnvAuswahlKarte(modell, oa, live, oepnvZweck, waehlen = { oepnvAuswahl = it }) { oepnvKarteSchliessen() }
        } else if (oepnvZweck != null) Surface(
            shape = RoundedCornerShape(50), color = MaterialTheme.colorScheme.surfaceContainerHigh.copy(alpha = 0.9f),
            modifier = Modifier.align(Alignment.BottomStart).padding(Mass.rand),
        ) {
            Text(de.nglab.sentinel.kern.oepnv.OepnvZweck.QUELLE, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp))
        } else if (navi == null && verlauf == null) Column(
            Modifier.align(Alignment.BottomCenter).padding(horizontal = Mass.rand, vertical = Mass.abstand).fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(Mass.abstand),
        ) {
            if (einsatz && platzierung == null) Row(horizontalArrangement = Arrangement.spacedBy(Mass.abstand), verticalAlignment = Alignment.CenterVertically) {
                Fortbewegungswahl(modell, stand, Modifier.weight(1f)) { art ->
                    when (art) {
                        Fortbewegung.Fahrzeug -> fahrzeugWahl = true
                        // ÖPNV braucht eine Fahrt: Live-Ansicht einschalten, Fahrzeug antippen, „Selbst einsteigen“
                        else -> if (stand.ich?.data?.oepnv == null) oepnvKarteOeffnen(de.nglab.sentinel.kern.oepnv.OepnvZweck.Einsteigen)
                        else modell.lage.fortbewegungSetzen(art, oepnv = stand.ich?.data?.oepnv)
                    }
                }
                AKnopf(modell, stand, Modifier.weight(1f))
                ZurAKnopf(stand) { hinfuehren(Naviziel.APosition) }
            }
            if (einsatz) Lageleiste(modell, stand) { lageUebersicht = true }
        }

        // Tempo und Tempolimit unten links (in Bewegung, auch ohne Navigation)
        if (navi == null && verlauf == null) {
            val o = ortJetzt
            val kmh = o?.tempo?.let { (it * 3.6).toInt() }?.takeIf { it >= 5 }
            if (kmh != null || tempolimitJetzt != null) Row(
                Modifier.align(Alignment.BottomStart).padding(start = 16.dp, bottom = 132.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically,
            ) {
                kmh?.let {
                    Surface(shape = RoundedCornerShape(12.dp), tonalElevation = 3.dp, shadowElevation = 3.dp) {
                        Column(Modifier.padding(horizontal = 10.dp, vertical = 4.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                            Text("$it", fontWeight = FontWeight.Bold, style = MaterialTheme.typography.titleMedium)
                            Text("km/h", style = MaterialTheme.typography.labelSmall)
                        }
                    }
                }
                tempolimitJetzt?.let { Tempolimit(it) }
            }
        }
    }

    if (sucht) {
        ModalBottomSheet(onDismissRequest = { sucht = false }, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
            Suche(modell, stand, if (liveAn) live else null, schliessen = { sucht = false }) { e ->
                sucht = false
                if (oepnvZweck != null && e !is Suchergebnis.Linie) {
                    // Auf der ÖPNV-Karte führt die Suche nur die Karte dorthin
                    when (e) {
                        is Suchergebnis.Objekt -> e.punkt?.let { steuerung.zeigen(it, 16.0) }
                        is Suchergebnis.Halt -> steuerung.zeigen(e.halt.punkt, 16.0)
                        is Suchergebnis.Ort -> steuerung.zeigen(e.treffer.punkt, 16.0)
                        else -> Unit
                    }
                    return@Suche
                }
                when (e) {
                    is Suchergebnis.Navi -> hinfuehren(e.ziel)
                    is Suchergebnis.Objekt -> {
                        e.punkt?.let { steuerung.zeigen(it) }
                        auswahl = e.objekt
                    }
                    is Suchergebnis.Linie -> {
                        live.linienFilter = e.name; linienFilter = e.name; liveStand++
                        val punkte = live.linienPunkte(e.name)
                        if (punkte.isNotEmpty()) steuerung.zeigen(GeoPunkt(punkte.map { it.lat }.average(), punkte.map { it.lon }.average()), 13.0)
                    }
                    is Suchergebnis.Halt -> steuerung.zeigen(e.halt.punkt, 16.0)
                    is Suchergebnis.Ort -> {
                        steuerung.zeigen(e.treffer.punkt, 17.0)
                        steuerung.markieren(e.treffer.punkt)
                        ortTreffer = e.treffer
                    }
                }
            }
        }
    }

    ortTreffer?.let { t ->
        ModalBottomSheet(onDismissRequest = { ortTreffer = null; steuerung.markieren(null) }) {
            Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(t.titel, style = MaterialTheme.typography.titleLarge)
                if (t.untertitel.isNotBlank()) Text(t.untertitel, color = MaterialTheme.colorScheme.onSurfaceVariant)
                StrassenbildVorschau(modell, t.punkt)
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Button(onClick = { ortTreffer = null; steuerung.markieren(null); hinfuehren(Naviziel.Ort(t.punkt, t.titel)) }, modifier = Modifier.weight(1f).height(52.dp)) { Text("Hinführen") }
                    OutlinedButton(onClick = { ortTreffer = null; plusOrt = t.punkt; plus = true }, modifier = Modifier.weight(1f).height(52.dp)) { Text("Hier anlegen") }
                }
            }
        }
    }

    auswahl?.let { a ->
        ModalBottomSheet(onDismissRequest = { auswahl = null }, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = false)) {
            val ort by modell.ort.collectAsStateWithLifecycle()
            val kontext = androidx.compose.ui.platform.LocalContext.current
            Kurzuebersicht(modell, stand, a, ort?.let { GeoPunkt(it.lat, it.lon) }, tippPunkt, live, sonderbereich, schliessen = { auswahl = null }) { k, info ->
                auswahl = null
                when (k) {
                    Kurzaktion.Hinfuehren -> when (a.art) {
                        Objektart.OepnvLive, Objektart.HaltLive -> info.ort?.let { hinfuehren(Naviziel.Ort(it, info.titel)) }
                        else -> hinfuehren(if (stand.einsatz.a?.memberId == a.id && a.art == Objektart.Kraft) Naviziel.APosition else Naviziel.Objekt(a))
                    }
                    Kurzaktion.Bearbeiten -> if (a.art == Objektart.Fahrzeug) fahrzeugBearbeitung = a.id
                        else stand.markierungen[a.id]?.let { editor = Markierungsbearbeitung(a.id, it.data, neu = false) }
                    Kurzaktion.Verschieben -> platzierung = Platzierung(Platzierung.Zweck.Verschieben(a.id))
                    Kurzaktion.StandortSetzen -> platzierung = Platzierung(Platzierung.Zweck.ZielOrt(a.id))
                    Kurzaktion.Verlauf -> {
                        val v = de.nglab.sentinel.kern.spur.Verlauf.fuer(stand, a, info.titel) ?: return@Kurzuebersicht
                        verlauf = v
                        verlaufStelle = null
                        val jetzt = System.currentTimeMillis()
                        val mitternacht = java.time.LocalDate.now().atStartOfDay(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
                        verlaufLaden(v, de.nglab.sentinel.kern.spur.Verlauf.zeitraeume(jetzt, mitternacht)[1])
                    }
                    Kurzaktion.Anrufen -> info.telefon?.let {
                        kontext.startActivity(android.content.Intent(android.content.Intent.ACTION_DIAL, android.net.Uri.parse("tel:$it")))
                    }
                    Kurzaktion.Details -> when (a.art) {
                        Objektart.OepnvLive -> fahrtAnsicht = a.id
                        Objektart.HaltLive -> abfahrten = live.halt(a.id)
                        else -> zielansicht = a.id
                    }
                }
            }
        }
    }

    // Aus einem anderen Tab: anlegen bzw. hinführen
    androidx.compose.runtime.LaunchedEffect(auftrag) {
        val a = auftrag ?: return@LaunchedEffect
        a.was?.let { anlegen(it) }
        a.ziel?.let { hinfuehren(it) }
        a.oepnv?.let { z ->
            val ort = (z as? de.nglab.sentinel.kern.oepnv.OepnvZweck.Zielperson)?.let { Kurzinfo.fuer(stand, KartenObjekt(Objektart.Ziel, it.zielId), System.currentTimeMillis(), null)?.ort }
            oepnvKarteOeffnen(z, ort)
        }
        auftragErledigt()
    }

    // Aus einem anderen Tab: Objekt zeigen und Kurzübersicht öffnen
    androidx.compose.runtime.LaunchedEffect(fokus) {
        val f = fokus ?: return@LaunchedEffect
        Kurzinfo.fuer(stand, f, System.currentTimeMillis(), null)?.ort?.let { steuerung.zeigen(it, 17.0) }
        auswahl = f
        fokusErledigt()
    }

    fahrzeugBearbeitung?.let { id -> FahrzeugEditor(modell, stand, id, neu = false) { fahrzeugBearbeitung = null } }

    fahrtAnsicht?.let { id ->
        ModalBottomSheet(onDismissRequest = { fahrtAnsicht = null }) { FahrtAnsicht(modell, id, oepnvZweck) { fahrtAnsicht = null; oepnvKarteSchliessen() } }
    }
    abfahrten?.let { h ->
        ModalBottomSheet(onDismissRequest = { abfahrten = null }) {
            AbfahrtenAnsicht(modell, h, fahrtWaehlen = { abfahrten = null; fahrtAnsicht = it }) { abfahrten = null; oepnvKarteSchliessen() }
        }
    }

    zielansicht?.let { id ->
        ModalBottomSheet(onDismissRequest = { zielansicht = null }, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
            Zielansicht(
                modell, stand, id,
                zurueck = { zielansicht = null },
                aufKarte = {
                    zielansicht = null
                    Kurzinfo.fuer(stand, KartenObjekt(Objektart.Ziel, id), System.currentTimeMillis(), null)?.ort?.let { steuerung.zeigen(it, 17.0) }
                },
                standortSetzen = { zielansicht = null; platzierung = Platzierung(Platzierung.Zweck.ZielOrt(id)) },
                oeffnen = { zielansicht = it },
                hinfuehren = { zielansicht = null; hinfuehren(Naviziel.Objekt(KartenObjekt(Objektart.Ziel, id))) },
                oepnvEinsteigen = {
                    zielansicht = null
                    oepnvKarteOeffnen(de.nglab.sentinel.kern.oepnv.OepnvZweck.Zielperson(id), Kurzinfo.fuer(stand, KartenObjekt(Objektart.Ziel, id), System.currentTimeMillis(), null)?.ort)
                },
            )
        }
    }

    if (lageUebersicht) {
        ModalBottomSheet(onDismissRequest = { lageUebersicht = false }) { LageUebersicht(stand) }
    }

    if (ebenenWahl) {
        ModalBottomSheet(onDismissRequest = { ebenenWahl = false }, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
            KartenebenenAnsicht(stand, ebenen, aendern = { ebenen = it }) { ebenenWahl = false }
        }
    }

    if (objekteOffen) {
        ModalBottomSheet(onDismissRequest = { objekteOffen = false }, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
            ObjektlisteAnsicht(modell, stand, schliessen = { objekteOffen = false }) { hinfuehren(it) }
        }
    }

    if (verlaufWahl) {
        ModalBottomSheet(onDismissRequest = { verlaufWahl = false }) {
            Text("Standortverlauf", style = MaterialTheme.typography.titleLarge, modifier = Modifier.padding(horizontal = 24.dp, vertical = 8.dp))
            LazyColumn {
                for ((gruppe, eintraege) in de.nglab.sentinel.kern.spur.Verlauf.auswahl(stand)) {
                    item { Text(gruppe, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.primary, modifier = Modifier.padding(start = 24.dp, top = 12.dp)) }
                    items(eintraege) { v ->
                        ListItem(
                            headlineContent = { Text(v.titel) },
                            modifier = Modifier.clickable {
                                verlaufWahl = false
                                verlauf = v
                                verlaufStelle = null
                                val jetzt = System.currentTimeMillis()
                                val mitternacht = java.time.LocalDate.now().atStartOfDay(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
                                verlaufLaden(v, de.nglab.sentinel.kern.spur.Verlauf.zeitraeume(jetzt, mitternacht)[1])
                            },
                        )
                    }
                }
            }
        }
    }
    if (fahrzeugWahl) {
        ModalBottomSheet(onDismissRequest = { fahrzeugWahl = false }) {
            FahrzeugWaehlen(modell, stand) { fahrzeugWahl = false }
        }
    }

    if (plus) {
        ModalBottomSheet(onDismissRequest = { plus = false; plusOrt = null; steuerung.markieren(null) }) {
            PlusMenue(paket = stand.istPaketbereich, orte = sonderbereich == de.nglab.sentinel.kern.lage.Bereich.DauerhafteOrte, dauerhaftBearbeiten = if (sonderbereich == de.nglab.sentinel.kern.lage.Bereich.Lage) ({ plus = false; plusOrt = null; steuerung.markieren(null); modell.dauerhaftOffen.value = true }) else null, schliessen = { plus = false; plusOrt = null; steuerung.markieren(null) }, waehlen = ::anlegen)
        }
    }

    if (verbindungenOffen) {
        ModalBottomSheet(onDismissRequest = { verbindungenOffen = false }, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
            val ort by modell.ort.collectAsStateWithLifecycle()
            VerbindungenAnsicht(modell, ort?.let { GeoPunkt(it.lat, it.lon) }, navi?.route?.lastOrNull()) { verbindungenOffen = false }
        }
    }

    if (streckeOffen) {
        ModalBottomSheet(onDismissRequest = { streckeOffen = false }, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
            StreckenEditor(modell, streckeNahe, Sonderbereich.zielEbene(stand, sonderbereich)) { streckeOffen = false }
        }
    }

    editor?.let { b ->
        ModalBottomSheet(onDismissRequest = { editor = null }, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
            MarkierungsEditor(
                stand, b.markierung, b.neu,
                zuletzt = stand.markierungen[b.id]?.let { "Zuletzt geändert von ${stand.name(it.updatedBy)}" },
                abbrechen = { editor = null },
                sichern = { modell.lage.markierungSichern(it, b.id); editor = null },
                verschieben = { editor = null; platzierung = Platzierung(Platzierung.Zweck.Verschieben(b.id)) },
                loeschen = { modell.lage.loeschen(Art.Markierung, b.id); editor = null },
                dazu = { modell.lage.markierungSichern(it, Lage.neueId()) },
                modell = modell,
            )
        }
    }

    neuesZiel?.let { z ->
        ModalBottomSheet(onDismissRequest = { neuesZiel = null }, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
            ZielAnlegen(z, abbrechen = { neuesZiel = null }) { modell.lage.setzen(Art.Ziel, Lage.neueId(), it); neuesZiel = null }
        }
    }
}

/** Auftrag aus einem anderen Tab an die Karte: anlegen oder hinführen. */
private class Anlegeauftrag(val was: Anlegbar? = null, val ziel: Naviziel? = null, val oepnv: de.nglab.sentinel.kern.oepnv.OepnvZweck? = null)

/** Offener Markierungseditor: Kennung, Ausgangsstand, neu angelegt oder bestehend. */
private data class Markierungsbearbeitung(val id: String, val markierung: Markierung, val neu: Boolean)

/**
 * Notrufknopf wie auf iOS: auslösen erst nach 1,5 s Halten (Ring füllt sich), damit ein versehentlicher Tipp nichts
 * auslöst. Den eigenen Notruf beendet ein Tipp mit Rückfrage.
 */
@Composable
private fun SosKnopf(eigenerNotruf: Boolean, ausloesen: () -> Unit, beenden: () -> Unit) {
    var fortschritt by remember { mutableStateOf(0f) }
    var rueckfrage by remember { mutableStateOf(false) }
    val bereich = androidx.compose.runtime.rememberCoroutineScope()
    var halten by remember { mutableStateOf<kotlinx.coroutines.Job?>(null) }
    val haptik = androidx.compose.ui.platform.LocalHapticFeedback.current
    Box(contentAlignment = Alignment.Center, modifier = Modifier.size(48.dp)) {
        Surface(
            color = SentinelFarben.aPosition,
            contentColor = Color.White,
            shape = CircleShape,
            shadowElevation = 4.dp,
            modifier = Modifier.size(48.dp).testTag("SOS").pointerInput(eigenerNotruf) {
                detectTapGestures(
                    onPress = {
                        if (eigenerNotruf) return@detectTapGestures
                        halten = bereich.launch {
                            val start = System.currentTimeMillis()
                            while (fortschritt < 1f) {
                                fortschritt = ((System.currentTimeMillis() - start) / 1500f).coerceAtMost(1f)
                                kotlinx.coroutines.delay(16)
                            }
                            haptik.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.LongPress)
                            ausloesen()
                        }
                        tryAwaitRelease()
                        halten?.cancel()
                        fortschritt = 0f
                    },
                    onTap = { if (eigenerNotruf) rueckfrage = true },
                )
            },
        ) {
            Box(contentAlignment = Alignment.Center) { Text(if (eigenerNotruf) "Ende" else "SOS", fontWeight = FontWeight.Bold) }
        }
        if (fortschritt > 0f) androidx.compose.material3.CircularProgressIndicator(progress = { fortschritt }, modifier = Modifier.size(54.dp), color = Color.White, strokeWidth = 4.dp)
    }
    if (rueckfrage) {
        androidx.compose.material3.AlertDialog(
            onDismissRequest = { rueckfrage = false },
            title = { Text("Notruf beenden?") },
            confirmButton = { androidx.compose.material3.TextButton(onClick = { rueckfrage = false; beenden() }) { Text("Beenden") } },
            dismissButton = { androidx.compose.material3.TextButton(onClick = { rueckfrage = false }) { Text("Abbrechen") } },
        )
    }
}

/** Kurzübersicht eines angetippten Objekts: Inhalt aus dem Kern (gleich wie auf iOS), Aktionen als Knöpfe. */
@Composable
private fun Kurzuebersicht(modell: AppModell, stand: LageStand, a: KartenObjekt, ich: GeoPunkt?, tipp: GeoPunkt?, live: de.nglab.sentinel.kern.oepnv.OepnvLive, bereich: de.nglab.sentinel.kern.lage.Bereich, schliessen: () -> Unit = {}, aktion: (Kurzaktion, Kurzinfo) -> Unit) {
    val jetzt = System.currentTimeMillis()
    val info = (live.kurzinfo(a, jetzt) ?: Kurzinfo.fuer(stand, a, jetzt, ich)) ?: run {
        Text("Nicht mehr in der Lage", modifier = Modifier.padding(20.dp))
        return
    }
    val infoMitStelle = de.nglab.sentinel.kern.lage.Tippstelle.ergaenzen(info, stand, a, tipp, modell.spuren)
    Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            // Wie auf iOS: Flächen, Linien und Räume als umrandetes Feld in ihrer Farbe, sonst Symbol im Farbkreis.
            val form = stand.markierungen[a.id]?.data?.typ?.takeIf { a.art == Objektart.Markierung }
            val flaeche = form != null && !form.istOepnv && form !in setOf(de.nglab.sentinel.kern.modell.Form.Marker, de.nglab.sentinel.kern.modell.Form.Text, de.nglab.sentinel.kern.modell.Form.Haltestellen)
            if (flaeche) Box(
                Modifier.size(44.dp).background(hexFarbe(info.farbe).copy(alpha = 0.6f), RoundedCornerShape(6.dp))
                    .border(2.dp, hexFarbe(info.farbe), RoundedCornerShape(6.dp)),
            )
            else if (form != null && form.istOepnv && stand.markierungen[a.id]?.data?.linie != null) {
                val l = stand.markierungen[a.id]!!.data.linie!!
                Box(Modifier.size(44.dp), contentAlignment = Alignment.Center) { Linienschild(l.ref, l.typ, l.farbe, groesse = 20f) }
            }
            else Box(Modifier.size(44.dp).background(hexFarbe(info.farbe), CircleShape), contentAlignment = Alignment.Center) {
                Icon(info.symbol.bild(), null, tint = Color.White)
            }
            Column(Modifier.weight(1f)) {
                Text(info.titel, style = MaterialTheme.typography.titleLarge, maxLines = 2)
                if (info.untertitel.isNotBlank()) Text(info.untertitel, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        val knoepfe = Sonderbereich.aktionen(stand, a, info, bereich).filter { it in UMGESETZT }
        val gesperrt = stand.markierungen[a.id]?.data?.let { a.art == Objektart.Markierung && Sonderbereich.gesperrt(stand, it, bereich) } ?: false
        if (gesperrt) Text(Sonderbereich.GESPERRT_TEXT, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        if (knoepfe.isNotEmpty()) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                knoepfe.forEachIndexed { i, k ->
                    if (i == 0) Button(onClick = { aktion(k, info) }, modifier = Modifier.weight(1f).height(48.dp)) { Text(k.titel, maxLines = 1) }
                    else OutlinedButton(onClick = { aktion(k, info) }, modifier = Modifier.weight(1f).height(48.dp)) { Text(k.titel, maxLines = 1) }
                }
            }
        }
        // Straßenbild bei festen Orten (Ziele, Markierungen), nicht bei bewegten Kräften und Fahrzeugen
        if (a.art == Objektart.Ziel || a.art == Objektart.Markierung) info.ort?.let { StrassenbildVorschau(modell, it) }
        // Fahrzeug: Bild und Einsatzschalter wie auf iOS
        if (a.art == Objektart.Fahrzeug) stand.fahrzeuge[a.id]?.let { FahrzeugKopf(modell, stand, it) }
        // Abschnitte wie auf iOS (Status, Fahrzeug, Standort, Fahrt, Alarm, Notiz …), darunter „Zuletzt geändert“.
        // „A abgeben“ direkt unter „Hält die A-Position“, nur bei der eigenen Kraft (wie auf iOS); schließt danach.
        Kurzabschnitte(infoMitStelle, aAbgeben = if (a.art == Objektart.Kraft && a.id == stand.ichId) ({ modell.lage.aFreigeben(); schliessen() }) else null)
        // Fotos und Dateien der Markierung zum Ansehen (wie auf iOS)
        if (a.art == Objektart.Markierung) stand.markierungen[a.id]?.data?.takeIf { it.anhaenge.isNotEmpty() }?.let { m ->
            AnhangListe(modell, m.anhaenge, nurAnsehen = true, hinzufuegen = {}, entfernen = {})
        }
        info.fusszeile?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
    }
}

/** Abschnitte einer Kurzinfo wie auf iOS: Titel, Zeilen in einer Fläche, Fußnote; Sonderzeilen (Echtzeit, Countdown). */
@Composable
fun Kurzabschnitte(info: Kurzinfo, aAbgeben: (() -> Unit)? = null) {
    for ((titel, zeilen) in info.zeilen.groupBy { it.abschnitt }) {
        if (titel.isNotEmpty() && titel !in Kurzinfo.OHNE_UEBERSCHRIFT) Text(titel, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh) {
            Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
                zeilen.forEachIndexed { i, z ->
                    if (i > 0) androidx.compose.material3.HorizontalDivider()
                    Kurzzeilenansicht(z)
                    if (z.titel == Kurzinfo.HAELT_A && aAbgeben != null) {
                        androidx.compose.material3.HorizontalDivider()
                        androidx.compose.material3.TextButton(onClick = aAbgeben, colors = androidx.compose.material3.ButtonDefaults.textButtonColors(contentColor = MaterialTheme.colorScheme.error)) { Text("A abgeben") }
                    }
                }
            }
        }
        info.fussnoten[titel]?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
    }
}

@Composable
private fun Kurzzeilenansicht(z: de.nglab.sentinel.kern.lage.Kurzzeile) {
    val grau = MaterialTheme.colorScheme.onSurfaceVariant
    val sonder = when (z.wert.takeIf { z.titel.isEmpty() }) {
        Kurzinfo.ECHTZEIT -> Color(0xFF34C759)
        Kurzinfo.FAHRPLAN -> grau
        Kurzinfo.GESCHAETZT -> Color(0xFFFF9500)
        else -> null
    }
    when {
        sonder != null -> Text(z.wert, style = MaterialTheme.typography.bodySmall, color = sonder, modifier = Modifier.padding(vertical = 10.dp))
        z.titel.isEmpty() && z.wert == Kurzinfo.KEIN_STANDORT -> Text(z.wert, color = grau, modifier = Modifier.padding(vertical = 10.dp))
        z.titel == Kurzinfo.VERSCHWINDET && z.wert.toLongOrNull() != null -> {
            var jetzt by remember { mutableStateOf(System.currentTimeMillis()) }
            androidx.compose.runtime.LaunchedEffect(z.wert) { while (true) { jetzt = System.currentTimeMillis(); kotlinx.coroutines.delay(1000) } }
            Row(Modifier.padding(vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(z.titel, color = grau, modifier = Modifier.width(110.dp))
                Text(de.nglab.sentinel.kern.format.Format.countdown(z.wert.toLong(), jetzt), modifier = Modifier.weight(1f), fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace)
            }
        }
        // Alarmziele mit Symbol (wie auf iOS); gelöschtes Ziel mit Fragezeichen
        z.symbol != null || (z.abschnitt == "Alarm" && z.wert.isEmpty() && z.titel.isNotEmpty()) -> Row(Modifier.padding(vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(z.symbol?.bild() ?: Icons.Filled.QuestionMark, null, tint = MaterialTheme.colorScheme.primary)
            Text(z.titel, modifier = Modifier.weight(1f))
        }
        else -> Row(Modifier.padding(vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            if (z.titel.isNotEmpty()) Text(z.titel, color = if (z.wert.isEmpty()) MaterialTheme.colorScheme.onSurface else grau, modifier = if (z.wert.isEmpty()) Modifier.weight(1f) else Modifier.width(110.dp))
            if (z.wert.isNotEmpty()) Text(z.wert, modifier = Modifier.weight(1f), fontWeight = if (z.titel == "Kennzeichen") FontWeight.SemiBold else null,
                fontFamily = if (z.titel == "Kennzeichen") androidx.compose.ui.text.font.FontFamily.Monospace else null)
        }
    }
}

/** Aktionen, die es in dieser Ausbaustufe schon gibt (Details folgen mit der Zielansicht). */
private val UMGESETZT = Kurzaktion.entries.toSet()

/** Lageübersicht (aus der Lageleiste): Einsatz, Funkkanal, A-Position und Erreichbarkeit der Kräfte mit Anrufen. */
@Composable
private fun LageUebersicht(stand: LageStand) {
    val kontext = androidx.compose.ui.platform.LocalContext.current
    val jetzt = System.currentTimeMillis()
    LazyColumn(Modifier.fillMaxWidth().padding(bottom = 24.dp)) {
        item {
            Column(Modifier.padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(stand.einsatz.titel.ifBlank { stand.aktuelleInstanz?.data?.name ?: "Lage" }, style = MaterialTheme.typography.titleLarge)
                Text(listOfNotNull(stand.einsatz.funkkanal?.let { "Kanal $it" }, stand.aHalter?.let { "A: ${it.data.spitzname} (${stand.fortbewegungText(it.data)})" }).joinToString(" · ").ifBlank { "Kein Kanal, keine A" }, color = MaterialTheme.colorScheme.onSurfaceVariant)
                if (stand.einsatz.hinweise.isNotBlank()) Text(stand.einsatz.hinweise)
                Text("Kräfte", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.padding(top = 12.dp))
            }
        }
        items(de.nglab.sentinel.kern.lage.Kraefteansicht.sortiert(stand), key = { it.id }) { f ->
            ListItem(
                headlineContent = { Text(f.data.spitzname) },
                supportingContent = { Text(de.nglab.sentinel.kern.lage.Kraefteansicht.status(stand, f, jetzt), maxLines = 1) },
                trailingContent = {
                    if (f.data.telefon.isNotBlank() && f.id != stand.ichId) androidx.compose.material3.FilledTonalButton(onClick = {
                        kontext.startActivity(android.content.Intent(android.content.Intent.ACTION_DIAL, android.net.Uri.parse("tel:${f.data.telefon}")))
                    }) { Text("Anrufen") }
                },
            )
        }
    }
}
