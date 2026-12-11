"""Tagesbasierte Kalender- und Licht-Features fuer die HWE-Prognose.

Eine Zeile pro Tag. Unabhaengig vom Schema der Falldaten, daher schon jetzt baubar.

Aufruf:
    python3 -I kalender_features.py --start 2021-01-01 --end 2026-12-31 --out kalender.csv

Schulferien kommen NICHT aus einer Bibliothek, sondern aus ferien_hamburg.csv
(Spalten: start,ende,name; Datum als YYYY-MM-DD). Die Datei muss mit den
offiziellen Terminen der Hamburger Schulbehoerde befuellt werden. Fehlt sie,
bleiben die Ferien-Spalten leer und das Skript warnt.
"""
import argparse
import sys
from datetime import date, datetime, time, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

import holidays
import pandas as pd
from astral import LocationInfo, moon
from astral.sun import dusk, sun

TZ = ZoneInfo("Europe/Berlin")
# Hamburg Stadtmitte als Standard. Innerhalb eines Reviers aendern sich die
# Sonnenzeiten nur um Sekunden, genauer muss das nicht sein.
DEFAULT_LAT, DEFAULT_LON = 53.55, 10.00

# Typisches Dämmerungs-Zeitfenster fuer Wohnungseinbruch (lokale Uhrzeit)
FENSTER_START, FENSTER_ENDE = time(16, 0), time(22, 0)


