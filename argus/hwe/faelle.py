"""Falldaten: Import, fehlende Koordinaten nachtragen (Nominatim/OSM), Zeitfenster -> Gewicht je Zelle und Stunde.

Regeln (nichts wird angenommen, nur das tatsaechlich Bekannte wird genutzt):
  Von+Bis mit Uhrzeit            -> Zeitfenster [von, bis]
  Datum ohne Uhrzeit             -> ganzer Tag (00:00 bis 24:00) als bekanntes Fenster
  Nur Von (Datum+Uhrzeit)        -> Zeitpunkt; ganzes Gewicht in der Stunde von "von"
  Nur Bis (kein Von-Datum)       -> NICHT im Stundentraining (Beginn unbekannt), nur gezaehlt;
                                    fuer die Verlaufsmerkmale zaehlt ihr Bekanntwerden mit
  Bis nur als Datum              -> bis Tagesende
Jeder Fall hat Gesamtgewicht 1, verteilt proportional zu den Minuten je Stunde. Keine Obergrenze fuer die Dauer.
Duplikate (identische Zeilen) werden entfernt. Faelle ausserhalb des Gebiets oder vor Kalenderbeginn werden ausgeschlossen.
"""
import io
import json
import time
import urllib.parse
import urllib.request
from pathlib import Path

import geopandas as gpd
import numpy as np
import pandas as pd

from . import gebiet, pfade, pruefung

TZ = "Europe/Berlin"
PFLICHT = ["Strasse", "Hausnummer", "Plz", "Breitengrad", "Längengrad", "Datum", "BisDatum", "Uhrzeit", "BisUhrzeit"]
BEGINN = "2017-01-01"


# ---------------------------------------------------------------- Import
def lese_csv(quelle) -> pd.DataFrame:
    roh = quelle if isinstance(quelle, (bytes, bytearray)) else Path(quelle).read_bytes()
    try:
        text = roh.decode("utf-8-sig")
    except UnicodeDecodeError:
        text = roh.decode("latin-1")
    kopf = text.splitlines()[0]
    sep = ";" if kopf.count(";") >= kopf.count(",") else ","
    df = pd.read_csv(io.StringIO(text), sep=sep, dtype=str)
    df.columns = [c.strip() for c in df.columns]
    return df


def pruefe(df: pd.DataFrame) -> list[str]:
    return [c for c in PFLICHT if c not in df.columns]


def importiere(projekt: Path, quelle, modus: str = "anhaengen", log=print) -> dict:
    """modus: 'anhaengen' (neue Zeilen dazu, Doppelte entfallen) oder 'ersetzen'. Prueft die Datei vorher
    (pruefung.py): grobe Fehler brechen mit Erklaerung ab, alles andere wird als Hinweis gemeldet."""
    roh = bytes(quelle) if isinstance(quelle, (bytes, bytearray)) else Path(quelle).read_bytes()
    ziel = projekt / "faelle" / "faelle_roh.csv"
    ziel.parent.mkdir(parents=True, exist_ok=True)
    alt = lese_csv(ziel) if (ziel.exists() and modus == "anhaengen") else None
    e = pruefung.pruefe(roh, alt, pfade.heute())
    if e.fehler:
        raise ValueError("Die Datei kann so nicht übernommen werden: " + " ".join(e.fehler))
    for h in e.hinweise:
        log("Hinweis: " + h)
    n_alt = 0 if alt is None else len(alt)
    alles = e.daten
    alles.to_csv(ziel, sep=";", index=False, encoding="utf-8")
    # Ergebnis der Pruefung fuer die Projektansicht (App, Web): bleibt bis zum naechsten Import stehen.
    (ziel.parent / "import_pruefung.json").write_text(json.dumps({
        "zeit": time.strftime("%Y-%m-%d %H:%M"), "zeilenNeu": e.statistik["zeilen_neu"], "netto": len(alles) - n_alt,
        "doppelt": e.statistik["doppelt"] + e.statistik["aktenzeichen"] + e.statistik["nachgetragen"],
        "hinweise": e.hinweise}, ensure_ascii=False, indent=1))
    return {"zeilen_neu_gelesen": e.statistik["zeilen_neu"], "zeilen_vorher": n_alt, "zeilen_jetzt": len(alles),
            "netto_aenderung": len(alles) - n_alt, "doppelt": e.statistik["doppelt"],
            "aktenzeichen": e.statistik["aktenzeichen"], "nachgetragen": e.statistik["nachgetragen"],
            "hinweise": len(e.hinweise)}


# ---------------------------------------------------------------- Geokodierung
def _frage(params, cache):
    key = json.dumps(params, sort_keys=True)
    if key in cache:
        return cache[key]
    u = "https://nominatim.openstreetmap.org/search?" + urllib.parse.urlencode({**params, "format": "json", "limit": 1})
    r = urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "argus-predict/0.1 (private test)"}), timeout=30)
    cache[key] = json.loads(r.read())
    time.sleep(1.1)  # Nutzungsregeln: max. 1 Anfrage/s
    return cache[key]


