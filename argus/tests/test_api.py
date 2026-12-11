"""Tests der Schnittstelle und Auswertung mit einer erfundenen Vorhersage (ohne Wetterdienst und Training)."""
import gzip
import json
import os
import tempfile
import time
import threading
import unittest
import urllib.error
import urllib.request
from datetime import date, datetime, timedelta
from http.server import ThreadingHTTPServer
from pathlib import Path

os.environ["HWE_DATA"] = tempfile.mkdtemp(prefix="argus-test-")

from hwe import api, auswertung, pfade  # noqa: E402

pfade.init()
PROJEKT = pfade.projekt("test_synthetisch")
HEUTE = pfade.heute()


def schreibe_vorhersage(tage: int = 3) -> None:
    """Erfundene Vorhersage: jede Zelle eine feste Rate, einige Zellen nachts deutlich hoeher."""
    zellen = [z.split(",")[0] for z in (pfade.statisch() / "zellen_info.csv").read_text().splitlines()[1:]]
    zeilen = ["zelle_id,datum,stunde,rate,fold"]
    daten = [(HEUTE + timedelta(days=i)).isoformat() for i in range(tage)]
    for i, z in enumerate(zellen):
        for d in daten:
            for h in range(24):
                rate = 0.001 * (1 + (i % 7)) * (3 if h >= 20 and i % 5 == 0 else 1)
                zeilen.append(f"{z},{d},{h},{rate:.6f},0")
    pd_ = PROJEKT / "prognose"
    pd_.mkdir(exist_ok=True)
    with gzip.open(pd_ / "prognose_stunden.csv.gz", "wt") as fh:
        fh.write("\n".join(zeilen) + "\n")
    (pd_ / "info.json").write_text(json.dumps({
        "erzeugt": datetime.now().strftime("%Y-%m-%d %H:%M"), "tage": daten, "normalrate_je_zelle_stunde": 0.002,
        "trainiert_bis": "2026-10-23", "wetter_anteil_je_tag": {}, "ferien_bis": "2027-01-31"}))


class AuswertungTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        schreibe_vorhersage()

    def test_durchschnitt(self):
        r = auswertung.auswerten(PROJEKT, HEUTE, HEUTE + timedelta(days=1), 0, 24, "durchschnitt", 12)
        self.assertEqual(len(r["zellen"]), 12)
        erste = r["zellen"][0]
        self.assertTrue(erste["titel"].startswith("1. "))
        self.assertIn("Wahrscheinlichkeit", erste["notiz"])
        self.assertRegex(erste["farbe"], r"^#[0-9A-F]{6}$")
        faktoren = [z["faktor"] for z in r["zellen"]]
        self.assertEqual(faktoren, sorted(faktoren, reverse=True))
        self.assertIn("Testbetrieb", " ".join(r["hinweise"]))

    def test_spitzenstunden(self):
        morgen = HEUTE + timedelta(days=1)
        r = auswertung.auswerten(PROJEKT, morgen, morgen, 18, 24, "spitzen", 8)
        self.assertGreaterEqual(len(r["zellen"]), 1)
        self.assertIn("Uhr", r["zellen"][0]["titel"])
        self.assertIn("Stärkste Stunden", r["zellen"][0]["notiz"])

    def test_spitzen_mit_kachelanzahl(self):
        r = auswertung.auswerten(PROJEKT, HEUTE, HEUTE + timedelta(days=1), 0, 24, "spitzen", 6)
        self.assertEqual(len(r["zellen"]), 6)
        self.assertEqual([z["rang"] for z in r["zellen"]], list(range(1, 7)))
        self.assertIn("Stärkste Stunden", r["zellen"][0]["notiz"])

    def test_durchgehender_zeitraum(self):
        # Von heute 20 Uhr bis morgen 6 Uhr: zehn Stunden, Nachtstunden beider Tage.
        morgen = HEUTE + timedelta(days=1)
        r = auswertung.auswerten(PROJEKT, HEUTE, morgen, 20, 6, "durchschnitt", 3)
        self.assertIn("20 Uhr", r["zeitraum"])
        self.assertIn("6 Uhr", r["zeitraum"])
        with self.assertRaises(ValueError):
            auswertung.auswerten(PROJEKT, HEUTE, HEUTE, 10, 8)

    def test_ringspeicher(self):
        import pandas as pd
        from hwe import prognose
        with tempfile.TemporaryDirectory() as tmp:
            datei = Path(tmp) / "p.csv.gz"
            tage = [(HEUTE - timedelta(days=i)).isoformat() for i in (40, 5, 0)]
            pd.DataFrame({"zelle_id": ["A", "A", "A"], "datum": tage, "stunde": [1, 1, 1], "rate": [0.1, 0.2, 0.3],
                          "fold": [0, 0, 0]}).to_csv(datei, index=False)
            neu = pd.DataFrame({"zelle_id": ["A"], "datum": [HEUTE.isoformat()], "stunde": [1], "rate": [0.9], "fold": [0]})
            out = prognose.mit_vorrat(datei, neu, HEUTE)
            # Vor 40 Tagen faellt heraus, vor 5 Tagen bleibt, heute kommt aus der neuen Rechnung.
            self.assertEqual(out.datum.tolist(), [tage[1], HEUTE.isoformat()])
            self.assertEqual(out.rate.tolist(), [0.2, 0.9])

    def test_fehlender_zeitraum(self):
        with self.assertRaises(LookupError):
            auswertung.auswerten(PROJEKT, HEUTE + timedelta(days=30), HEUTE + timedelta(days=31))

    def test_farbe(self):
        self.assertEqual(auswertung.farbe(1, 1, 2), "#FFE9BF")
        self.assertEqual(auswertung.farbe(2, 1, 2), "#8F1D3A")


