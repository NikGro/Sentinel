"""Merkmale je Zelle x Stunde: Kalender, Wetter, Mond, feste Raummerkmale, OePNV, Verlauf (Near-Repeat/Hotspot) und Ziel.

Verlaufsmerkmale: Faelle, die der Polizei BEKANNT waren (Ende des Zeitraums, nicht der unbekannte Tatzeitpunkt),
strikt vor der Stunde; Fenster 7/28/90/365 Tage fuer Zelle, 8 Nachbarzellen (bis 90 Tage) und Revier-Niveau (90/365 Tage).
Faelle mit nur-bis-Zeit und aeltere Faelle zaehlen hier mit, weil ihr Bekanntwerden gesichert ist.
Mondlicht: Mondhoehe, Beleuchtungsgrad, "Nachthelligkeit" = Mond ueber Horizont x Beleuchtung x (1 - Bewoelkung), nur nachts.
"""
from datetime import date, timedelta
from pathlib import Path

import ephem
import geopandas as gpd
import numpy as np
import pandas as pd
from scipy import sparse

from . import gebiet, kalender, pfade, wetter

H0 = pd.Timestamp("2016-01-01", tz="UTC")
TZ = "Europe/Berlin"
FENSTER = {"7d": 168, "28d": 672, "90d": 2160, "365d": 8760}
LAT, LON = "53.68", "10.10"  # Mitte PK 35 (fuer Mond)
KAL_SPALTEN = ["stunde", "wochentag", "monat", "ist_feiertag", "ist_brueckentag", "ist_schulferien", "sonnenhoehe", "phase",
               "ist_dunkel", "tageslicht_min", "mondphase", "mond_hoehe", "mond_beleuchtet", "nachthelligkeit",
               "temperatur_c", "niederschlag_mm", "bewoelkung_prozent", "sonnenschein_min", "wind_kmh", "luftfeuchte_prozent"]


def stunden_index(ts_utc):
    return ((ts_utc - H0) / pd.Timedelta(hours=1)).astype(int)


def lokal_idx(s) -> int:
    """Absoluter Stundenindex (ab H0) fuer eine lokale Zeit."""
    t = pd.Timestamp(s)
    t = t.tz_localize(TZ, ambiguous=True, nonexistent="shift_forward") if t.tzinfo is None else t
    return int((t.tz_convert("UTC") - H0) / pd.Timedelta(hours=1))


def mond(t_utc):
    o = ephem.Observer()
    o.lat, o.lon, o.pressure = LAT, LON, 0
    hoehe, beleucht = [], []
    for t in t_utc:
        o.date = t.strftime("%Y/%m/%d %H:%M:%S")
        m = ephem.Moon(o)
        hoehe.append(np.degrees(float(m.alt)))
        beleucht.append(m.phase)
    return np.array(hoehe, np.float32), np.array(beleucht, np.float32)