def minuten_nach(grenze: datetime, tag: date) -> int:
    """Minuten des Fensters 16-22 Uhr, die nach 'grenze' liegen."""
    f_start = datetime.combine(tag, FENSTER_START, tzinfo=TZ)
    f_ende = datetime.combine(tag, FENSTER_ENDE, tzinfo=TZ)
    beginn = max(f_start, grenze)
    return max(0, int((f_ende - beginn).total_seconds() // 60))


def lade_ferien(pfad: Path, tage: pd.DatetimeIndex) -> pd.Series | None:
    if not pfad.exists():
        print(f"WARNUNG: {pfad} fehlt, Ferien-Spalte bleibt leer.", file=sys.stderr)
        return None
    df = pd.read_csv(pfad, parse_dates=["start", "ende"])
    ferien = pd.Series(False, index=tage)
    for _, r in df.iterrows():
        ferien[(tage >= r["start"]) & (tage <= r["ende"])] = True
    return ferien


def baue_tabelle(start: date, ende: date, lat: float, lon: float, ferien_datei: Path) -> pd.DataFrame:
    ort = LocationInfo("Ort", "Deutschland", "Europe/Berlin", lat, lon)
    feiertage = holidays.Germany(subdiv="HH", years=range(start.year - 1, ende.year + 2))

    zeilen = []
    tag = start
    while tag <= ende:
        s = sun(ort.observer, date=tag, tzinfo=TZ)
        sonnenuntergang = s["sunset"]
        buergerlich_dunkel = dusk(ort.observer, date=tag, tzinfo=TZ, depression=6)
        zeilen.append(
            {
                "datum": pd.Timestamp(tag),
                "wochentag": tag.weekday(),  # 0 = Montag
                "ist_wochenende": tag.weekday() >= 5,
                "monat": tag.month,
                "tag_im_jahr": tag.timetuple().tm_yday,
                "ist_feiertag": tag in feiertage,
                "feiertag_name": feiertage.get(tag, ""),
                "sonnenaufgang": s["sunrise"].strftime("%H:%M"),
                "sonnenuntergang": sonnenuntergang.strftime("%H:%M"),
                "dunkel_ab": buergerlich_dunkel.strftime("%H:%M"),
                "tageslicht_min": int((s["sunset"] - s["sunrise"]).total_seconds() // 60),
                # Anteil des Fensters 16-22 Uhr ohne Tageslicht bzw. voellig dunkel
                "fenster_ohne_sonne_min": minuten_nach(sonnenuntergang, tag),
                "fenster_dunkel_min": minuten_nach(buergerlich_dunkel, tag),
                "mondphase": round(moon.phase(tag), 1),  # 0..27.99, 14 = Vollmond
            }
        )
        tag += timedelta(days=1)

    df = pd.DataFrame(zeilen).set_index("datum")

    # Brueckentage: Freitag nach Donnerstags-Feiertag, Montag vor Dienstags-Feiertag
    vortag = df["ist_feiertag"].shift(1, fill_value=False)
    folgetag = df["ist_feiertag"].shift(-1, fill_value=False)
    df["ist_brueckentag"] = ((df["wochentag"] == 4) & vortag) | ((df["wochentag"] == 0) & folgetag)
    df["ist_brueckentag"] &= ~df["ist_feiertag"]

    ferien = lade_ferien(ferien_datei, df.index)
    df["ist_schulferien"] = ferien if ferien is not None else pd.NA

    return df.reset_index()


def baue_stundentabelle(tage: pd.DataFrame, lat: float, lon: float) -> pd.DataFrame:
    """Eine Zeile pro lokaler Stunde mit exaktem Sonnenstand.

    Sonnenhoehe wird fuer die Stundenmitte berechnet. Zeitumstellung ist
    sauber abgedeckt (23 bzw. 25 Stunden an den Umstelltagen).
    Phasen: tag (Sonne ueber Horizont), daemmerung (bis 6 Grad darunter), dunkel.
    """
    import numpy as np
    from astral.sun import elevation

    beobachter = LocationInfo("Ort", "Deutschland", "Europe/Berlin", lat, lon).observer
    beginn = pd.Timestamp(tage["datum"].min())
    ende = pd.Timestamp(tage["datum"].max()) + pd.Timedelta(days=1)
    idx = pd.date_range(beginn, ende, freq="h", tz="Europe/Berlin", inclusive="left")

    hoehe = [elevation(beobachter, (t + pd.Timedelta(minutes=30)).to_pydatetime()) for t in idx]
    st = pd.DataFrame(
        {
            "zeitpunkt": idx,
            "datum": idx.normalize().tz_localize(None),
            "stunde": idx.hour,
            "sonnenhoehe": np.round(hoehe, 2),
        }
    )
    st["phase"] = np.select([st["sonnenhoehe"] >= -0.833, st["sonnenhoehe"] >= -6], ["tag", "daemmerung"], "dunkel")
    st["ist_dunkel"] = st["phase"] == "dunkel"

    tagesmerkmale = tage.drop(
        columns=["sonnenaufgang", "sonnenuntergang", "dunkel_ab", "fenster_ohne_sonne_min", "fenster_dunkel_min"]
    )
    tagesmerkmale["datum"] = pd.to_datetime(tagesmerkmale["datum"])
    return st.merge(tagesmerkmale, on="datum", how="left")


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--stunden-out", default=None, help="zusaetzlich Stundentabelle schreiben")
    p.add_argument("--start", default="2021-01-01")
    p.add_argument("--end", default="2026-12-31")
    p.add_argument("--lat", type=float, default=DEFAULT_LAT)
    p.add_argument("--lon", type=float, default=DEFAULT_LON)
    p.add_argument("--ferien", default="ferien_hamburg.csv")
    p.add_argument("--out", default="kalender.csv")
    a = p.parse_args()

    df = baue_tabelle(date.fromisoformat(a.start), date.fromisoformat(a.end), a.lat, a.lon, Path(a.ferien))
    df.to_csv(a.out, index=False)
    print(f"{len(df)} Tage geschrieben nach {a.out}")
    if a.stunden_out:
        h = baue_stundentabelle(df, a.lat, a.lon)
        h.to_csv(a.stunden_out, index=False)
        print(f"{len(h)} Stunden geschrieben nach {a.stunden_out}")


if __name__ == "__main__":
    main()


def kalender_stunden(start: date, ende: date, ferien_datei, lat: float = DEFAULT_LAT, lon: float = DEFAULT_LON) -> pd.DataFrame:
    """Stundentabelle (Kalender, Sonnenstand, Ferien) von start bis ende (einschliesslich)."""
    tage = baue_tabelle(start, ende, lat, lon, Path(ferien_datei))
    return baue_stundentabelle(tage, lat, lon)
