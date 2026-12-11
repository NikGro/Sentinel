"""Gebiet eines Projekts: Raster und feste Raummerkmale je 500-m-Kachel.

Hamburg-Satz (einmalig, `python -m hwe.gebiet`): baut fuer ganz Hamburg dieselben Tabellen wie der fruehere
PK-35-Satz in `statisch/` und legt sie unter `statisch/hamburg/` ab. Quellen (alle frei):
  - Stadtteile und Landesgrenze: Geodienste Hamburg (WFS Verwaltungsgrenzen)
  - Zensus 2022, 100-m-Gitter (Destatis): Einwohner, Gebaeude, Alter, Haushalte, Wohnflaeche, Miete, Eigentum
  - Bodenrichtwerte: Geodienste Hamburg (WFS Bodenrichtwerte, Zonen und Richtwerte des neuesten Jahrgangs)
  - OpenStreetMap (Overpass): Strassen, Autobahnauffahrten, Wald, Gewerbe, Schulen, Einkaufszentren
  - HVV-Fahrplan (GTFS, Transparenzportal Hamburg): Haltestellen und Abfahrten je Stunde
Bodenrichtwerte, Ferien und Feiertage gibt es in dieser Form nur fuer Hamburg; deshalb gilt der Satz fuer Hamburg.

Projektgebiet: Beim Neu-Trainieren mit Falldaten bilden die aeussersten Faelle den Rand (konvexe Huelle); alle
Hamburger Kacheln, die die Huelle beruehren, gehoeren dazu. Das Gebiet liegt im Projekt unter `gebiet/`. Projekte
ohne eigenes Gebiet nutzen den alten Satz in `statisch/` (PK 35).
"""
import io
import json
import shutil
import sys
import time
import urllib.parse
import urllib.request
import zipfile
from datetime import date, timedelta
from pathlib import Path

import geopandas as gpd
import numpy as np
import pandas as pd
from shapely.geometry import LineString, Point, box

from . import pfade

ZELLE = 500
CRS = 25832
UA = {"User-Agent": "sentinel-argus/1.0"}
WFS = "https://geodienste.hamburg.de"
ZENSUS = "https://www.destatis.de/static/DE/zensus/gitterdaten"
OVERPASS = ["https://overpass-api.de/api/interpreter", "https://overpass.private.coffee/api/interpreter",
            "https://maps.mail.ru/osm/tools/overpass/api/interpreter"]
TRANSPARENZ = "https://suche.transparenz.hamburg.de/api/3/action/package_search"
# Dateien eines Gebiets (gleiche Namen wie im alten Satz).
TABELLEN = ["zensus_500m.csv", "zensus_demo_500m.csv", "brw_500m.csv", "osm_500m.csv", "osm_umfeld_500m.csv",
            "oepnv_statisch_500m.csv", "oepnv_stunde_500m.csv", "zellen_info.csv"]


# ---------------------------------------------------------------- Ordner
def hamburg() -> Path:
    return pfade.statisch() / "hamburg"


def hamburg_vorhanden() -> bool:
    h = hamburg()
    return (h / "raster_500m.gpkg").exists() and all((h / t).exists() for t in TABELLEN)


def ordner(projekt: Path) -> Path:
    """Ordner mit Raster und festen Merkmalen fuer dieses Projekt."""
    g = projekt / "gebiet"
    return g if (g / "raster_500m.gpkg").exists() else pfade.statisch()


def grenze(o: Path) -> gpd.GeoDataFrame:
    """Umriss des Gebiets (neue Gebiete: gebiet.geojson, alter Satz: pk35.geojson)."""
    f = o / "gebiet.geojson"
    return gpd.read_file(f if f.exists() else o / "pk35.geojson").to_crs(CRS)


def beschreibung(projekt: Path) -> dict | None:
    f = projekt / "gebiet" / "gebiet.json"
    return json.loads(f.read_text()) if f.exists() else None


