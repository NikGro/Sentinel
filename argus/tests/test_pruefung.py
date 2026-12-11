"""Tests der Datenpruefung beim Import (erfundene Faelle)."""
import unittest
from datetime import date

from hwe import pruefung

KOPF = "Strasse;Hausnummer;HausnummerErw;Plz;Breitengrad;Längengrad;Datum;BisDatum;Uhrzeit;BisUhrzeit"
HEUTE = date(2026, 12, 11)


def datei(*zeilen, kopf=KOPF) -> bytes:
    return ("\n".join([kopf, *zeilen]) + "\n").encode()


def fall(tag: str, strasse="Musterweg", nr="1", von="10:00", bis_tag="", bis="", lat="53.60", lon="10.05") -> str:
    return f"{strasse};{nr};;22000;{lat};{lon};{tag};{bis_tag};{von};{bis}"


class PruefungTest(unittest.TestCase):
    def test_fehlende_spalten_erklaert(self):
        e = pruefung.pruefe(datei("x;y", kopf="Name;Ort"), None, HEUTE)
        self.assertTrue(e.fehler)
        self.assertIn("Es fehlen Spalten", e.fehler[0])
        self.assertIn("Gefunden wurden: Name, Ort", e.fehler[0])

    def test_trennzeichen(self):
        e = pruefung.pruefe(b"Strasse|Hausnummer\nA|1\n", None, HEUTE)
        self.assertIn("Trennzeichen", e.fehler[0])

    def test_leer(self):
        self.assertIn("leer", pruefung.pruefe(b"", None, HEUTE).fehler[0])
        self.assertIn("keine Fälle", pruefung.pruefe(datei(), None, HEUTE).fehler[0])

    def test_andere_schreibweisen_und_formate(self):
        kopf = "strasse;HAUSNR;Postleitzahl;Lat;Lon;VonDatum;DatumBis;Uhrzeit;BisUhrzeit"
        e = pruefung.pruefe(datei("Musterweg;1;22000;53,60;10,05;2026-12-01;;9.30 Uhr;", kopf=kopf), None, HEUTE)
        self.assertFalse(e.fehler)
        r = e.daten.iloc[0]
        self.assertEqual((r.Datum, r.Uhrzeit, r.Breitengrad), ("01.12.2026", "09:30", "53.60"))
        self.assertTrue(any("Spalten zugeordnet" in h for h in e.hinweise))

    def test_ungueltige_uhrzeit_wird_leer(self):
        e = pruefung.pruefe(datei(fall("01.12.2026", von="abends")), None, HEUTE)
        self.assertFalse(e.fehler)
        self.assertTrue(any("keine lesbare Uhrzeit" in h for h in e.hinweise))
        self.assertTrue(e.daten.Uhrzeit.isna().all())

    def test_ende_vor_beginn_und_ausserhalb(self):
        e = pruefung.pruefe(datei(fall("05.12.2026", von="18:00", bis_tag="05.12.2026", bis="08:00"),
                                  fall("06.12.2026", lat="10.05", lon="53.60")), None, HEUTE)
        text = " ".join(e.hinweise)
        self.assertIn("Ende vor dem Beginn", text)
        self.assertIn("außerhalb Hamburgs", text)
        self.assertIn("vertauscht", text)

    def test_doppelte_in_anderer_schreibweise(self):
        alt = pruefung.lies(datei(fall("01.12.2026", strasse="Musterstraße", von="10:00")))
        neu = datei(fall("1.12.2026", strasse="musterstr. ", von="10:00:00", lat="53,60"), fall("02.12.2026"))
        e = pruefung.pruefe(neu, alt, HEUTE)
        self.assertEqual(e.statistik["doppelt"], 1)
        self.assertEqual(len(e.daten), 2)

    def test_ende_nachgetragen(self):
        alt = pruefung.lies(datei(fall("01.12.2026")))
        e = pruefung.pruefe(datei(fall("01.12.2026", bis_tag="01.12.2026", bis="12:00")), alt, HEUTE)
        self.assertEqual(e.statistik["nachgetragen"], 1)
        self.assertEqual(len(e.daten), 1)
        self.assertEqual(e.daten.iloc[0].BisUhrzeit, "12:00")

    def test_aktenzeichen(self):
        kopf = KOPF + ";Aktenzeichen"
        alt = pruefung.lies(datei(fall("01.12.2026", von="10:00") + ";A-1", kopf=kopf))
        e = pruefung.pruefe(datei(fall("01.12.2026", von="11:30") + ";A-1", kopf=kopf), alt, HEUTE)
        self.assertEqual(e.statistik["aktenzeichen"], 1)
        self.assertEqual(len(e.daten), 1)
        self.assertEqual(e.daten.iloc[0].Uhrzeit, "11:30")

    def test_luecke_zum_bestand(self):
        alt = pruefung.lies(datei(fall("01.09.2026")))
        e = pruefung.pruefe(datei(fall("01.12.2026")), alt, HEUTE)
        self.assertEqual(e.statistik["abstand_tage"], 91)
        self.assertTrue(any(h.startswith("Lücke") for h in e.hinweise))

    def test_luecke_im_bestand(self):
        tage = [f"{d:02d}.03.2026" for d in range(1, 29)] + [f"{d:02d}.07.2026" for d in range(1, 29)]
        e = pruefung.pruefe(datei(*[fall(t, nr=str(i)) for i, t in enumerate(tage)]), None, HEUTE)
        self.assertTrue(any("Zeiträume ohne einen einzigen Fall" in h and "28.03.2026" in h for h in e.hinweise))

    def test_ueberschneidung_ohne_hinweis(self):
        alt = pruefung.lies(datei(fall("01.12.2026"), fall("05.12.2026")))
        e = pruefung.pruefe(datei(fall("05.12.2026"), fall("08.12.2026")), alt, HEUTE)
        self.assertFalse(any("Lücke" in h for h in e.hinweise))
        self.assertEqual(len(e.daten), 3)

    def test_import_speichert_pruefung(self):
        import json
        import tempfile
        from pathlib import Path
        from hwe import faelle
        pr = Path(tempfile.mkdtemp(prefix="argus-import-"))
        faelle.importiere(pr, datei(fall("01.09.2026")), "ersetzen", log=lambda s: None)
        meldungen = []
        stat = faelle.importiere(pr, datei(fall("01.12.2026"), fall("01.12.2026", von="abends")), "anhaengen", log=meldungen.append)
        self.assertEqual(stat["zeilen_jetzt"], 3)
        gespeichert = json.loads((pr / "faelle" / "import_pruefung.json").read_text())
        self.assertEqual(gespeichert["zeilenNeu"], 2)
        self.assertTrue(any(h.startswith("Lücke") for h in gespeichert["hinweise"]))
        self.assertTrue(all(m.startswith("Hinweis: ") for m in meldungen))
        with self.assertRaises(ValueError):
            faelle.importiere(pr, datei("x", kopf="Name"), "anhaengen", log=lambda s: None)


if __name__ == "__main__":
    unittest.main()
