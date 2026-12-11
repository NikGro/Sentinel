"""Auswertung der Vorhersage fuer die Lagevoraussicht in Sentinel.

Gleiche Rechnung wie die fruehere Streamlit-Ansicht „Lagebild“: Durchschnitt (wie hoch ist die Lage im Zeitraum
insgesamt) oder Spitzenstunden (in welcher einzelnen Stunde ist sie am hoechsten). Ergebnis je Kachel: Titel und
Notiz in Klartext, Faktor und Farbe, damit Sentinel sie als Flaechen auf die Karte legt.
"""
import json
from datetime import date, datetime
from pathlib import Path

import numpy as np
import pandas as pd

from . import pfade

WOCHENTAGE = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
# Farbverlauf wie in Argus Predict (hell = knapp ueber der Schwelle, dunkelrot = Spitze).
HITZE = [(0.0, "#ffe9bf"), (0.25, "#ffc266"), (0.5, "#ff8c3a"), (0.75, "#e5484d"), (1.0, "#8f1d3a")]
ANSICHTEN = ("durchschnitt", "spitzen")


def tag_kurz(d) -> str:
    t = pd.Timestamp(d)
    return f"{WOCHENTAGE[t.weekday()]} {t:%d.%m.}"


def wahrsch(rate):
    """Wahrscheinlichkeit fuer mindestens einen Einbruch bei erwarteter Fallzahl `rate` (Poisson)."""
    return 1.0 - np.exp(-np.asarray(rate, dtype=float))


def prozent(p) -> str:
    p = float(p) * 100
    return (f"{p:.3f}" if p < 1 else f"{p:.2f}" if p < 10 else f"{p:.1f}").replace(".", ",") + " %"


def zahl(x: float) -> str:
    return f"{x:.2f}".replace(".", ",")


def datum_zeit(s: str) -> str:
    """„2026-12-11 09:31“ -> „11.12.2026 09:31“."""
    try:
        return datetime.fromisoformat(str(s)).strftime("%d.%m.%Y %H:%M")
    except ValueError:
        return str(s)


def faktor_text(x: float) -> str:
    return f"{x:.1f}".replace(".", ",")


def farbe(wert: float, schwelle: float, maxi: float) -> str:
    """Farbe aus dem Verlauf HITZE, `schwelle` (schwaechste gezeigte Kachel) bis `maxi`. Alle gleich: kraeftigste Farbe."""
    t = 1.0 if maxi <= schwelle else min(1.0, max(0.0, (wert - schwelle) / (maxi - schwelle)))
    for (t0, c0), (t1, c1) in zip(HITZE, HITZE[1:]):
        if t <= t1:
            f = 0.0 if t1 == t0 else (t - t0) / (t1 - t0)
            a = [int(c0[i:i + 2], 16) for i in (1, 3, 5)]
            b = [int(c1[i:i + 2], 16) for i in (1, 3, 5)]
            return "#" + "".join(f"{round(x + (y - x) * f):02X}" for x, y in zip(a, b))
    return HITZE[-1][1].upper()


def _zeitfenster_text(v0: int, v1: int) -> str:
    return "ganzer Tag" if (v0, v1) == (0, 24) else f"{v0:02d}:00–{v1 % 24:02d}:00 Uhr"


def _lade(projekt: Path):
    pf = projekt / "prognose" / "prognose_stunden.csv.gz"
    info_f = projekt / "prognose" / "info.json"
    if not pf.exists() or not info_f.exists():
        return None, None
    prog = pd.read_csv(pf)
    if "fold" not in prog.columns:
        prog["fold"] = 0
    return prog, json.loads(info_f.read_text())


def fehlende_tage(projekt: Path, von: date, bis: date) -> list[str]:
    """Tage im Zeitraum, fuer die keine Vorhersage vorliegt."""
    info_f = projekt / "prognose" / "info.json"
    tage = [d.isoformat() for d in pd.date_range(von, bis).date]
    if not info_f.exists():
        return tage
    vorhanden = set(json.loads(info_f.read_text()).get("tage", []))
    return [t for t in tage if t not in vorhanden]


