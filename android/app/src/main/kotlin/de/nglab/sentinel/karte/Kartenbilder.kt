package de.nglab.sentinel.karte

import android.content.res.Resources
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Restaurant
import androidx.compose.material.icons.filled.LocalCafe
import androidx.compose.material.icons.filled.LocalBar
import androidx.compose.material.icons.filled.ShoppingBag
import androidx.compose.material.icons.filled.LocalHospital
import androidx.compose.material.icons.filled.School
import androidx.compose.material.icons.filled.Hotel
import androidx.compose.material.icons.filled.AccountBalance
import androidx.compose.material.icons.filled.LocalGasStation
import androidx.compose.material.icons.filled.Park
import androidx.compose.material.icons.filled.Apartment
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Call
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material.icons.filled.DirectionsBus
import androidx.compose.material.icons.filled.DirectionsCar
import androidx.compose.material.icons.filled.DirectionsWalk
import androidx.compose.material.icons.filled.DoorFront
import androidx.compose.material.icons.filled.Euro
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Group
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.LocalParking
import androidx.compose.material.icons.filled.LocalShipping
import androidx.compose.material.icons.filled.LocationOn
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.MyLocation
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.PhotoCamera
import androidx.compose.material.icons.filled.Radar
import androidx.compose.material.icons.filled.Shield
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.filled.Timeline
import androidx.compose.material.icons.filled.Gesture
import androidx.compose.material.icons.filled.Title
import androidx.compose.material.icons.filled.Tram
import androidx.compose.material.icons.filled.Subway
import androidx.compose.material.icons.filled.Train
import androidx.compose.material.icons.filled.DirectionsBoat
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material.icons.filled.Work
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.VectorGroup
import androidx.compose.ui.graphics.vector.VectorPath
import androidx.compose.ui.graphics.vector.toPath
import de.nglab.sentinel.kern.karte.Symbol
import org.maplibre.android.maps.Style

/** Material-Symbol zu jedem plattformneutralen Symbol des Kerns. */
fun Symbol.bild(): ImageVector = when (this) {
    Symbol.Fuss, Symbol.Gehen -> Icons.Filled.DirectionsWalk
    Symbol.Fahrzeug, Symbol.Zielfahrzeug, Symbol.Auto -> Icons.Filled.DirectionsCar
    Symbol.Oepnv, Symbol.Bahn -> Icons.Filled.Tram
    Symbol.Person, Symbol.Mensch -> Icons.Filled.Person
    Symbol.Objekt, Symbol.Haus -> Icons.Filled.Home
    Symbol.Nadel -> Icons.Filled.LocationOn
    Symbol.Fahne -> Icons.Filled.Flag
    Symbol.Auge -> Icons.Filled.Visibility
    Symbol.Gebaeude -> Icons.Filled.Apartment
    Symbol.Warnung -> Icons.Filled.Warning
    Symbol.Kamera -> Icons.Filled.PhotoCamera
    Symbol.Tuer -> Icons.Filled.DoorFront
    Symbol.Parken -> Icons.Filled.LocalParking
    Symbol.Kreuz -> Icons.Filled.Add
    Symbol.Stern -> Icons.Filled.Star
    Symbol.Verboten -> Icons.Filled.Cancel
    Symbol.Text, Symbol.A -> Icons.Filled.Title
    Symbol.Fahndungsraum -> Icons.Filled.Radar
    Symbol.Haltestelle, Symbol.Bus, Symbol.Doppeldecker -> Icons.Filled.DirectionsBus
    Symbol.Strecke, Symbol.Linie, Symbol.Flaeche, Symbol.Pfeil -> Icons.Filled.Timeline
    Symbol.Kreis -> Icons.Filled.MyLocation
    Symbol.Schild -> Icons.Filled.Shield
    Symbol.Geofence -> Icons.Filled.Notifications
    Symbol.Verlauf -> Icons.Filled.Timeline
    Symbol.Spur -> Icons.Filled.Gesture
    Symbol.Ordner -> Icons.Filled.Folder
    Symbol.Aktenkoffer -> Icons.Filled.Work
    Symbol.Ziel -> Icons.Filled.MyLocation
    Symbol.Personen -> Icons.Filled.Group
    Symbol.Lkw -> Icons.Filled.LocalShipping
    Symbol.Telefon -> Icons.Filled.Call
    Symbol.Geld -> Icons.Filled.Euro
    Symbol.Schloss -> Icons.Filled.Lock
    Symbol.Glocke -> Icons.Filled.Notifications
    Symbol.Essen -> Icons.Filled.Restaurant
    Symbol.Kaffee -> Icons.Filled.LocalCafe
    Symbol.Bar -> Icons.Filled.LocalBar
    Symbol.Einkauf -> Icons.Filled.ShoppingBag
    Symbol.Gesundheit -> Icons.Filled.LocalHospital
    Symbol.Bildung -> Icons.Filled.School
    Symbol.Hotel -> Icons.Filled.Hotel
    Symbol.Kultur -> Icons.Filled.AccountBalance
    Symbol.Tanken -> Icons.Filled.LocalGasStation
    Symbol.Park -> Icons.Filled.Park
}

