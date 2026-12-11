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

from . import gebiet, pfade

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


def spanne_text(von: date, v0: int, bis: date, v1: int) -> str:
    """Durchgehender Zeitraum, z. B. „Fr 11.12. 20 Uhr – Sa 12.12. 6 Uhr“; ganze Tage ohne Uhrzeit."""
    if (v0, v1) == (0, 24):
        return tag_kurz(von) if von == bis else f"{tag_kurz(von)} – {tag_kurz(bis)}"
    if von == bis:
        return f"{tag_kurz(von)} {v0}–{v1} Uhr"
    return f"{tag_kurz(von)} {v0} Uhr – {tag_kurz(bis)} {v1} Uhr"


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
    """Kacheln fuer den durchgehenden Zeitraum von Tag `von` Stunde `v0` bis Tag `bis` Stunde `v1` (exklusiv)."""
    if ansicht not in ANSICHTEN:
        raise ValueError("Ansicht: durchschnitt oder spitzen")
    v0, v1 = max(0, min(23, int(v0))), max(1, min(24, int(v1)))
    if bis < von or (bis == von and v1 <= v0):
        raise ValueError("Das Ende des Zeitraums liegt vor dem Beginn.")
    prog, pinfo = _lade(projekt)
    if prog is None:
        raise LookupError("Für dieses Projekt liegt noch keine Vorhersage vor.")
    norm = float(pinfo.get("normalrate_je_zelle_stunde") or 0)
    if norm <= 0:
        raise LookupError("Der Normalwert der Vorhersage ist 0 (keine Fälle aufbereitet).")
    zinfo = pd.read_csv(gebiet.ordner(projekt) / "zellen_info.csv").set_index("zelle_id")
    tage = [d.isoformat() for d in pd.date_range(von, bis).date]
    fehlt = [t for t in tage if t not in set(prog.datum)]
    if len(fehlt) == len(tage):
        raise LookupError("Für diesen Zeitraum liegt keine Vorhersage vor.")
    rng = prog[prog.datum.isin(tage)]
    stunde_ab = (pd.to_datetime(rng.datum) - pd.Timestamp(von)).dt.days * 24 + rng.stunde
    d = rng[(stunde_ab >= v0) & (stunde_ab < (bis - von).days * 24 + v1)]
    spitzen = ansicht == "spitzen"
    if spitzen:  # schon vergangene Stunden zaehlen bei Spitzen nicht, solange der Zeitraum noch Stunden vor sich hat
        jetzt = jetzt or datetime.now(pfade.ZoneInfo("Europe/Berlin"))
        heute = jetzt.date().isoformat()
        vorbei = (d.datum < heute) | ((d.datum == heute) & (d.stunde < jetzt.hour))
        if not vorbei.all():
            d = d[~vorbei]
    if d.empty:
        raise LookupError("In diesem Zeitraum liegen keine Stunden.")

    tage_da = [t for t in tage if t not in fehlt]
    zeitraum_text = spanne_text(von, v0, bis, v1)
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
                    f"Rang {int(r.rang)} von {n_alle} · {zeitraum_text}",
                    f"Wahrscheinlichkeit {prozent(wahrsch(r.erwartet))} (mind. 1 Einbruch im Zeitfenster)",
                    f"Faktor {faktor_text(r.faktor)}-fach über Normal",
                    stand,
                ]),
            })
        erwartet = float(d.rate.sum())
        zusammenfassung = (f"{n_zeige} von {n_alle} Kacheln · {zeitraum_text} · erwartete Einbrüche "
                           f"{zahl(erwartet)} (normal {zahl(norm * n_alle * nh)})")
    else:
        # Je Kachel und Tag die staerkste Stunde; gezeigt werden die `anzahl` Kacheln mit der hoechsten Spitze.
        e = d.assign(faktor=d.rate / norm).sort_values("faktor", ascending=False).drop_duplicates(["zelle_id", "datum"]).reset_index(drop=True)
        e = e.join(zinfo[["ortsteil"]], on="zelle_id")
        e["wann"] = [f"{tag_kurz(dd)} {h:02d}–{(h + 1) % 24:02d} Uhr" for dd, h in zip(e.datum, e.stunde)]
        beste_je_zelle = e.drop_duplicates("zelle_id")
        n_alle = len(beste_je_zelle)
        n_zeige = max(1, min(int(anzahl), n_alle))
        gewaehlt = beste_je_zelle.head(n_zeige)
        schwelle, maxi = float(gewaehlt.faktor.min()), float(gewaehlt.faktor.max())
        for rang, beste in enumerate(gewaehlt.itertuples(), start=1):
            g = e[e.zelle_id == beste.zelle_id].head(3)
            ortsteil = beste.ortsteil if isinstance(beste.ortsteil, str) else "Kachel"
            zeilen = [f"Rang {rang} von {n_alle} · {zeitraum_text}", "Stärkste Stunden:"]
            zeilen += [f"{w} · {prozent(wahrsch(q))} · Faktor {faktor_text(x)}" for w, q, x in zip(g.wann, g.rate, g.faktor)]
            zeilen.append(stand)
            zellen.append({
                "zelleId": beste.zelle_id,
                "rang": rang,
                "faktor": round(float(beste.faktor), 3),
                "farbe": farbe(float(beste.faktor), schwelle, maxi),
                "titel": f"{rang}. {ortsteil} · {beste.wann if len(tage) > 1 else beste.wann.split(' ', 2)[2]}",
                "notiz": "\n".join(zeilen),
            })
        zusammenfassung = (f"{n_zeige} von {n_alle} Kacheln · Spitze {faktor_text(maxi)}-fach {gewaehlt.iloc[0].wann} · "
                           f"{zeitraum_text}")

    return {
        "projekt": projekt.name,
        "ansicht": ansicht,
        "zeitraum": zeitraum_text,
        "zusammenfassung": zusammenfassung,
        "hinweise": hinweise,
        "erklaerung": erklaerung,
        "stand": stand,
        "erzeugt": pinfo.get("erzeugt", ""),
        "zellen": zellen,
    }