# ---------------------------------------------------------------- Projektgebiet
def festlegen(projekt: Path, punkte: gpd.GeoSeries, log=print) -> dict:
    """Gebiet aus den Faellen: konvexe Huelle der Fallorte, alle Hamburger Kacheln, die sie beruehren."""
    h = hamburg()
    raster = gpd.read_file(h / "raster_500m.gpkg").to_crs(CRS)
    land = gpd.read_file(h / "gebiet.geojson").to_crs(CRS).geometry.union_all()
    p = punkte.to_crs(CRS)
    p = p[p.within(land)]
    if len(p) < 3:
        raise ValueError("Zu wenige Fälle in Hamburg, um das Gebiet festzulegen (mindestens 3).")
    huelle = p.union_all().convex_hull.buffer(1)  # Punkt oder Linie (alle Faelle in einer Reihe) wird Flaeche
    auswahl = raster[raster.intersects(huelle)]
    ids = set(auswahl.zelle_id)
    neu = projekt / "gebiet.neu"
    shutil.rmtree(neu, ignore_errors=True)
    neu.mkdir()
    auswahl.to_file(neu / "raster_500m.gpkg", driver="GPKG")
    flaeche = auswahl.union_all().intersection(land)
    gpd.GeoDataFrame({"name": ["Projektgebiet"]}, geometry=[flaeche], crs=CRS).to_file(neu / "gebiet.geojson", driver="GeoJSON")
    for t in TABELLEN:
        df = pd.read_csv(h / t)
        df[df.zelle_id.isin(ids)].to_csv(neu / t, index=False)
    stadtteile = sorted(pd.read_csv(neu / "zellen_info.csv").ortsteil.dropna().unique().tolist())
    info = {"kacheln": len(ids), "flaeche_km2": round(flaeche.area / 1e6, 1), "stadtteile": len(stadtteile),
            "faelle_im_rand": int(len(p)), "festgelegt": time.strftime("%Y-%m-%d %H:%M")}
    (neu / "gebiet.json").write_text(json.dumps(info, ensure_ascii=False, indent=1))
    alt = projekt / "gebiet"
    shutil.rmtree(alt, ignore_errors=True)
    neu.rename(alt)
    log(f"Gebiet aus den Fällen: {info['kacheln']} Kacheln, {info['flaeche_km2']} km², {info['stadtteile']} Stadtteile")
    return info


# ---------------------------------------------------------------- Laden
def _hole(url: str, ziel: Path | None = None, daten: bytes | None = None, versuche: int = 3) -> bytes:
    for n in range(versuche):
        try:
            req = urllib.request.Request(url, data=daten, headers=UA)
            with urllib.request.urlopen(req, timeout=600) as r:
                inhalt = r.read()
            if ziel:
                ziel.parent.mkdir(parents=True, exist_ok=True)
                ziel.write_bytes(inhalt)
            return inhalt
        except Exception:  # noqa: BLE001 - Netz, Ueberlast
            if n == versuche - 1:
                raise
            time.sleep(20 * (n + 1))
    raise RuntimeError("unerreichbar")


def _quelle(name: str, url: str) -> Path:
    """Laedt eine Quelldatei einmal nach DATA/quellen."""
    f = pfade.daten() / "quellen" / name
    if not f.exists() or f.stat().st_size == 0:
        _hole(url, f)
    return f


def _wfs(dienst: str, typ: str, filter_xml: str = "") -> gpd.GeoDataFrame:
    q = {"SERVICE": "WFS", "VERSION": "2.0.0", "REQUEST": "GetFeature", "TYPENAMES": typ}
    if filter_xml:
        q["FILTER"] = filter_xml
    roh = _hole(f"{WFS}/{dienst}?" + urllib.parse.urlencode(q))
    d = gpd.read_file(io.BytesIO(roh))
    return d.set_crs(CRS, allow_override=True) if d.crs is None else d.to_crs(CRS)


def _wfs_tabelle(dienst: str, typ: str, filter_xml: str, felder: list[str], seite: int = 5000) -> pd.DataFrame:
    """Sachdaten ohne Geometrie seitenweise (grosse Ebenen wie die Bodenrichtwerte aller Nutzungen)."""
    import xml.etree.ElementTree as ET
    zeilen, start = [], 0
    while True:
        q = {"SERVICE": "WFS", "VERSION": "2.0.0", "REQUEST": "GetFeature", "TYPENAMES": typ, "FILTER": filter_xml,
             "PROPERTYNAME": ",".join(felder), "COUNT": str(seite), "STARTINDEX": str(start)}
        wurzel = ET.fromstring(_hole(f"{WFS}/{dienst}?" + urllib.parse.urlencode(q)))
        neu = [{feld.tag.split("}")[-1]: (feld.text or "").strip() for feld in objekt}
               for m in wurzel if m.tag.endswith("}member") for objekt in m]
        zeilen += neu
        if len(neu) < seite:
            return pd.DataFrame(zeilen, columns=felder)
        start += seite


def _overpass(abfrage: str) -> list:
    """Overpass mit Zwischenspeicher (ein Neustart laedt nichts doppelt) und Ausweichserver."""
    import hashlib
    f = pfade.daten() / "quellen" / "osm" / (hashlib.sha1(abfrage.encode()).hexdigest()[:16] + ".json")
    if f.exists():
        return json.loads(f.read_text())
    daten = urllib.parse.urlencode({"data": f"[out:json][timeout:600];{abfrage}"}).encode()
    fehler = None
    for runde in range(3):
        for server in OVERPASS:
            try:
                elemente = json.loads(_hole(server, daten=daten, versuche=1))["elements"]
                f.parent.mkdir(parents=True, exist_ok=True)
                f.write_text(json.dumps(elemente))
                return elemente
            except Exception as e:  # noqa: BLE001 - Ueberlast (429/502/504), naechster Server
                fehler = e
        time.sleep(60 * (runde + 1))
    raise RuntimeError(f"Overpass nicht erreichbar: {fehler}")


