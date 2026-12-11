"""Stuendliches DWD-Wetter (Messung + Vorhersage) ueber Bright Sky (https://brightsky.dev), mit Zwischenspeicher.

Bright Sky liefert DWD-Messwerte (Vergangenheit) und DWD-Vorhersagen (Zukunft). Kein Schluessel noetig.
Einheiten (units=dwd): Grad C, mm, Prozent, Minuten, km/h. Der Verlauf liegt in statisch/wetter_stunden.csv.gz;
bei jeder Aktualisierung werden die letzten 10 Tage neu geholt (Vorhersagen werden durch Messwerte ersetzt).
"""
import json
import sys
import time
import urllib.parse
import urllib.request
from datetime import date, timedelta
from pathlib import Path

import pandas as pd

from . import pfade

API = "https://api.brightsky.dev/weather"
SPALTEN = {
    "temperature": "temperatur_c",
    "precipitation": "niederschlag_mm",
    "cloud_cover": "bewoelkung_prozent",
    "sunshine": "sonnenschein_min",
    "wind_speed": "wind_kmh",
    "relative_humidity": "luftfeuchte_prozent",
}
LAT, LON = 53.55, 10.00
START = date(2017, 1, 1)


def parse_antwort(antwort: dict) -> pd.DataFrame:
    zeilen = antwort.get("weather", [])
    if not zeilen:
        return pd.DataFrame(columns=["zeitpunkt", *SPALTEN.values()])
    df = pd.DataFrame(zeilen)
    df["zeitpunkt"] = pd.to_datetime(df["timestamp"], utc=True).dt.tz_convert("Europe/Berlin")
    for roh in SPALTEN:
        if roh not in df.columns:
            df[roh] = pd.NA
    return df[["zeitpunkt", *SPALTEN.keys()]].rename(columns=SPALTEN)


def hole_abschnitt(von: date, bis: date, cache: Path, versuche=3) -> dict:
    cache.mkdir(parents=True, exist_ok=True)
    datei = cache / f"{LAT}_{LON}_{von}_{bis}.json"
    heute = pfade.heute()
    stabil = bis < heute - timedelta(days=3)
    if stabil and datei.exists():
        return json.loads(datei.read_text())
    q = urllib.parse.urlencode({"lat": LAT, "lon": LON, "date": von.isoformat(), "last_date": bis.isoformat(),
                                "tz": "Europe/Berlin", "units": "dwd"})
    for n in range(versuche):
        try:
            with urllib.request.urlopen(f"{API}?{q}", timeout=60) as r:
                daten = json.loads(r.read())
            if stabil:
                datei.write_text(json.dumps(daten))
            return daten
        except Exception as e:  # Netzfehler, Rate-Limit
            print(f"Wetter-Abruf {von}..{bis} fehlgeschlagen ({e}), Versuch {n + 1}/{versuche}", file=sys.stderr)
            time.sleep(5 * (n + 1))
    raise RuntimeError(f"Wetter-Abruf {von}..{bis} endgueltig fehlgeschlagen")


def hole_wetter(start: date, ende: date, abschnitt_tage=30) -> pd.DataFrame:
    cache = pfade.daten() / "wetter_cache"
    teile, tag = [], start
    while tag <= ende:
        bis = min(tag + timedelta(days=abschnitt_tage - 1), ende)
        teile.append(parse_antwort(hole_abschnitt(tag, bis + timedelta(days=1), cache)))
        tag = bis + timedelta(days=1)
        time.sleep(0.3)
    df = pd.concat(teile, ignore_index=True).drop_duplicates("zeitpunkt").sort_values("zeitpunkt")
    return df.reset_index(drop=True)


def lade_verlauf() -> pd.DataFrame:
    p = pfade.statisch() / "wetter_stunden.csv.gz"
    if not p.exists():
        return pd.DataFrame(columns=["zeitpunkt", *SPALTEN.values()])
    df = pd.read_csv(p)
    df["zeitpunkt"] = pd.to_datetime(df.zeitpunkt, utc=True).dt.tz_convert("Europe/Berlin")
    return df


def aktualisiere(bis: date) -> pd.DataFrame:
    """Holt Wetter bis 'bis' (inkl. Vorhersage) und schreibt den Verlauf. Liefert den gesamten Verlauf."""
    hist = lade_verlauf()
    heute = pfade.heute()
    if hist.empty:
        start = START
    else:
        letzter = hist.zeitpunkt.max().date()
        start = max(START, min(heute - timedelta(days=10), letzter))
    neu = hole_wetter(start, bis)
    alles = pd.concat([neu, hist], ignore_index=True)
    alles["_k"] = alles.zeitpunkt.dt.tz_convert("UTC")
    alles = alles.drop_duplicates("_k", keep="first").sort_values("_k").drop(columns="_k").reset_index(drop=True)
    alles.to_csv(pfade.statisch() / "wetter_stunden.csv.gz", index=False)
    return alles