class GebietTest(unittest.TestCase):
    """Projektgebiet aus den Faellen: aeusserste Faelle bilden den Rand (Hamburg-Satz hier aus den PK-35-Daten)."""

    def test_gebiet_aus_faellen(self):
        import shutil
        import geopandas as gpd
        import pandas as pd
        from hwe import gebiet
        st = pfade.statisch()
        h = gebiet.hamburg()
        h.mkdir(exist_ok=True)
        try:
            for f in ["raster_500m.gpkg", *gebiet.TABELLEN]:
                shutil.copy(st / f, h / f)
            gpd.read_file(st / "pk35.geojson").to_file(h / "gebiet.geojson", driver="GeoJSON")
            self.assertTrue(gebiet.hamburg_vorhanden())
            alle = pd.read_csv(st / "zellen_info.csv")
            info = alle[alle.flaeche_anteil >= 0.99].sort_values(["x0", "y0"])
            mitte = lambda r: (r.x0 + 250, r.y0 + 250)  # noqa: E731
            ecken = [mitte(info.iloc[i]) for i in (0, 40, 80)]
            punkte = gpd.GeoSeries(gpd.points_from_xy([e[0] for e in ecken], [e[1] for e in ecken]), crs=25832)
            with tempfile.TemporaryDirectory() as tmp:
                projekt = Path(tmp)
                ergebnis = gebiet.festlegen(projekt, punkte, log=lambda _: None)
                self.assertEqual(gebiet.ordner(projekt), projekt / "gebiet")
                kacheln = pd.read_csv(projekt / "gebiet" / "zellen_info.csv")
                # Alle drei Fallkacheln gehoeren dazu, aber nicht das ganze Revier.
                for e in ecken:
                    self.assertIn(f"Z500_{int(e[0] - 250)}_{int(e[1] - 250)}", set(kacheln.zelle_id))
                self.assertLess(ergebnis["kacheln"], len(alle))
                self.assertEqual(len(kacheln), ergebnis["kacheln"])
                with self.assertRaises(ValueError):
                    gebiet.festlegen(projekt, punkte.iloc[:2], log=lambda _: None)
        finally:
            shutil.rmtree(h, ignore_errors=True)


class SchnittstelleTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        schreibe_vorhersage()
        cls.server = ThreadingHTTPServer(("127.0.0.1", 0), api.Handler)
        cls.basis = f"http://127.0.0.1:{cls.server.server_address[1]}"
        threading.Thread(target=cls.server.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()

    def abruf(self, pfad, methode="GET", daten=None):
        body = json.dumps(daten).encode() if daten is not None else None
        req = urllib.request.Request(self.basis + pfad, data=body, method=methode, headers={"Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req) as r:
                return r.status, json.loads(r.read())
        except urllib.error.HTTPError as e:
            return e.code, json.loads(e.read())

    def test_falsche_datei_wird_erklaert(self):
        req = urllib.request.Request(self.basis + "/projekte/test_synthetisch/training?ziel=neu", data=b"Name;Ort\nA;B\n",
                                     method="POST", headers={"Content-Type": "text/csv"})
        with self.assertRaises(urllib.error.HTTPError) as fehler:
            urllib.request.urlopen(req)
        self.assertEqual(fehler.exception.code, 422)
        d = json.loads(fehler.exception.read())
        self.assertIn("Es fehlen Spalten", d["fehler"])
        self.assertTrue(d["fehlerliste"])

    def test_status(self):
        code, d = self.abruf("/status")
        self.assertEqual(code, 200)
        namen = [p["name"] for p in d["projekte"]]
        self.assertIn("test_synthetisch", namen)
        p = next(p for p in d["projekte"] if p["name"] == "test_synthetisch")
        self.assertIsNotNone(p["modell"])

    def test_auswertung(self):
        code, d = self.abruf(f"/projekte/test_synthetisch/auswertung?von={HEUTE}&bis={HEUTE}&anzahl=5")
        self.assertEqual(code, 200)
        self.assertEqual(len(d["zellen"]), 5)

    def test_zeitraum_ausserhalb_der_vorhersage(self):
        weit = HEUTE + timedelta(days=12)
        code, d = self.abruf(f"/projekte/test_synthetisch/auswertung?von={weit}&bis={weit}")
        self.assertEqual(code, 409)
        self.assertFalse(d["rechnet"])
        self.assertIn("reicht bis", d["fehler"])
        alt = HEUTE - timedelta(days=3)
        code, d = self.abruf(f"/projekte/test_synthetisch/auswertung?von={alt}&bis={alt}")
        self.assertEqual((code, d["rechnet"]), (409, False))
        sehr_alt = HEUTE - timedelta(days=40)
        code, d = self.abruf(f"/projekte/test_synthetisch/auswertung?von={sehr_alt}&bis={sehr_alt}")
        self.assertEqual(code, 409)
        self.assertIn("zurück", d["fehler"])
        # Teilweise vergangen: nur die verbleibenden Tage zaehlen.
        code, d = self.abruf(f"/projekte/test_synthetisch/auswertung?von={alt}&bis={HEUTE}&anzahl=3")
        self.assertEqual(code, 200)

    def test_vorhersage_starten_meldet_auftrag(self):
        # Frueher „Interner Fehler: status“: Ein frisch gestarteter Auftrag kam ohne Status zurueck.
        from unittest import mock
        with mock.patch.object(api.job, "starte", lambda b, a, art="": {"id": "1", "projekt": "test_synthetisch",
                                                                       "beschreibung": b, "art": art, "start": "x"}):
            code, d = self.abruf("/projekte/test_synthetisch/vorhersage", "POST", {})
        self.assertEqual(code, 200)
        self.assertEqual((d["status"], d["art"]), ("laeuft", "vorhersage"))

    def test_unbekanntes_projekt(self):
        code, d = self.abruf("/projekte/gibtsnicht")
        self.assertEqual(code, 404)
        self.assertIn("fehler", d)

    def test_projekt_anlegen_umbenennen_loeschen(self):
        code, d = self.abruf("/projekte", "POST", {"name": "probe", "beschreibung": "Test"})
        self.assertEqual(code, 200)
        code, d = self.abruf("/projekte/probe/umbenennen", "POST", {"name": "probe2"})
        self.assertEqual((code, d["name"]), (200, "probe2"))
        code, _ = self.abruf("/projekte/probe2", "DELETE")
        self.assertEqual(code, 200)

    def test_detail(self):
        code, d = self.abruf("/projekte/test_synthetisch")
        self.assertEqual(code, 200)
        self.assertTrue(d["wichtigkeit"])
        self.assertIn("standard", d)


if __name__ == "__main__":
    unittest.main()


class VeraltetTest(unittest.TestCase):
    def test_neue_faelle_machen_vorhersage_veraltet(self):
        """Neue Falldaten (Aufbereitung nach der Vorhersage) loesen eine neue Vorhersage aus, auch ohne neues Modell."""
        pr = Path(tempfile.mkdtemp(prefix="argus-veraltet-"))
        for d in ("modell", "prognose", "faelle"):
            (pr / d).mkdir()
        heute = pfade.heute()
        (pr / "modell" / "modell_info.json").write_text(json.dumps({"erstellt": "2026-01-01 08:00"}))
        (pr / "prognose" / "info.json").write_text(json.dumps({"erzeugt": heute.isoformat() + " 12:00"}))
        self.assertFalse(api._prognose_veraltet(pr))
        aufb = pr / "faelle" / "aufbereitung.json"
        aufb.write_text("{}")
        frueh = datetime(heute.year, heute.month, heute.day, 6).timestamp()
        os.utime(aufb, (frueh, frueh))
        self.assertFalse(api._prognose_veraltet(pr))
        spaet = datetime(heute.year, heute.month, heute.day, 18).timestamp()
        os.utime(aufb, (spaet, spaet))
        self.assertTrue(api._prognose_veraltet(pr))

    def test_planer_wartet_nur_ohne_neuen_stand(self):
        """Nach einem Versuch wartet der Planer, ausser ein neues Modell kam seitdem dazu."""
        pr = Path(tempfile.mkdtemp(prefix="argus-planer-"))
        (pr / "modell").mkdir()
        (pr / "modell" / "modell_info.json").write_text(json.dumps({"erstellt": "2026-01-01 08:00"}))
        api._letzter_versuch["X"] = (time.time(), api._eingangsstand(pr))
        self.assertFalse(api._planer_darf("X", pr))
        (pr / "modell" / "modell_info.json").write_text(json.dumps({"erstellt": "2026-01-01 09:00"}))
        self.assertTrue(api._planer_darf("X", pr))
        del api._letzter_versuch["X"]