/**
 * Erzeugt die Bilder, die der gemeinsame Kartenstil anfordert, erst wenn sie gebraucht werden (`grund-#RRGGBB`,
 * `schild-#RRGGBB`, `sym-<schlüssel>`, `zeichen-a`, `ich-*`). Maße wie auf iOS: Symbol 28 dp mit Hof, Zeichen 15 dp.
 */
object Kartenbilder {
    private val dichte = Resources.getSystem().displayMetrics.density
    private fun px(dp: Float) = dp * dichte

    fun anlegen(style: Style, name: String) {
        when {
            name.startsWith("grund-") -> style.addImage(name, grund(farbe(name.removePrefix("grund-"))))
            name.startsWith("schild-") -> {
                val b = schild(farbe(name.removePrefix("schild-")))
                // Dehnbar in der Mitte, damit das Schild mit dem Text der Linie wächst.
                val rand = px(5f)
                style.addImage(
                    name, b,
                    listOf(org.maplibre.android.maps.ImageStretches(rand, b.width - rand)),
                    listOf(org.maplibre.android.maps.ImageStretches(rand, b.height - rand)),
                    org.maplibre.android.maps.ImageContent(rand, rand, b.width - rand, b.height - rand),
                )
            }
            name.startsWith("etikett-") -> {
                val b = etikett(farbe(name.removePrefix("etikett-")))
                val rand = px(9f)
                style.addImage(
                    name, b,
                    listOf(org.maplibre.android.maps.ImageStretches(rand, b.width - rand)),
                    listOf(org.maplibre.android.maps.ImageStretches(px(8f), b.height - px(8f))),
                    org.maplibre.android.maps.ImageContent(px(6f), px(1f), b.width - px(6f), b.height - px(1f)),
                )
            }
            // Orte der Grundkarte: „ort-<symbol>-#RRGGBB“, farbiger Kreis mit weißem Zeichen (wie die bisherige Karte).
            name.startsWith("ort-") -> {
                val teile = name.removePrefix("ort-").split("-#")
                val symbol = Symbol.entries.firstOrNull { it.schluessel == teile.first() }
                if (symbol != null) style.addImage(name, ort(symbol, farbe("#" + teile.getOrElse(1) { "8E8E93" })))
            }
            name.startsWith("fz|") -> de.nglab.sentinel.kern.oepnv.Fahrzeugbild.zerlegen(name)?.let { style.addImage(name, fahrzeug(it)) }
            name == "sym-a" -> style.addImage(name, grossesA())
            name.startsWith("sym-") -> Symbol.entries.firstOrNull { it.bildname == name }?.let { style.addImage(name, zeichen(it.bild(), 15f, Color.WHITE)) }
            name == "zeichen-a" -> style.addImage(name, buchstabeA())
            name == "ich-punkt" -> style.addImage(name, ichPunkt())
            name == "ich-pfeil" -> style.addImage(name, ichPfeil())
            name == "ich-fahrzeug" -> style.addImage(name, ichFahrzeug())
        }
    }

