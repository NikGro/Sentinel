"""Vorhersage: Wetter aktualisieren, Merkmale bauen, bestehendes Modell anwenden (kein Training).

Ringspeicher: Die neue Rechnung ersetzt ab heute alles; zurueckliegende Tage der bisherigen Vorhersage bleiben
`pfade.VORRAT_TAGE` Tage erhalten (je Tag die letzte Rechnung von diesem Tag), aeltere fallen heraus.
"""
import json
from datetime import date, datetime, timedelta
from pathlib import Path

import lightgbm as lgb
import numpy as np
import pandas as pd

from . import pfade, wetter
from .merkmale import Merkmale


def mit_vorrat(datei: Path, neu: pd.DataFrame, heute: date) -> pd.DataFrame:
    """Haengt die zurueckliegenden Tage (vor heute, hoechstens VORRAT_TAGE) der bisherigen Vorhersage vor die neue."""
    if not datei.exists():
        return neu
    try:
        alt = pd.read_csv(datei)
    except (OSError, ValueError):
        return neu
    if "fold" not in alt.columns:
        alt["fold"] = 0
    erster = (heute - timedelta(days=pfade.VORRAT_TAGE)).isoformat()
    alt = alt[(alt.datum >= erster) & (alt.datum < heute.isoformat())]
    # Nur Zellen, die es noch gibt (das Gebiet kann sich mit neuen Falldaten aendern).
    alt = alt[alt.zelle_id.isin(set(neu.zelle_id))]
    return pd.concat([alt[neu.columns], neu], ignore_index=True)


def erzeuge(projekt: Path, tage: int = 10, log=print) -> dict:
    info = json.loads((projekt / "modell" / "modell_info.json").read_text())
    heute = pfade.heute()
    bis = heute + timedelta(days=tage + 1)
    log("Wetter aktualisieren (DWD-Messung + Vorhersage) ...")
    wetter.aktualisiere(bis)
    log("Merkmale bauen ...")
    M = Merkmale(projekt, bis)
    lo, hi = M.idx(pd.Timestamp(heute)), M.idx(pd.Timestamp(bis))
    df = M.voll(lo, hi, mit_ziel=False)
    log(f"Modell anwenden auf {len(df):,} Zeilen ...")
    model = lgb.Booster(model_file=str(projekt / "modell" / "modell_endstand.txt"))
    df["rate"] = model.predict(df[info["merkmale"]].to_numpy(dtype=np.float32))
    out = pd.DataFrame({"zelle_id": M.raster.zelle_id.values[df.zelle_idx], "datum": df.datum.values,
                        "stunde": df.stunde.astype(int).values, "rate": df.rate.round(9).values})
    # Zeitumstellung: Der Tag der Umstellung hat 25 Stunden, die doppelte Stunde bekommt fold=1
    out["fold"] = out.groupby(["zelle_id", "datum", "stunde"]).cumcount()
    pd_ = projekt / "prognose"
    pd_.mkdir(exist_ok=True)
    out = mit_vorrat(pd_ / "prognose_stunden.csv.gz", out, heute)
    out.to_csv(pd_ / "prognose_stunden.csv.gz", index=False)
    wetter_ok = df.groupby("datum").temperatur_c.apply(lambda s: float(s.notna().mean())).round(2).to_dict()
    meta = {"erzeugt": datetime.now().strftime("%Y-%m-%d %H:%M"), "tage": sorted(out.datum.unique().tolist()),
            "normalrate_je_zelle_stunde": M.normalrate(), "zellen": M.nc, "trainiert_bis": info.get("trainiert_bis", ""),
            "modell_variante": info.get("variante", ""), "wetter_anteil_je_tag": wetter_ok,
            "wetter_gemessen_bis": str(M.wetter_bis), "n_faelle": int(M.n_faelle),
            "ferien_bis": str(pd.read_csv(pfade.statisch() / "ferien_hamburg.csv").ende.max())}
    (pd_ / "info.json").write_text(json.dumps(meta, ensure_ascii=False, indent=1))
    log(f"Fertig: {len(out):,} Zeilen, Tage {meta['tage'][0]} bis {meta['tage'][-1]}")
    return meta