class Merkmale:
    def __init__(self, projekt: Path, bis_datum: date):
        """bis_datum: letzter Kalendertag, der in der Tabelle vorkommen soll (einschliesslich)."""
        st = pfade.statisch()
        geb = gebiet.ordner(projekt)  # Raster und feste Merkmale des Projektgebiets
        self.projekt = projekt
        raster = gpd.read_file(geb / "raster_500m.gpkg")[["zelle_id", "x0", "y0", "flaeche_anteil"]]
        self.raster = raster
        self.nc = len(raster)
        zid = {z: i for i, z in enumerate(raster.zelle_id)}
        self.zid = zid

        # ---- Kalender + Wetter + Mond
        kal = kalender.kalender_stunden(date(2017, 1, 1), bis_datum, st / "ferien_hamburg.csv")
        w = wetter.lade_verlauf()
        kal["_k"] = pd.to_datetime(kal.zeitpunkt, utc=True)
        w["_k"] = w.zeitpunkt.dt.tz_convert("UTC")
        kw = kal.merge(w.drop(columns=["zeitpunkt"]), on="_k", how="left")
        kw.loc[(kw.sonnenhoehe < -0.833) & kw.sonnenschein_min.isna(), "sonnenschein_min"] = 0.0
        self.t_utc = kw._k.reset_index(drop=True)
        kw["phase"] = kw.phase.map({"tag": 0, "daemmerung": 1, "dunkel": 2})
        for c in ("ist_feiertag", "ist_brueckentag", "ist_schulferien", "ist_dunkel"):
            kw[c] = kw[c].astype(int)
        kw["mond_hoehe"], kw["mond_beleuchtet"] = mond(self.t_utc)
        hell = np.clip(np.sin(np.radians(kw.mond_hoehe)), 0, None) * kw.mond_beleuchtet / 100.0
        kw["nachthelligkeit"] = np.where(kw.ist_dunkel == 1, hell * (1 - kw.bewoelkung_prozent / 100.0), 0.0)
        self.kw = kw.reset_index(drop=True)
        self.ti = stunden_index(self.t_utc).values
        self.nk = len(kw)
        self.KAL = kw[KAL_SPALTEN].values.astype(np.float32)
        self.tagtyp = np.where((kw.ist_feiertag == 1) | (kw.wochentag == 6), 2, np.where(kw.wochentag == 5, 1, 0))
        self.datum = kw.datum.astype(str).str.slice(0, 10).values
        self.wetter_bis = w.dropna(subset=["temperatur_c"]).zeitpunkt.max()

        # ---- Faelle: Ziel und Verlauf
        fd = projekt / "faelle"
        self.Y = np.zeros((self.nc, self.nk), dtype=np.float32)
        self.daten_bis_idx = self.ti[0]  # Stundenindex, bis zu dem Faelle bekannt sind (exklusiv)
        self.n_faelle = 0
        T = self.ti[-1] + 3 * 24 + 2 - 0
        P = np.zeros((self.nc, T + 1), np.float32)
        if not ((fd / "faelle_stunde.csv").exists() and (fd / "faelle_zuordnung.csv").exists()) and (fd / "faelle_roh.csv").exists():
            from . import faelle as _faelle  # Faelle sind noch nicht aufbereitet -> jetzt nachholen
            _faelle.aufbereite(projekt)
        if (fd / "faelle_stunde.csv").exists() and (fd / "faelle_zuordnung.csv").exists():
            fs = pd.read_csv(fd / "faelle_stunde.csv")
            fi = fs.zelle_id.map(zid).values
            ft = stunden_index(pd.to_datetime(fs.zeitpunkt, utc=True)).values - self.ti[0]
            ok = (ft >= 0) & (ft < self.nk) & ~pd.isna(fi)
            np.add.at(self.Y, (fi[ok].astype(int), ft[ok]), fs.gewicht.values[ok].astype(np.float32))
            fz = pd.read_csv(fd / "faelle_zuordnung.csv")
            fz = fz[fz.im_gebiet.astype(str).str.lower().eq("true") & fz.zelle_id.notna() & fz.bekannt_ab.notna()]
            bk = pd.to_datetime(fz.bekannt_ab).dt.tz_localize(TZ, ambiguous=True, nonexistent="shift_forward").dt.tz_convert("UTC").dt.floor("h")
            bi = stunden_index(bk).values
            m_ = (bi >= 0) & (bi < T)
            E = np.zeros((self.nc, T), np.float32)
            np.add.at(E, (fz.zelle_id.map(zid).values[m_].astype(int), bi[m_]), 1.0)
            P[:, 1:] = np.cumsum(E, axis=1, dtype=np.float32)
            del E
            self.n_faelle = len(fz)
            if len(bk):
                letzter = bk.max().tz_convert(TZ)
                self.daten_bis_idx = lokal_idx((letzter.normalize() + pd.Timedelta(days=1)).tz_localize(None))
        self.P = P
        xy = {(x, y): i for i, (x, y) in enumerate(zip(raster.x0, raster.y0))}
        r_, c_ = [], []
        for i, (x, y) in enumerate(zip(raster.x0, raster.y0)):
            for dx in (-500, 0, 500):
                for dy in (-500, 0, 500):
                    if (dx or dy) and (x + dx, y + dy) in xy:
                        r_.append(i); c_.append(xy[(x + dx, y + dy)])
        A = sparse.csr_matrix((np.ones(len(r_), np.float32), (r_, c_)), shape=(self.nc, self.nc))
        self.PN = (A @ P).astype(np.float32)
        self.PR = P.sum(axis=0)

        # ---- feste Merkmale
        s = raster[["zelle_id", "flaeche_anteil"]].copy()
        z = pd.read_csv(geb / "zensus_500m.csv").drop(columns=["x0", "y0", "flaeche_anteil"])
        for f in (z, pd.read_csv(geb / "zensus_demo_500m.csv"), pd.read_csv(geb / "brw_500m.csv"), pd.read_csv(geb / "osm_500m.csv"),
                  pd.read_csv(geb / "osm_umfeld_500m.csv"), pd.read_csv(geb / "oepnv_statisch_500m.csv")):
            s = s.merge(f, on="zelle_id", how="left")
        assert (s.zelle_id.values == raster.zelle_id.values).all()
        self.stat_cols = [c for c in s.columns if c != "zelle_id"]
        self.S = s[self.stat_cols].values.astype(np.float32)
        ov = pd.read_csv(geb / "oepnv_stunde_500m.csv")
        ov["tt"] = ov.tagtyp.map({"werktag": 0, "samstag": 1, "sonntag": 2})
        self.OV = np.zeros((self.nc, 3, 24, 2), np.float32)
        oz = ov.zelle_id.map(zid).values
        self.OV[oz, ov.tt.values, ov.stunde.values, 0] = ov.abf_bahn.values
        self.OV[oz, ov.tt.values, ov.stunde.values, 1] = ov.abf_bus.values

    # ------------------------------------------------------------------
    def idx(self, lokal) -> int:
        """Spaltenindex (0..nk) einer lokalen Zeit."""
        return min(max(lokal_idx(lokal) - self.ti[0], 0), self.nk)

    def tabelle(self, ci, hk, mit_ziel=True) -> pd.DataFrame:
        df = pd.DataFrame(self.KAL[hk], columns=KAL_SPALTEN)
        df = pd.concat([df, pd.DataFrame(self.S[ci], columns=self.stat_cols)], axis=1)
        df["abf_bahn"] = self.OV[ci, self.tagtyp[hk], self.kw.stunde.values[hk], 0]
        df["abf_bus"] = self.OV[ci, self.tagtyp[hk], self.kw.stunde.values[hk], 1]
        t_abs = self.ti[hk]
        for name, w in FENSTER.items():
            lo = np.maximum(t_abs - w, 0)
            df[f"fall_zelle_{name}"] = self.P[ci, t_abs] - self.P[ci, lo]
            if name in ("7d", "28d", "90d"):
                df[f"fall_nachbar_{name}"] = self.PN[ci, t_abs] - self.PN[ci, lo]
        for name in ("90d", "365d"):
            lo = np.maximum(t_abs - FENSTER[name], 0)
            df[f"fall_revier_{name}"] = self.PR[t_abs] - self.PR[lo]
        df["zelle_idx"] = ci.astype(np.int16)
        df["zeitpunkt_utc"] = self.t_utc.values[hk]
        df["datum"] = self.datum[hk]
        df["y"] = self.Y[ci, hk] if mit_ziel else np.float32(0)
        return df

    def training(self, null_rate=0.05, seed=7, bis_idx=None) -> pd.DataFrame:
        """Zeilen mit Fall + Stichprobe der Nullzeilen (Gewicht 1/null_rate, damit die Summe stimmt), nur bis zum Datenende."""
        bis_idx = self.daten_bis_idx - self.ti[0] if bis_idx is None else bis_idx
        bis_idx = int(min(max(bis_idx, 0), self.nk))
        rng = np.random.default_rng(seed)
        keep = np.zeros((self.nc, self.nk), bool)
        keep[:, :bis_idx] = (self.Y[:, :bis_idx] > 0) | (rng.random((self.nc, bis_idx)) < null_rate)
        ci, hk = np.nonzero(keep)
        df = self.tabelle(ci, hk)
        df["gewicht_stichprobe"] = np.where(df.y > 0, 1.0, 1.0 / null_rate).astype(np.float32)
        return df

    def voll(self, lo: int, hi: int, mit_ziel=True) -> pd.DataFrame:
        """Alle Zellen x alle Stunden [lo, hi) (Spaltenindizes)."""
        hk = np.tile(np.arange(lo, hi), self.nc)
        ci = np.repeat(np.arange(self.nc), hi - lo)
        d = self.tabelle(ci, hk, mit_ziel)
        d["gewicht_stichprobe"] = np.float32(1.0)
        return d

    def normalrate(self) -> float:
        """Erwartete Faelle je Zelle und Stunde im Mittel der letzten 365 Tage vor dem Datenende."""
        e = int(self.daten_bis_idx - self.ti[0])
        lo = max(e - 8760, 0)
        return float(self.Y[:, lo:e].sum() / (self.nc * max(e - lo, 1)))