    private fun ort(symbol: Symbol, f: Int): Bitmap {
        val g = px(22f).toInt()
        val b = Bitmap.createBitmap(g, g, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        c.drawCircle(g / 2f, g / 2f, g / 2f - px(1f), Paint(Paint.ANTI_ALIAS_FLAG).apply { color = f; setShadowLayer(px(1f), 0f, px(0.5f), Color.argb(60, 0, 0, 0)) })
        c.drawCircle(g / 2f, g / 2f, g / 2f - px(1f), Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE; style = Paint.Style.STROKE; strokeWidth = px(1f) })
        val z = zeichen(symbol.bild(), 12f, Color.WHITE)
        c.drawBitmap(z, (g - z.width) / 2f, (g - z.height) / 2f, null)
        return b
    }

    private fun farbe(hex: String): Int = runCatching { Color.parseColor(hex) }.getOrDefault(Color.parseColor("#FF9F0A"))

    /** Abgerundetes Quadrat in der Gruppenfarbe mit weißem Rand und leichtem Schatten. */
    private fun grund(f: Int): Bitmap {
        val groesse = px(44f).toInt()
        val b = Bitmap.createBitmap(groesse, groesse, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        // Heller Hof (40 dp) und abgerundetes Quadrat (28 dp) mit weißem Rand, wie in der iOS-App.
        val hof = RectF(px(2f), px(2f), px(42f), px(42f))
        c.drawRoundRect(hof, px(9f), px(9f), Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(46, Color.red(f), Color.green(f), Color.blue(f)) })
        val r = RectF(px(8f), px(8f), px(36f), px(36f))
        val flaeche = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = f; setShadowLayer(px(2.5f), 0f, px(1f), Color.argb(80, 0, 0, 0)) }
        c.drawRoundRect(r, px(7f), px(7f), flaeche)
        val rand = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE; style = Paint.Style.STROKE; strokeWidth = px(2.5f) }
        c.drawRoundRect(r, px(7f), px(7f), rand)
        return b
    }

    /** Kapsel hinter Namen auf der Karte (wie auf iOS): leicht durchscheinend, feiner Rand, in der Mitte dehnbar. */
    private fun etikett(f: Int): Bitmap {
        val w = px(24f).toInt()
        val h = px(18f).toInt()
        val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        val r = RectF(px(0.5f), px(0.5f), w - px(0.5f), h - px(0.5f))
        c.drawRoundRect(r, px(8.5f), px(8.5f), Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(224, Color.red(f), Color.green(f), Color.blue(f)) })
        c.drawRoundRect(r, px(8.5f), px(8.5f), Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(31, 0, 0, 0); style = Paint.Style.STROKE; strokeWidth = px(0.5f) })
        return b
    }

    /** Linienschild: abgerundetes Rechteck in Linienfarbe mit weißem Rand. */
    /**
     * ÖPNV-Fahrzeug wie auf iOS: Lagekarte als Kapsel (24 dp) mit Fahrzeugsymbol und Nummer in Weiß, weißer Rand
     * (gestrichelt, wenn nur im Takt geschätzt), Schatten; ÖPNV-Karte als Liniennummer (S-Bahn rund, sonst eckig).
     */
    private fun fahrzeug(t: de.nglab.sentinel.kern.oepnv.Fahrzeugteile): Bitmap {
        val f = farbe(t.farbe)
        val rand = px(5f)
        if (t.stil == de.nglab.sentinel.kern.oepnv.Fahrzeugstil.Schild) {
            val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = if (t.hell) Color.BLACK else Color.WHITE
                textSize = px(9f * 1.25f)
                typeface = android.graphics.Typeface.create(android.graphics.Typeface.DEFAULT, 900, false)
            }
            val tw = text.measureText(t.nummer)
            val w = maxOf(tw + 2 * px(5f), px(22.5f))
            val h = px(17.5f)
            val b = Bitmap.createBitmap((w + 2 * rand).toInt(), (h + 2 * rand).toInt(), Bitmap.Config.ARGB_8888)
            val c = Canvas(b)
            val r = RectF(rand, rand, rand + w, rand + h)
            val radius = px(if (t.rund) 8.75f else 1.9f)
            c.drawRoundRect(r, radius, radius, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = f; setShadowLayer(px(1.5f), 0f, 0f, Color.argb(90, 0, 0, 0)) })
            c.drawText(t.nummer, r.centerX() - tw / 2, r.centerY() - (text.ascent() + text.descent()) / 2, text)
            return b
        }
        val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textSize = px(13f)
            typeface = android.graphics.Typeface.create(android.graphics.Typeface.DEFAULT, 900, false)
        }
        val tw = if (t.nummer.isEmpty()) 0f else text.measureText(t.nummer)
        val icon = when (t.material) {
            "subway" -> androidx.compose.material.icons.Icons.Filled.Subway
            "train" -> androidx.compose.material.icons.Icons.Filled.Train
            "tram" -> androidx.compose.material.icons.Icons.Filled.Tram
            "directions_boat" -> androidx.compose.material.icons.Icons.Filled.DirectionsBoat
            else -> androidx.compose.material.icons.Icons.Filled.DirectionsBus
        }
        val z = zeichen(icon, 14f, Color.WHITE)
        val h = px(24f)
        val w = px(7f) + z.width + (if (tw > 0) px(3f) + tw else 0f) + px(7f)
        val b = Bitmap.createBitmap((w + 2 * rand).toInt(), (h + 2 * rand).toInt(), Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        val r = RectF(rand, rand, rand + w, rand + h)
        c.drawRoundRect(r, h / 2, h / 2, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = f; setShadowLayer(px(3f), 0f, px(1f), Color.argb(90, 0, 0, 0)) })
        c.drawBitmap(z, r.left + px(7f), r.centerY() - z.height / 2f, null)
        if (tw > 0) c.drawText(t.nummer, r.left + px(7f) + z.width + px(3f), r.centerY() - (text.ascent() + text.descent()) / 2, text)
        val kante = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE; style = Paint.Style.STROKE; strokeWidth = px(2f)
            if (t.stil == de.nglab.sentinel.kern.oepnv.Fahrzeugstil.Takt) pathEffect = android.graphics.DashPathEffect(floatArrayOf(px(3f), px(2f)), 0f)
        }
        val innen = RectF(r.left + px(1f), r.top + px(1f), r.right - px(1f), r.bottom - px(1f))
        c.drawRoundRect(innen, h / 2 - px(1f), h / 2 - px(1f), kante)
        return b
    }

    private fun schild(f: Int): Bitmap {
        val w = px(30f).toInt()
        val h = px(22f).toInt()
        val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        val r = RectF(px(1f), px(1f), w - px(1f), h - px(1f))
        c.drawRoundRect(r, px(5f), px(5f), Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE })
        c.drawRoundRect(RectF(r.left + px(1.5f), r.top + px(1.5f), r.right - px(1.5f), r.bottom - px(1.5f)), px(4f), px(4f), Paint(Paint.ANTI_ALIAS_FLAG).apply { color = f })
        return b
    }

    /** Material-Symbol als Bitmap (Pfade aus dem Vektor, 24er-Raster skaliert). */
    fun zeichen(bild: ImageVector, dp: Float, f: Int): Bitmap {
        val groesse = px(dp).toInt().coerceAtLeast(1)
        val b = Bitmap.createBitmap(groesse, groesse, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        val skala = groesse / bild.viewportWidth
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = f; style = Paint.Style.FILL }
        fun zeichnen(gruppe: VectorGroup) {
            for (knoten in gruppe) {
                when (knoten) {
                    is VectorPath -> {
                        val pfad: Path = knoten.pathData.toPath().asAndroidPath()
                        pfad.transform(Matrix().apply { setScale(skala, skala) })
                        c.drawPath(pfad, paint)
                    }
                    is VectorGroup -> zeichnen(knoten)
                }
            }
        }
        zeichnen(bild.root)
        return b
    }

    /** Großes „A“ auf dem roten Quadrat der A-Position. */
    private fun grossesA(): Bitmap {
        val g = px(22f).toInt()
        val b = Bitmap.createBitmap(g, g, Bitmap.Config.ARGB_8888)
        val text = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE; textSize = px(19f); typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD); textAlign = Paint.Align.CENTER }
        Canvas(b).drawText("A", g / 2f, g / 2f - (text.descent() + text.ascent()) / 2, text)
        return b
    }

    private fun buchstabeA(): Bitmap {
        val g = px(18f).toInt()
        val b = Bitmap.createBitmap(g, g, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        c.drawCircle(g / 2f, g / 2f, g / 2f - px(1f), Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#FF3B30") })
        c.drawCircle(g / 2f, g / 2f, g / 2f - px(1f), Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE; style = Paint.Style.STROKE; strokeWidth = px(1.5f) })
        val text = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE; textSize = px(11f); typeface = Typeface.DEFAULT_BOLD; textAlign = Paint.Align.CENTER }
        c.drawText("A", g / 2f, g / 2f - (text.descent() + text.ascent()) / 2, text)
        return b
    }

    /** Eigener Standort wie auf iOS: blauer Kreis (32 dp) mit weißem Rand und Symbol der Fortbewegung, darunter Name
     *  und Straße in einer kleinen Kapsel. Die Kreismitte liegt in der Bildmitte. */
    fun ichPunkt(symbol: ImageVector = Icons.Filled.DirectionsWalk, name: String = "", strasse: String = "", dunkel: Boolean = false): Bitmap {
        val kreis = px(32f)
        val zeilen = listOf(name, strasse).filter { it.isNotBlank() }
        val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = if (dunkel) Color.WHITE else Color.BLACK; textSize = px(11f); typeface = Typeface.DEFAULT_BOLD; textAlign = Paint.Align.CENTER
        }
        val zeile = text.fontSpacing
        val kapselB = (zeilen.maxOfOrNull { text.measureText(it) } ?: 0f) + px(12f)
        val kapselH = if (zeilen.isEmpty()) 0f else zeile * zeilen.size + px(4f)
        val unten = if (zeilen.isEmpty()) px(3f) else kapselH + px(2f)
        val breite = maxOf(kreis + px(6f), kapselB + px(2f))
        val hoehe = (kreis / 2 + unten) * 2
        val b = Bitmap.createBitmap(breite.toInt(), hoehe.toInt(), Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        val mx = breite / 2
        val my = hoehe / 2
        c.drawCircle(mx, my, kreis / 2, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#0A84FF"); setShadowLayer(px(3f), 0f, px(1f), Color.argb(77, 0, 0, 0)) })
        c.drawCircle(mx, my, kreis / 2 - px(1.5f), Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE; style = Paint.Style.STROKE; strokeWidth = px(3f) })
        val z = zeichen(symbol, 16f, Color.WHITE)
        c.drawBitmap(z, mx - z.width / 2f, my - z.height / 2f, null)
        if (zeilen.isNotEmpty()) {
            val oben = my + kreis / 2 + px(2f)
            val r = android.graphics.RectF(mx - kapselB / 2, oben, mx + kapselB / 2, oben + kapselH)
            val rund = minOf(px(9f), kapselH / 2)
            c.drawRoundRect(r, rund, rund, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = if (dunkel) Color.argb(217, 28, 28, 30) else Color.argb(217, 255, 255, 255) })
            zeilen.forEachIndexed { i, t -> c.drawText(t, mx, oben + px(2f) + zeile * i - text.ascent(), text) }
        }
        return b
    }

    private fun ichPfeil(): Bitmap {
        val g = px(48f).toInt()
        val b = Bitmap.createBitmap(g, g, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        val p = Path().apply {
            moveTo(g / 2f, px(4f)); lineTo(g - px(8f), g - px(6f)); lineTo(g / 2f, g - px(16f)); lineTo(px(8f), g - px(6f)); close()
        }
        c.drawPath(p, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#0A84FF"); setShadowLayer(px(3f), 0f, px(1f), Color.argb(90, 0, 0, 0)) })
        c.drawPath(p, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE; style = Paint.Style.STROKE; strokeWidth = px(2.5f); strokeJoin = Paint.Join.ROUND })
        return b
    }

    private fun ichFahrzeug(): Bitmap {
        val g = px(36f).toInt()
        val b = Bitmap.createBitmap(g, g, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        c.drawCircle(g / 2f, g / 2f, g / 2f - px(1f), Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE })
        c.drawCircle(g / 2f, g / 2f, g / 2f - px(3f), Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#0A84FF") })
        val z = zeichen(Icons.Filled.DirectionsCar, 20f, Color.WHITE)
        c.drawBitmap(z, (g - z.width) / 2f, (g - z.height) / 2f, null)
        return b
    }
}