def geokodiere(df: pd.DataFrame, cache_datei: Path) -> pd.DataFrame:
    """Traegt fehlende Koordinaten per Nominatim (OpenStreetMap) nach. Keine Vermutung: Nichts gefunden -> bleibt leer."""
    cache = json.loads(cache_datei.read_text()) if cache_datei.exists() else {}
    df = df.copy()
    for c in ("Breitengrad", "Längengrad"):
        df[c] = df[c].astype("string").str.replace(",", ".", regex=False)
    df["koord_quelle"] = np.where(df.Breitengrad.notna(), "gegeben", "")
    for i in df.index[df.Breitengrad.isna()]:
        r = df.loc[i]
        hn = ((r.Hausnummer if isinstance(r.Hausnummer, str) else "") +
              (r.get("HausnummerErw") if isinstance(r.get("HausnummerErw"), str) else "")).strip()
        versuche = []
        stadt = {"postalcode": r.Plz, "city": "Hamburg", "country": "Germany"}
        if hn:
            versuche.append(("haus", {"street": f"{hn} {r.Strasse}", **stadt}))
        versuche += [("strasse", {"street": r.Strasse, **stadt}), ("strasse", {"street": r.Strasse, "city": "Hamburg", "country": "Germany"})]
        for genau, params in versuche:
            try:
                res = _frage(params, cache)
            except Exception:
                res = []
            if res:
                df.loc[i, "Breitengrad"], df.loc[i, "Längengrad"] = res[0]["lat"], res[0]["lon"]
                df.loc[i, "koord_quelle"] = f"nominatim_{genau}"
                break
    cache_datei.write_text(json.dumps(cache))
    return df


# ---------------------------------------------------------------- Zeitfenster
def zeitfenster(d: pd.DataFrame) -> pd.DataFrame:
    vd = pd.to_datetime(d.Datum, format="%d.%m.%Y", errors="coerce")
    bd = pd.to_datetime(d.BisDatum, format="%d.%m.%Y", errors="coerce")
    vz = pd.to_timedelta(d.Uhrzeit.fillna("").map(lambda x: x + ":00" if x else None))
    bz = pd.to_timedelta(d.BisUhrzeit.fillna("").map(lambda x: x + ":00" if x else None))
    start = vd + vz.fillna(pd.Timedelta(0))
    hat_von, hat_vzeit, hat_bis, hat_bzeit = vd.notna(), vz.notna(), bd.notna(), bz.notna()
    ende = pd.Series(pd.to_datetime(np.where(hat_bis & hat_bzeit, bd + bz.fillna(pd.Timedelta(0)), pd.NaT)), index=d.index)
    ende = ende.where(~(hat_bis & ~hat_bzeit), bd + pd.Timedelta(days=1))
    punkt = hat_von & hat_vzeit & ~hat_bis
    ende = ende.where(~punkt, start)
    ganzer_tag = hat_von & ~hat_vzeit & ~hat_bis
    ende = ende.where(~ganzer_tag, vd + pd.Timedelta(days=1))
    gruppe = pd.Series("", index=d.index)
    gruppe[hat_von & hat_vzeit & hat_bis & hat_bzeit] = "von_bis_komplett"
    gruppe[punkt] = "nur_von_zeitpunkt"
    gruppe[hat_von & ~hat_vzeit] = "datum_ohne_uhrzeit"
    gruppe[hat_von & hat_vzeit & hat_bis & ~hat_bzeit] = "bis_nur_datum"
    gruppe[~hat_von] = "nur_bis_ausgeschlossen"
    out = d[[]].copy()
    out["gruppe"], out["start"], out["ende"] = gruppe, start.where(hat_von), ende.where(hat_von)
    bekannt = (bd + bz.fillna(pd.Timedelta(days=1))).where(hat_bis, out["ende"])
    out["bekannt_ab"] = bekannt
    return out


def verteile(start, ende):
    """Gewicht 1 proportional zu den Minuten auf die Stunden zwischen start und ende (lokale Zeit)."""
    s = pd.Timestamp(start).tz_localize(TZ, ambiguous=True, nonexistent="shift_forward").tz_convert("UTC")
    e = pd.Timestamp(ende).tz_localize(TZ, ambiguous=True, nonexistent="shift_forward").tz_convert("UTC")
    if e <= s:
        return {s.floor("h"): 1.0}
    h, res, gesamt = s.floor("h"), {}, (e - s).total_seconds()
    while h < e:
        o = (min(e, h + pd.Timedelta(hours=1)) - max(s, h)).total_seconds()
        if o > 0:
            res[h] = o / gesamt
        h += pd.Timedelta(hours=1)
    return res