def auswerten(projekt: Path, von: date, bis: date, v0: int = 0, v1: int = 24, ansicht: str = "durchschnitt",
              anzahl: int = 20, jetzt: datetime | None = None) -> dict:
    """Kacheln fuer Zeitraum `von`–`bis` (Tage, einschliesslich) und Uhrzeit `v0`–`v1` (volle Stunden, Ende exklusiv)."""
    if ansicht not in ANSICHTEN:
        raise ValueError("Ansicht: durchschnitt oder spitzen")
    if bis < von:
        raise ValueError("Das Ende des Zeitraums liegt vor dem Beginn.")
    v0, v1 = max(0, min(23, int(v0))), max(1, min(24, int(v1)))
    if v1 <= v0:
        v1 = v0 + 1
    prog, pinfo = _lade(projekt)
    if prog is None:
        raise LookupError("Für dieses Projekt liegt noch keine Vorhersage vor.")
    norm = float(pinfo.get("normalrate_je_zelle_stunde") or 0)
    if norm <= 0:
        raise LookupError("Der Normalwert der Vorhersage ist 0 (keine Fälle aufbereitet).")
    zinfo = pd.read_csv(pfade.statisch() / "zellen_info.csv").set_index("zelle_id")
    tage = [d.isoformat() for d in pd.date_range(von, bis).date]
    fehlt = [t for t in tage if t not in set(prog.datum)]
    if len(fehlt) == len(tage):
        raise LookupError("Für diesen Zeitraum liegt keine Vorhersage vor.")
    rng = prog[prog.datum.isin(tage)]
    d = rng[(rng.stunde >= v0) & (rng.stunde < v1)]
    spitzen = ansicht == "spitzen"
    if spitzen:  # vergangene Stunden von heute zaehlen bei Spitzen nicht
        jetzt = jetzt or datetime.now(pfade.ZoneInfo("Europe/Berlin"))
        d = d[~((d.datum == jetzt.date().isoformat()) & (d.stunde < jetzt.hour))]
    if d.empty:
        raise LookupError("In diesem Zeitfenster liegen keine Stunden.")

    tage_da = [t for t in tage if t not in fehlt]
    zeitraum_text = tag_kurz(tage_da[0]) if len(tage_da) == 1 else f"{tag_kurz(tage_da[0])} – {tag_kurz(tage_da[-1])}"
    zeit_text = _zeitfenster_text(v0, v1)
    hinweise = []
    if fehlt:
        hinweise.append(f"Für {len(fehlt)} Tag(e) liegt keine Vorhersage vor (ab {tag_kurz(fehlt[0])}); sie fehlen in der Auswertung.")
    schlecht = [t for t in tage_da if pinfo.get("wetter_anteil_je_tag", {}).get(t, 1.0) < 1.0]
    if schlecht:
        hinweise.append(f"Für {', '.join(tag_kurz(t) for t in schlecht)} fehlt ein Teil der Wettervorhersage. Die Aussage ist dort unsicherer.")
    if pinfo.get("ferien_bis") and tage_da[-1] > pinfo["ferien_bis"]:
        hinweise.append(f"Schulferien sind nur bis {pinfo['ferien_bis']} hinterlegt, danach gilt „keine Ferien“.")
    if projekt.name == "test_synthetisch":
        hinweise.append("Testbetrieb mit synthetischen Daten. Kein Einsatz für reale Entscheidungen.")
    bis_txt = str(pinfo.get("trainiert_bis", ""))[:10]
    try:
        bis_txt = date.fromisoformat(bis_txt).strftime("%d.%m.%Y")
    except ValueError:
        pass
    stand = f"Vorhersage vom {datum_zeit(pinfo.get('erzeugt', ''))}, Modell bis {bis_txt}"
    erklaerung = ("Wahrscheinlichkeit = Modell-Schätzung, dass in der Kachel im Zeitfenster mindestens ein Einbruch geschieht. "
                  "Faktor 1,0 = durchschnittliche Kachel in einer durchschnittlichen Stunde der letzten 365 Tage.")

    zellen = []
    if not spitzen:
        nh = d.groupby(["datum", "stunde", "fold"]).ngroups
        f = (d.groupby("zelle_id").rate.sum() / (norm * nh)).rename("faktor").to_frame()
        f["erwartet"] = d.groupby("zelle_id").rate.sum()
        f["rang"] = f.faktor.rank(ascending=False, method="first").astype(int)
        f = f.join(zinfo[["ortsteil"]])
        n_alle = len(f)
        n_zeige = max(1, min(int(anzahl), n_alle))
        z = f[f.rang <= n_zeige].sort_values("rang")
        schwelle, maxi = float(z.faktor.min()), float(z.faktor.max())
        for zelle_id, r in z.iterrows():
            ortsteil = r.ortsteil if isinstance(r.ortsteil, str) else "Kachel"
            zellen.append({
                "zelleId": zelle_id,
                "rang": int(r.rang),
                "faktor": round(float(r.faktor), 3),
                "farbe": farbe(float(r.faktor), schwelle, maxi),
                "titel": f"{int(r.rang)}. {ortsteil}",
                "notiz": "\n".join([
                    f"Rang {int(r.rang)} von {n_alle} · {zeitraum_text}, {zeit_text}",
                    f"Wahrscheinlichkeit {prozent(wahrsch(r.erwartet))} (mind. 1 Einbruch im Zeitfenster)",
                    f"Faktor {faktor_text(r.faktor)}-fach über Normal",
                    stand,
                ]),
            })
        erwartet = float(d.rate.sum())
        zusammenfassung = (f"{n_zeige} von {n_alle} Kacheln · {zeitraum_text}, {zeit_text} · erwartete Einbrüche "
                           f"{zahl(erwartet)} (normal {zahl(norm * n_alle * nh)})")
    else:
        e = d.assign(faktor=d.rate / norm).sort_values("faktor", ascending=False).drop_duplicates(["zelle_id", "datum"]).reset_index(drop=True)
        e["rang"] = e.index + 1
        e = e.join(zinfo[["ortsteil"]], on="zelle_id")
        e["wann"] = [f"{tag_kurz(dd)} {h:02d}–{(h + 1) % 24:02d} Uhr" for dd, h in zip(e.datum, e.stunde)]
        n_alle = len(e)
        n_zeige = max(1, min(int(anzahl), n_alle))
        z_e = e.head(n_zeige)
        schwelle, maxi = float(z_e.faktor.min()), float(z_e.faktor.max())
        for zelle_id, g in z_e.groupby("zelle_id", sort=False):
            beste = g.iloc[0]
            ortsteil = beste.ortsteil if isinstance(beste.ortsteil, str) else "Kachel"
            weitere = len(g) - 1
            zeilen = [f"{ortsteil} · Highlight Rang {int(beste.rang)} von {n_zeige}"]
            zeilen += [f"{w} · {prozent(wahrsch(q))} · Faktor {faktor_text(x)}" for w, q, x in zip(g.wann, g.rate, g.faktor)]
            zeilen.append(stand)
            zellen.append({
                "zelleId": zelle_id,
                "rang": int(beste.rang),
                "faktor": round(float(beste.faktor), 3),
                "farbe": farbe(float(beste.faktor), schwelle, maxi),
                # Wie die Beschriftung in der Kachel: Wann und Wahrscheinlichkeit der Spitzenstunde.
                "titel": f"{beste.wann} · {prozent(wahrsch(beste.rate))}" + (f" (+{weitere})" if weitere else ""),
                "notiz": "\n".join(zeilen),
            })
        zusammenfassung = (f"Spitzenwert {faktor_text(maxi)}-fach · {z_e.iloc[0].wann} · {n_zeige} Highlights auf "
                           f"{len(zellen)} Kacheln · {zeitraum_text}, {zeit_text}")

    return {
        "projekt": projekt.name,
        "ansicht": ansicht,
        "zeitraum": zeitraum_text,
        "zeitfenster": zeit_text,
        "zusammenfassung": zusammenfassung,
        "hinweise": hinweise,
        "erklaerung": erklaerung,
        "stand": stand,
        "erzeugt": pinfo.get("erzeugt", ""),
        "zellen": zellen,
    }
