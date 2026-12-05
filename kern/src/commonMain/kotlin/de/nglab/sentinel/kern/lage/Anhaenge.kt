package de.nglab.sentinel.kern.lage

import de.nglab.sentinel.kern.modell.Anhang
import de.nglab.sentinel.kern.modell.Anhangart
import de.nglab.sentinel.kern.modell.Ziel
import de.nglab.sentinel.kern.netz.HochgeladeneDatei

/**
 * Fotos und Dateien an Zielen, gemeinsam für alle Plattformen. Die Datei liegt einmal auf dem Server (Blob); am Ziel
 * steht nur der Verweis. Ein Bild kann Titelfoto sein (`fotoBlob`), es erscheint dann in Kopfzeile und Liste.
 */
object Anhaenge {
    /** Höchste Kantenlänge, auf die Fotos vor dem Hochladen verkleinert werden (spart Speicher und Datenvolumen). */
    const val FOTO_KANTE = 2048
    const val FOTO_QUALITAET = 0.82

    fun aus(d: HochgeladeneDatei, name: String): Anhang = Anhang(
        blobId = d.id,
        art = when {
            d.mime.startsWith("image/") -> Anhangart.Bild
            d.mime.startsWith("audio/") -> Anhangart.Audio
            else -> Anhangart.Datei
        },
        name = name.take(120),
        mime = d.mime,
        groesse = d.groesse,
    )

    /** Anhang hinzufügen; das erste Bild wird Titelfoto, solange keines gesetzt ist. */
    fun hinzufuegen(z: Ziel, a: Anhang): Ziel {
        val neu = z.copy(anhaenge = z.anhaenge.filter { it.blobId != a.blobId } + a)
        return if (neu.fotoBlob == null && a.art == Anhangart.Bild) neu.copy(fotoBlob = a.blobId) else neu
    }

    /** Anhang entfernen; war es das Titelfoto, rückt das nächste Bild nach. */
    fun entfernen(z: Ziel, blobId: String): Ziel {
        val rest = z.anhaenge.filter { it.blobId != blobId }
        val titel = if (z.fotoBlob == blobId) rest.firstOrNull { it.art == Anhangart.Bild }?.blobId else z.fotoBlob
        return z.copy(anhaenge = rest, fotoBlob = titel)
    }

    fun alsTitelfoto(z: Ziel, blobId: String): Ziel = z.copy(fotoBlob = blobId)

    /** Titelfoto, auch bei älteren Ständen mit eigenem Fahrzeugfoto. */
    fun titelfoto(z: Ziel): String? = z.fotoBlob ?: z.fahrzeugFotoBlob

    fun bilder(z: Ziel): List<Anhang> = z.anhaenge.filter { it.art == Anhangart.Bild }
    fun dateien(z: Ziel): List<Anhang> = z.anhaenge.filter { it.art != Anhangart.Bild }

    /** Dieselben Schritte für eine reine Liste (Anhänge an Markierungen). */
    fun mit(liste: List<Anhang>, a: Anhang): List<Anhang> = liste.filter { it.blobId != a.blobId } + a
    fun ohne(liste: List<Anhang>, blobId: String): List<Anhang> = liste.filter { it.blobId != blobId }
    fun bilderIn(liste: List<Anhang>): List<Anhang> = liste.filter { it.art == Anhangart.Bild }
    fun dateienIn(liste: List<Anhang>): List<Anhang> = liste.filter { it.art != Anhangart.Bild }

    /** Wie bisher: höchstens 100 Anhänge, Dateien bis 15 MB, bis zu 30 Fotos auf einmal aus der Mediathek. */
    const val GRENZE = 100
    const val MAX_BYTES = 15L * 1024 * 1024
    const val MEDIATHEK_AUF_EINMAL = 30
    const val TITEL = "Fotos und Dateien"
    const val TITELBILD_HINWEIS = "Das erste Foto ist das Titelbild. Foto antippen zum Ansehen, Ersetzen oder Entfernen."
    const val ZU_GROSS = "Die Datei ist größer als 15 MB."
    const val UNLESBAR = "Die Datei konnte nicht gelesen werden."

    /** Kopf des Abschnitts: „Fotos und Dateien (3)“, ohne Zahl solange leer. */
    fun ueberschrift(anzahl: Int, titel: String = TITEL): String = if (anzahl == 0) titel else "$titel ($anzahl)"

    /** Reihenfolge wie bisher: das Titelbild steht vorn. */
    fun geordnet(liste: List<Anhang>, titelfoto: String?): List<Anhang> {
        val t = liste.firstOrNull { it.blobId == titelfoto && it.art == Anhangart.Bild } ?: return liste
        return listOf(t) + liste.filter { it.blobId != titelfoto }
    }

    /** Beschriftung einer Kachel bzw. des Auswahlblatts. */
    fun beschriftung(a: Anhang): String = if (a.art == Anhangart.Bild) "Foto" else a.name.ifEmpty { "Datei" }

    fun kannHinzufuegen(liste: List<Anhang>): Boolean = liste.size < GRENZE

    /** Anhang an derselben Stelle ersetzen (Foto ersetzen). */
    fun ersetzen(liste: List<Anhang>, blobId: String, a: Anhang): List<Anhang> =
        if (liste.none { it.blobId == blobId }) mit(liste, a) else liste.map { if (it.blobId == blobId) a else it }

    /** Am Ziel ersetzen; war es das Titelfoto, wird das neue Foto Titelfoto. */
    fun ersetzen(z: Ziel, blobId: String, a: Anhang): Ziel {
        val neu = z.copy(anhaenge = ersetzen(z.anhaenge, blobId, a))
        return if (z.fotoBlob == blobId) neu.copy(fotoBlob = a.blobId) else if (neu.fotoBlob == null && a.art == Anhangart.Bild) neu.copy(fotoBlob = a.blobId) else neu
    }

    fun istBild(a: Anhang): Boolean = a.art == Anhangart.Bild
    fun istAudio(a: Anhang): Boolean = a.art == Anhangart.Audio

    fun groesseText(bytes: Long): String = when {
        bytes >= 1_000_000 -> "${(bytes / 100_000) / 10.0} MB"
        bytes >= 1_000 -> "${bytes / 1_000} kB"
        else -> "$bytes B"
    }
}