def aufbereite(projekt: Path, geokodieren: bool = True, gebiet_neu: bool = False, log=print) -> dict:
    """faelle_roh.csv -> (Geokodierung) -> faelle_zuordnung.csv + faelle_stunde.csv. Liefert eine Statistik.

    gebiet_neu: Das Projektgebiet aus diesen Faellen neu festlegen (beim Neu-Trainieren, sobald der Hamburg-Satz
    vorliegt): Die aeussersten Faelle bilden den Rand.
    """
    fd = projekt / "faelle"
    roh = lese_csv(fd / "faelle_roh.csv")
    n0 = len(roh)
    d = roh.drop_duplicates().reset_index(drop=True)
    if geokodieren:
        d = geokodiere(d, fd / "geokodierung_cache.json")
    else:
        d["koord_quelle"] = np.where(d.Breitengrad.notna(), "gegeben", "")
    d = d.copy()
    z = zeitfenster(d)
    d = pd.concat([d, z], axis=1)
    d["fall_id"] = np.arange(len(d))

    ok = d.Breitengrad.notna() & d.Längengrad.notna()
    pts = gpd.GeoDataFrame(d[ok], geometry=gpd.points_from_xy(d.Längengrad[ok].astype(float), d.Breitengrad[ok].astype(float)), crs=4326).to_crs(25832)
    if gebiet_neu and gebiet.hamburg_vorhanden():
        gebiet.festlegen(projekt, pts.geometry, log)
    geb = gebiet.ordner(projekt)
    poly = gebiet.grenze(geb).geometry.union_all()
    raster = gpd.read_file(geb / "raster_500m.gpkg").to_crs(25832)[["zelle_id", "geometry"]]
    pts["im_gebiet"] = pts.within(poly)
    pts = gpd.sjoin(pts, raster, how="left", predicate="within").drop(columns="index_right").drop_duplicates("fall_id")
    ohne_koord = d[~ok].assign(im_gebiet=False, zelle_id=np.nan)
    alle = pd.concat([pd.DataFrame(pts.drop(columns="geometry")), ohne_koord], ignore_index=True).sort_values("fall_id")

    von = pd.Timestamp(BEGINN)
    alle["grund_ausschluss"] = ""
    alle.loc[alle.gruppe == "nur_bis_ausgeschlossen", "grund_ausschluss"] = "nur_bis (Beginn unbekannt)"
    m = alle.grund_ausschluss == ""
    alle.loc[m & ~alle.Breitengrad.notna(), "grund_ausschluss"] = "ohne Koordinaten"
    m = alle.grund_ausschluss == ""
    alle.loc[m & ~alle.im_gebiet.astype(bool), "grund_ausschluss"] = "ausserhalb Gebiet"
    m = alle.grund_ausschluss == ""
    alle.loc[m & alle.zelle_id.isna(), "grund_ausschluss"] = "keine Rasterzelle"
    m = alle.grund_ausschluss == ""
    alle.loc[m & (alle.start < von), "grund_ausschluss"] = f"Beginn vor {BEGINN}"

    zeilen = []
    for r in alle[alle.grund_ausschluss == ""].itertuples():
        for h, w in verteile(r.start, r.ende).items():
            zeilen.append((r.zelle_id, h.tz_convert(TZ), w))
    st = pd.DataFrame(zeilen, columns=["zelle_id", "zeitpunkt", "gewicht"])
    st["zeitpunkt"] = st.zeitpunkt.astype(str).str.slice(0, 25)
    st = st.groupby(["zelle_id", "zeitpunkt"], as_index=False).gewicht.sum()
    cols = ["fall_id", "Strasse", "Hausnummer", "koord_quelle", "zelle_id", "im_gebiet", "gruppe", "start", "ende", "bekannt_ab", "grund_ausschluss"]
    alle[cols].to_csv(fd / "faelle_zuordnung.csv", index=False)
    st.to_csv(fd / "faelle_stunde.csv", index=False)
    genutzt = alle[alle.grund_ausschluss == ""]
    stat = {
        "gelesen": n0, "nach_duplikaten": len(d), "genutzt": len(genutzt),
        "gruppen": alle.gruppe.value_counts().to_dict(),
        "ausgeschlossen": alle[alle.grund_ausschluss != ""].grund_ausschluss.value_counts().to_dict(),
        "koordinaten_nachgetragen": int(alle.koord_quelle.astype(str).str.startswith("nominatim").sum()),
        "erster_fall": str(genutzt.start.min()), "letzter_fall": str(alle.bekannt_ab.max()),
    }
    (fd / "aufbereitung.json").write_text(json.dumps(stat, ensure_ascii=False, indent=1, default=str))
    return stat