# ---------------------------------------------------------------- Bausteine
def _raster(land) -> gpd.GeoDataFrame:
    x0, y0, x1, y1 = land.bounds
    xs = range(int(x0 // ZELLE * ZELLE), int(x1) + 1, ZELLE)
    ys = range(int(y0 // ZELLE * ZELLE), int(y1) + 1, ZELLE)
    zellen = [box(x, y, x + ZELLE, y + ZELLE) for x in xs for y in ys]
    r = gpd.GeoDataFrame({"x0": [int(z.bounds[0]) for z in zellen], "y0": [int(z.bounds[1]) for z in zellen]}, geometry=zellen, crs=CRS)
    r = r[r.intersects(land)].copy()
    r["flaeche_anteil"] = (r.intersection(land).area / ZELLE**2).round(3)
    r["zelle_id"] = [f"Z500_{x}_{y}" for x, y in zip(r.x0, r.y0)]
    return r[["zelle_id", "x0", "y0", "flaeche_anteil", "geometry"]].reset_index(drop=True)


def _zelle_von(x, y, raster) -> pd.Series:
    """Kachel-Kennung fuer Punkte in EPSG:25832 (nur Kacheln im Raster)."""
    ids = pd.Series([f"Z500_{int(a // ZELLE * ZELLE)}_{int(b // ZELLE * ZELLE)}" for a, b in zip(x, y)])
    return ids.where(ids.isin(set(raster.zelle_id)))


def _zensus_lesen(datei: str, spalten: list[str], raster, land) -> pd.DataFrame:
    """100-m-Gitter (EPSG:3035) -> Werte je 100-m-Zelle mit 500-m-Kachel (nur Hamburg)."""
    zf = zipfile.ZipFile(_quelle(f"zensus/{datei}.zip", f"{ZENSUS}/{datei}.zip"))
    name = next(n for n in zf.namelist() if "100m" in n.lower() and n.lower().endswith(".csv"))
    xmin, ymin, xmax, ymax = gpd.GeoSeries([land], crs=CRS).to_crs(3035).total_bounds
    teile = []
    with zf.open(name) as fh:
        for t in pd.read_csv(fh, sep=";", encoding="utf-8", encoding_errors="replace", dtype=str, chunksize=500_000):
            x = pd.to_numeric(t.x_mp_100m, errors="coerce")
            y = pd.to_numeric(t.y_mp_100m, errors="coerce")
            teile.append(t[(x >= xmin) & (x <= xmax) & (y >= ymin) & (y <= ymax)])
    df = pd.concat(teile, ignore_index=True)
    for c in spalten:  # „–“ = geheim/keine Angabe, Dezimalkomma
        df[c] = pd.to_numeric(df[c].str.replace(",", ".", regex=False), errors="coerce")
    p = gpd.GeoSeries(gpd.points_from_xy(df.x_mp_100m.astype(float), df.y_mp_100m.astype(float)), crs=3035).to_crs(CRS)
    df["zelle_id"] = _zelle_von(p.x, p.y, raster).values
    return df[df.zelle_id.notna()]


def zensus(raster, land, log=print) -> tuple[pd.DataFrame, pd.DataFrame]:
    log("Zensus 2022 ...")
    ew = _zensus_lesen("Zensus2022_Bevoelkerungszahl", ["Einwohner"], raster, land)
    geb = _zensus_lesen("Gebaeude_mit_Wohnraum_nach_Gebaeudetyp_Groesse",
                        ["Insgesamt_Gebaeude", "FreiEFH", "EFH_DHH", "EFH_Reihenhaus", "Freist_ZFH", "ZFH_DHH", "ZFH_Reihenhaus",
                         "MFH_3bis6Wohnungen", "MFH_7bis12Wohnungen", "MFH_13undmehrWohnungen"], raster, land)
    bj = _zensus_lesen("Gebaeude_nach_Baujahr_in_Mikrozensus_Klassen",
                       ["Insgesamt_Gebaeude", "Vor1919", "a1919bis1948", "a1991bis2000", "a2001bis2010", "a2011bis2019", "a2020undspaeter"], raster, land)
    alter = _zensus_lesen("Alter_in_5_Altersklassen", ["Insgesamt_Bevoelkerung", "Unter18", "a18bis29", "a30bis49", "a50bis64", "a65undaelter"], raster, land)

    z = raster[["zelle_id", "x0", "y0", "flaeche_anteil"]].copy().set_index("zelle_id")
    z["einwohner"] = ew.groupby("zelle_id").Einwohner.sum()
    g = geb.fillna(0).groupby("zelle_id").sum(numeric_only=True)
    z["gebaeude"] = g.Insgesamt_Gebaeude
    z["efh"] = g.FreiEFH + g.EFH_DHH + g.EFH_Reihenhaus
    z["zfh"] = g.Freist_ZFH + g.ZFH_DHH + g.ZFH_Reihenhaus
    z["mfh"] = g.MFH_3bis6Wohnungen + g.MFH_7bis12Wohnungen + g.MFH_13undmehrWohnungen
    b = bj.fillna(0).groupby("zelle_id").sum(numeric_only=True)
    z["gebaeude_bis1949"] = b.Vor1919 + b.a1919bis1948
    z["gebaeude_ab1990"] = b.a1991bis2000 + b.a2001bis2010 + b.a2011bis2019 + b.a2020undspaeter
    z = z.fillna({c: 0.0 for c in ["einwohner", "gebaeude", "efh", "zfh", "mfh", "gebaeude_bis1949", "gebaeude_ab1990"]})
    flaeche_km2 = (z.flaeche_anteil * ZELLE**2 / 1e6).clip(lower=0.01)
    z["einwohner_pro_km2"] = (z.einwohner / flaeche_km2).round(0)
    n = z.gebaeude.where(z.gebaeude > 0)
    z["anteil_efh"] = (z.efh / n).round(3)
    z["anteil_zfh"] = (z.zfh / n).round(3)
    z["anteil_mfh"] = (z.mfh / n).round(3)
    z["anteil_efh_zfh"] = ((z.efh + z.zfh) / n).round(3)
    z["anteil_alt_bis1949"] = (z.gebaeude_bis1949 / n).round(3)
    z = z.fillna(0.0).reset_index()

    # Demografie: Anteile aus Summen, Mittelwerte nach Einwohnern gewichtet.
    a = alter.fillna(0).groupby("zelle_id").sum(numeric_only=True)
    d = pd.DataFrame(index=raster.zelle_id)
    gesamt = a.Insgesamt_Bevoelkerung.where(a.Insgesamt_Bevoelkerung > 0)
    for quelle, ziel in [("Unter18", "anteil_unter18"), ("a18bis29", "anteil_18_29"), ("a30bis49", "anteil_30_49"),
                         ("a50bis64", "anteil_50_64"), ("a65undaelter", "anteil_65plus")]:
        d[ziel] = (a[quelle] / gesamt).round(3)
    gewicht = ew.set_index("GITTER_ID_100m").Einwohner
    for datei, spalte, ziel in [("Durchschnittsalter_in_Gitterzellen", "Durchschnittsalter", "durchschnittsalter"),
                                ("Durchschnittliche_Haushaltsgroesse_in_Gitterzellen", "DurchschnHHGroesse", "hh_groesse"),
                                ("Durchschnittliche_Wohnflaeche_je_Bewohner_in_Gitterzellen", "durchschnFlaechejeBew", "wohnflaeche_je_bew_m2"),
                                ("Zensus2022_Durchschn_Nettokaltmiete", "durchschnMieteQM", "nettokaltmiete_eur_m2"),
                                ("Eigentuemerquote_in_Gitterzellen", "Eigentuemerquote", "eigentuemerquote_prozent")]:
        t = _zensus_lesen(datei, [spalte], raster, land).dropna(subset=[spalte])
        t["w"] = t.GITTER_ID_100m.map(gewicht).fillna(1).clip(lower=1)
        t["wx"] = t[spalte] * t.w
        s = t.groupby("zelle_id")[["wx", "w"]].sum()
        d[ziel] = (s.wx / s.w).round(3)
    return z, d.reset_index()


def bodenrichtwerte(raster, log=print) -> pd.DataFrame:
    """Normierter Bodenrichtwert je Kachel (flaechengewichtet aus den Richtwertzonen) und Abdeckung."""
    log("Bodenrichtwerte ...")
    jahr = date.today().year
    for j in range(jahr, jahr - 4, -1):
        try:
            zonen = _wfs("HH_WFS_Bodenrichtwerte", f"app:v_brw_zonen_geom_flaeche_{j}")
            if len(zonen):
                break
        except Exception:  # noqa: BLE001 - Jahrgang (noch) nicht vorhanden
            continue
    else:
        raise RuntimeError("Keine Bodenrichtwertzonen gefunden.")
    # Die Werte je Richtwertnummer stehen in der Ebene „zoniert_alle“ (alle Nutzungen, alle Jahrgaenge).
    f = (f'<fes:Filter xmlns:fes="http://www.opengis.net/fes/2.0"><fes:PropertyIsEqualTo>'
         f'<fes:ValueReference>jahrgang</fes:ValueReference><fes:Literal>{j}</fes:Literal></fes:PropertyIsEqualTo></fes:Filter>')
    werte = _wfs_tabelle("HH_WFS_Bodenrichtwerte", "app:lgv_brw_zoniert_alle", f, ["richtwertnummer", "richtwert_euro"])
    werte["v"] = pd.to_numeric(werte.richtwert_euro, errors="coerce")
    werte = werte[werte.v > 0]
    wert_je_nr = dict(zip(werte.richtwertnummer.astype(str), werte.v.astype(float)))
    log(f"  Jahrgang {j}: {len(zonen)} Zonen, {len(wert_je_nr)} Richtwerte")

    def zonenwert(text):
        try:
            nutz = json.loads(text).get("nutzungen", [])
        except (TypeError, ValueError):
            return np.nan
        # EFH zuerst: Grundstueckswert je m² wie im alten Satz (MFH-Werte haben einen anderen Bezug),
        # dann MFH, dann Bauland anderer Art, Land- und Forstwirtschaft zuletzt.
        def rang(n):
            art = n.get("nutzungsart", "").split(" ")[0]
            return {"EFH": 0, "MFH": 1}.get(art, 3 if art in ("A", "GR", "EGA", "F") else 2)
        reihenfolge = sorted(nutz, key=rang)
        for n in reihenfolge:
            if str(n.get("richtwertnummer")) in wert_je_nr:
                return wert_je_nr[str(n["richtwertnummer"])]
        return np.nan

    zonen["wert"] = [zonenwert(t) for t in zonen.nutzungsart]
    zonen = zonen[zonen.wert.notna()][["wert", "geometry"]]
    teil = gpd.overlay(raster[["zelle_id", "geometry"]], zonen, how="intersection", keep_geom_type=True)
    teil["a"] = teil.area
    teil["wa"] = teil.a * teil.wert
    s = teil.groupby("zelle_id")[["wa", "a"]].sum()
    out = pd.DataFrame(index=raster.zelle_id)
    out["brw_eur_m2"] = (s.wa / s.a).round(1)
    out["brw_abdeckung"] = (s.a / ZELLE**2).clip(upper=1).round(3)
    log(f"  {len(zonen)} Zonen mit Wohn- oder anderem Wert")
    return out.fillna({"brw_abdeckung": 0.0}).reset_index()


def _abstand(mitten: gpd.GeoSeries, ziele: gpd.GeoSeries, kappe: float = 20_000) -> np.ndarray:
    if ziele.empty:
        return np.full(len(mitten), kappe)
    j = gpd.sjoin_nearest(gpd.GeoDataFrame(geometry=mitten.values, crs=CRS), gpd.GeoDataFrame(geometry=ziele.values, crs=CRS),
                          distance_col="d", how="left")
    return j.groupby(level=0).d.min().reindex(range(len(mitten))).fillna(kappe).clip(upper=kappe).round(0).values


def _linien(elemente) -> gpd.GeoDataFrame:
    zeilen = [(e.get("tags", {}).get("highway", ""), e.get("nodes", []), LineString([(p["lon"], p["lat"]) for p in e["geometry"]]))
              for e in elemente if e["type"] == "way" and len(e.get("geometry", [])) >= 2]
    return gpd.GeoDataFrame({"klasse": [z[0] for z in zeilen], "knoten": [z[1] for z in zeilen]},
                            geometry=[z[2] for z in zeilen], crs=4326).to_crs(CRS)


def _flaechen(elemente) -> gpd.GeoSeries:
    """Geschlossene Wege und Multipolygone (aeussere Ringe) als Flaechen."""
    from shapely.geometry import Polygon
    from shapely.ops import polygonize, unary_union
    teile = []
    for e in elemente:
        if e["type"] == "way" and len(e.get("geometry", [])) >= 4:
            ring = [(p["lon"], p["lat"]) for p in e["geometry"]]
            if ring[0] == ring[-1]:
                teile.append(Polygon(ring))
        elif e["type"] == "relation":
            linien = [LineString([(p["lon"], p["lat"]) for p in m["geometry"]]) for m in e.get("members", [])
                      if m.get("role") == "outer" and len(m.get("geometry", [])) >= 2]
            teile += list(polygonize(unary_union(linien))) if linien else []
    return gpd.GeoSeries([t.buffer(0) for t in teile if t.is_valid or t.buffer(0).is_valid], crs=4326).to_crs(CRS)


def _punkte(elemente) -> gpd.GeoSeries:
    pts = []
    for e in elemente:
        if "lat" in e:
            pts.append(Point(e["lon"], e["lat"]))
        elif "center" in e:
            pts.append(Point(e["center"]["lon"], e["center"]["lat"]))
    return gpd.GeoSeries(pts, crs=4326).to_crs(CRS)


def osm(raster, land, log=print) -> tuple[pd.DataFrame, pd.DataFrame]:
    log("OpenStreetMap ...")
    s, w, n, e = gpd.GeoSeries([land.buffer(3000)], crs=CRS).to_crs(4326).total_bounds[[1, 0, 3, 2]]
    bb = f"({s:.4f},{w:.4f},{n:.4f},{e:.4f})"
    autostrassen = "motorway|motorway_link|trunk|trunk_link|primary|primary_link|secondary|secondary_link|tertiary|tertiary_link|unclassified|residential|living_street"
    strassen = _linien(_overpass(f'way["highway"~"^({autostrassen})$"]{bb};out body geom;'))
    auffahrten = _punkte(_overpass(f'node["highway"="motorway_junction"]{bb};out;'))
    time.sleep(5)
    wald = _flaechen(_overpass(f'(way["landuse"="forest"]{bb};way["natural"="wood"]{bb};relation["landuse"="forest"]{bb};relation["natural"="wood"]{bb};);out geom;'))
    time.sleep(5)
    gewerbe = _flaechen(_overpass(f'(way["landuse"~"^(industrial|commercial)$"]{bb};relation["landuse"~"^(industrial|commercial)$"]{bb};);out geom;'))
    schulen = _punkte(_overpass(f'nwr["amenity"="school"]{bb};out center;'))
    zentren = _punkte(_overpass(f'nwr["shop"="mall"]{bb};out center;'))

    mitten = raster.geometry.centroid.reset_index(drop=True)
    o = pd.DataFrame({"zelle_id": raster.zelle_id.values})
    o["dist_autobahnauffahrt_m"] = _abstand(mitten, auffahrten)
    haupt = strassen[strassen.klasse.isin(["trunk", "primary", "trunk_link", "primary_link"])]
    o["dist_hauptstrasse_m"] = _abstand(mitten, haupt.geometry)
    teil = gpd.overlay(strassen[["geometry"]], raster[["zelle_id", "geometry"]], how="intersection", keep_geom_type=True)
    o["strassen_km"] = o.zelle_id.map(teil.assign(l=teil.length / 1000).groupby("zelle_id").l.sum()).fillna(0).round(2).values
    # Sackgassen: Wegenden, die an keinem anderen Strassenstueck haengen.
    grad: dict[int, int] = {}
    for knoten in strassen.knoten:
        for k in knoten:
            grad[k] = grad.get(k, 0) + 1
    enden = [Point(g.coords[i]) for g, kn in zip(strassen.geometry, strassen.knoten) if kn
             for i, k in ((0, kn[0]), (-1, kn[-1])) if grad.get(k, 0) == 1]
    ende_ids = _zelle_von([p.x for p in enden], [p.y for p in enden], raster)
    o["n_sackgassen"] = o.zelle_id.map(ende_ids.value_counts()).fillna(0).astype(int).values

    u = pd.DataFrame({"zelle_id": raster.zelle_id.values})
    for name, fl in (("wald", wald), ("gewerbe", gewerbe)):
        if fl.empty:
            u[f"{name}_anteil"] = 0.0
            continue
        vereint = gpd.GeoSeries([fl.union_all()], crs=CRS)
        u[f"{name}_anteil"] = (raster.geometry.intersection(vereint.iloc[0]).area / ZELLE**2).clip(upper=1).round(3).values
        if name == "wald":
            u["dist_wald_m"] = np.round(mitten.distance(vereint.iloc[0]).clip(upper=20_000).values, 0)
    u = u[["zelle_id", "wald_anteil", "dist_wald_m", "gewerbe_anteil"]]
    u["dist_schule_m"] = _abstand(mitten, schulen)
    u["dist_einkaufszentrum_m"] = _abstand(mitten, zentren)
    log(f"  {len(strassen)} Straßenstücke, {len(auffahrten)} Auffahrten, {len(schulen)} Schulen, {len(zentren)} Einkaufszentren")
    return o, u


def _gtfs_url() -> str:
    q = urllib.parse.urlencode({"q": "hvv Fahrplandaten GTFS", "rows": 5, "sort": "metadata_modified desc"})
    d = json.loads(_hole(f"{TRANSPARENZ}?{q}"))
    for p in d["result"]["results"]:
        for r in p["resources"]:
            if r.get("url", "").upper().endswith(".ZIP") and "GTFS" in r["url"].upper():
                return r["url"]
    raise RuntimeError("Kein HVV-Fahrplan (GTFS) im Transparenzportal gefunden.")


def oepnv(raster, log=print) -> tuple[pd.DataFrame, pd.DataFrame]:
    """Haltestellen (Bahn/Bus) und Abfahrten je Kachel, Tagtyp und Stunde aus dem HVV-Fahrplan."""
    log("HVV-Fahrplan ...")
    f = pfade.daten() / "quellen" / "hamburg" / "gtfs.zip"
    if not f.exists():
        _hole(_gtfs_url(), f)
    z = zipfile.ZipFile(f)
    lies = lambda n, **kw: pd.read_csv(z.open(n), dtype=str, **kw)  # noqa: E731
    routes = lies("routes.txt", usecols=["route_id", "route_type"])
    trips = lies("trips.txt", usecols=["route_id", "service_id", "trip_id"])
    stops = lies("stops.txt", usecols=["stop_id", "stop_lat", "stop_lon", "parent_station"])
    cal = lies("calendar.txt")
    dates = lies("calendar_dates.txt") if "calendar_dates.txt" in z.namelist() else pd.DataFrame(columns=["service_id", "date", "exception_type"])
    rt = pd.to_numeric(routes.route_type, errors="coerce")
    # Bus: 3 und 700–799; alles andere (U-, S-, Regionalbahn, Faehre ...) zaehlt als Bahn.
    routes["bahn"] = ~((rt == 3) | ((rt >= 700) & (rt < 800)))
    trips = trips.merge(routes[["route_id", "bahn"]], on="route_id")

    # Ein typischer Werktag, Samstag und Sonntag im Gueltigkeitszeitraum (keine Feiertage).
    beginn = pd.to_datetime(cal.start_date.min()).date()
    tage = {}
    for d in (beginn + timedelta(days=i) for i in range(14, 60)):
        typ = "werktag" if d.weekday() == 2 else "samstag" if d.weekday() == 5 else "sonntag" if d.weekday() == 6 else None
        if typ and typ not in tage:
            tage[typ] = d
    wt = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]

    def aktiv(d: date) -> set:
        ds = d.strftime("%Y%m%d")
        a = cal[(cal[wt[d.weekday()]] == "1") & (cal.start_date <= ds) & (cal.end_date >= ds)].service_id
        s = set(a)
        dd = dates[dates.date == ds]
        s |= set(dd[dd.exception_type == "1"].service_id)
        s -= set(dd[dd.exception_type == "2"].service_id)
        return s

    st = stops.copy()
    st["haltestelle"] = st.parent_station.where(st.parent_station.notna() & (st.parent_station != ""), st.stop_id)
    p = gpd.GeoSeries(gpd.points_from_xy(st.stop_lon.astype(float), st.stop_lat.astype(float)), crs=4326).to_crs(CRS)
    st["x"], st["y"] = p.x.values, p.y.values
    st["zelle_id"] = _zelle_von(st.x, st.y, raster).values

    zeilen = []
    halt_art: dict[str, set] = {}
    for typ, d in tage.items():
        dienste = aktiv(d)
        tr = trips[trips.service_id.isin(dienste)].set_index("trip_id")
        for t in pd.read_csv(z.open("stop_times.txt"), dtype=str, usecols=["trip_id", "stop_id", "departure_time"], chunksize=1_000_000):
            t = t[t.trip_id.isin(tr.index)]
            if t.empty:
                continue
            t = t.assign(bahn=tr.bahn.reindex(t.trip_id).values,
                         stunde=pd.to_numeric(t.departure_time.str.split(":").str[0], errors="coerce") % 24)
            t = t.merge(st[["stop_id", "zelle_id", "haltestelle"]], on="stop_id")
            for b, g in t.groupby("bahn"):
                halt_art.setdefault("bahn" if b else "bus", set()).update(g.haltestelle)
            t = t[t.zelle_id.notna()]
            zeilen.append(t.groupby(["zelle_id", "stunde", "bahn"]).size().rename("n").reset_index().assign(tagtyp=typ))
    abf = pd.concat(zeilen).groupby(["zelle_id", "tagtyp", "stunde", "bahn"]).n.sum().unstack("bahn", fill_value=0)
    abf = abf.rename(columns={True: "abf_bahn", False: "abf_bus"}).reset_index()
    for c in ("abf_bahn", "abf_bus"):
        if c not in abf:
            abf[c] = 0
    gitter = pd.MultiIndex.from_product([raster.zelle_id, list(tage), range(24)], names=["zelle_id", "tagtyp", "stunde"])
    stunde = abf.set_index(["zelle_id", "tagtyp", "stunde"])[["abf_bahn", "abf_bus"]].reindex(gitter, fill_value=0).astype(float).reset_index()

    mitten = raster.geometry.centroid.reset_index(drop=True)
    s = pd.DataFrame({"zelle_id": raster.zelle_id.values})
    for art in ("bahn", "bus"):
        h = st[st.stop_id.isin(halt_art.get(art, set())) | st.haltestelle.isin(halt_art.get(art, set()))]
        h = h.groupby("haltestelle")[["x", "y"]].mean()
        pts = gpd.GeoSeries(gpd.points_from_xy(h.x, h.y), crs=CRS)
        s[f"dist_{art}_m"] = _abstand(mitten, pts)
        # Haltestellen im Umkreis von 1 km um die Kachelmitte.
        umkreis = gpd.sjoin(gpd.GeoDataFrame(geometry=mitten.buffer(1000).values, crs=CRS), gpd.GeoDataFrame(geometry=pts.values, crs=CRS),
                            predicate="contains", how="left")
        s[f"n_halt_{art}"] = umkreis.index_right.notna().groupby(level=0).sum().reindex(range(len(mitten))).fillna(0).astype(int).values
    s = s[["zelle_id", "dist_bahn_m", "n_halt_bahn", "dist_bus_m", "n_halt_bus"]]
    log(f"  Tage {', '.join(f'{k} {v}' for k, v in tage.items())}; {len(halt_art.get('bahn', ()))} Bahn-, {len(halt_art.get('bus', ()))} Bushalte")
    return s, stunde


def bauen(log=print) -> Path:
    """Baut den Hamburg-Satz neu (Dauer je nach Netz 10–30 Minuten)."""
    log("Stadtteile und Landesgrenze ...")
    teile = _wfs("HH_WFS_Verwaltungsgrenzen", "app:stadtteile")
    land_alle = teile.geometry.union_all()
    # Nur das zusammenhaengende Stadtgebiet: Neuwerk liegt 100 km entfernt in der Nordsee.
    mitte = Point(566_000, 5_935_000)
    stuecke = getattr(land_alle, "geoms", [land_alle])
    land = gpd.GeoSeries([g for g in stuecke if g.distance(mitte) < 40_000], crs=CRS).union_all()
    raster = _raster(land)
    log(f"  {len(raster)} Kacheln")

    # Ein abgebrochener Lauf setzt fort: fertige Schritte in hamburg.neu werden nicht neu berechnet.
    tmp = pfade.statisch() / "hamburg.neu"
    tmp.mkdir(parents=True, exist_ok=True)
    fertig = lambda *namen: all((tmp / n).exists() for n in namen)  # noqa: E731
    raster.to_file(tmp / "raster_500m.gpkg", driver="GPKG")
    gpd.GeoDataFrame({"name": ["Hamburg"]}, geometry=[land], crs=CRS).to_file(tmp / "gebiet.geojson", driver="GeoJSON")

    mitten = raster.geometry.centroid
    zuordnung = gpd.sjoin(gpd.GeoDataFrame({"zelle_id": raster.zelle_id.values}, geometry=mitten.values, crs=CRS),
                          teile[["stadtteil_name", "geometry"]], how="left", predicate="within")
    fehlt = zuordnung.stadtteil_name.isna()
    if fehlt.any():  # Kachelmitte im Wasser oder ausserhalb: naechster Stadtteil
        naechst = gpd.sjoin_nearest(zuordnung[fehlt][["zelle_id", "geometry"]], teile[["stadtteil_name", "geometry"]], how="left")
        zuordnung.loc[fehlt, "stadtteil_name"] = naechst.groupby(level=0).stadtteil_name.first()
    ll = mitten.to_crs(4326)
    info = raster[["zelle_id", "x0", "y0", "flaeche_anteil"]].copy()
    info["ortsteil"] = zuordnung.groupby(level=0).stadtteil_name.first().values
    info["lon"], info["lat"] = ll.x.round(6).values, ll.y.round(6).values
    info.to_csv(tmp / "zellen_info.csv", index=False)

    if not fertig("zensus_500m.csv", "zensus_demo_500m.csv"):
        z, demo = zensus(raster, land, log)
        demo.to_csv(tmp / "zensus_demo_500m.csv", index=False)
        z.to_csv(tmp / "zensus_500m.csv", index=False)
    if not fertig("brw_500m.csv"):
        bodenrichtwerte(raster, log).to_csv(tmp / "brw_500m.csv", index=False)
    if not fertig("osm_500m.csv", "osm_umfeld_500m.csv"):
        o, u = osm(raster, land, log)
        u.to_csv(tmp / "osm_umfeld_500m.csv", index=False)
        o.to_csv(tmp / "osm_500m.csv", index=False)
    if not fertig("oepnv_statisch_500m.csv", "oepnv_stunde_500m.csv"):
        s, stunde = oepnv(raster, log)
        stunde.to_csv(tmp / "oepnv_stunde_500m.csv", index=False)
        s.to_csv(tmp / "oepnv_statisch_500m.csv", index=False)
    (tmp / "stand.json").write_text(json.dumps({"erstellt": time.strftime("%Y-%m-%d %H:%M"), "kacheln": len(raster)}, indent=1))

    ziel = hamburg()
    shutil.rmtree(ziel, ignore_errors=True)
    tmp.rename(ziel)
    log(f"Hamburg-Satz fertig: {len(raster)} Kacheln")
    return ziel


if __name__ == "__main__":
    pfade.init()
    bauen(lambda s: print(s, flush=True))
    print("FERTIG", flush=True)
    sys.exit(0)
