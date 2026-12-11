"""LightGBM (Poisson): automatische Suche nach dem besten Modell (Optuna + Early Stopping), Weitertrainieren, Rueckblick-Test.
Die Merkmalsgruppen sind fest; nur die Bauweise des Modells wird gesucht."""
import json
import time
from datetime import date, datetime, timedelta
from pathlib import Path

import lightgbm as lgb
import numpy as np
import pandas as pd

from . import bewertung, pfade, wetter
from .merkmale import Merkmale

META = ["zelle_idx", "zeitpunkt_utc", "datum", "y", "gewicht_stichprobe"]
PARAMS = dict(objective="poisson", learning_rate=0.05, num_leaves=15, min_data_in_leaf=100, feature_fraction=0.8,
              bagging_fraction=0.8, bagging_freq=1, lambda_l2=10.0, verbose=-1, num_threads=0, seed=3)
RUNDEN = 400

GRUPPEN = {
    "Zeit & Kalender": ["stunde", "wochentag", "monat", "ist_feiertag", "ist_brueckentag", "ist_schulferien"],
    "Licht (Sonne)": ["sonnenhoehe", "phase", "ist_dunkel", "tageslicht_min"],
    "Mondlicht": ["mondphase", "mond_hoehe", "mond_beleuchtet", "nachthelligkeit"],
    "Wetter": ["temperatur_c", "niederschlag_mm", "bewoelkung_prozent", "sonnenschein_min", "wind_kmh", "luftfeuchte_prozent"],
    "Bevoelkerung & Gebaeude (Zensus)": ["flaeche_anteil", "einwohner", "gebaeude", "efh", "zfh", "mfh", "gebaeude_bis1949", "gebaeude_ab1990",
                                          "einwohner_pro_km2", "anteil_efh", "anteil_zfh", "anteil_mfh", "anteil_efh_zfh", "anteil_alt_bis1949"],
    "Altersstruktur & Haushalte": ["anteil_unter18", "anteil_18_29", "anteil_30_49", "anteil_50_64", "anteil_65plus", "durchschnittsalter",
                                    "hh_groesse", "wohnflaeche_je_bew_m2", "eigentuemerquote_prozent"],
    "Wohlstand (Bodenrichtwert, Miete)": ["brw_eur_m2", "brw_abdeckung", "nettokaltmiete_eur_m2"],
    "Strassen & Erreichbarkeit": ["dist_autobahnauffahrt_m", "dist_hauptstrasse_m", "strassen_km", "n_sackgassen"],
    "Umfeld (Wald, Schulen, Gewerbe)": ["wald_anteil", "dist_wald_m", "gewerbe_anteil", "dist_schule_m", "dist_einkaufszentrum_m"],
    "OePNV": ["dist_bahn_m", "n_halt_bahn", "dist_bus_m", "n_halt_bus", "abf_bahn", "abf_bus"],
    "Verlauf (Near-Repeat, Hotspot)": ["fall_zelle_7d", "fall_zelle_28d", "fall_zelle_90d", "fall_zelle_365d", "fall_nachbar_7d",
                                         "fall_nachbar_28d", "fall_nachbar_90d", "fall_revier_90d", "fall_revier_365d"],
}


def merkmale_fuer(gruppen) -> list[str]:
    gruppen = list(GRUPPEN) if gruppen is None else gruppen
    return [c for g in gruppen for c in GRUPPEN[g]]


def _info_lesen(projekt: Path) -> dict:
    p = projekt / "modell" / "modell_info.json"
    return json.loads(p.read_text()) if p.exists() else {}


def _speichern(projekt: Path, model: lgb.Booster, info: dict, art: str, M: Merkmale):
    md = projekt / "modell"
    md.mkdir(exist_ok=True)
    model.save_model(str(md / "modell_endstand.txt"))
    ende = pd.Timestamp(M.t_utc.iloc[min(max(M.daten_bis_idx - M.ti[0], 1), M.nk) - 1]).tz_convert("Europe/Berlin")
    info.update({"trainiert_bis": str(ende), "n_faelle": int(M.n_faelle), "erstellt": datetime.now().strftime("%Y-%m-%d %H:%M")})
    info.setdefault("historie", []).append({"zeit": info["erstellt"], "art": art, "faelle": int(M.n_faelle)})
    (md / "modell_info.json").write_text(json.dumps(info, ensure_ascii=False, indent=1))
    imp = pd.Series(model.feature_importance("gain"), index=info["merkmale"]).sort_values(ascending=False)
    (imp / imp.sum() * 100).round(1).to_csv(md / "merkmal_wichtigkeit.csv", header=["prozent"])


def _kontext(projekt: Path, log) -> Merkmale:
    log("Wetter aktualisieren ...")
    wetter.aktualisiere(pfade.heute() + timedelta(days=1))
    log("Merkmale bauen ...")
    return Merkmale(projekt, pfade.heute() + timedelta(days=1))


GEDULD_STANDARD = 15       # Vorschlag fuer den Qualitaetsstopp (ab Werk ist kein Stopp aktiv)
ZEIT_STANDARD_MIN = 60     # Vorschlag fuer den Zeitstopp
MIN_VERBESSERUNG = 5e-4    # relativ: weniger zaehlt nicht als Verbesserung
HWZ = [0, 1, 2, 4]         # Halbwertszeit der Jahresgewichtung in Jahren (0 = alle Jahre gleich)
WEITER_MIN = 10            # Weitertrainieren: mindestens so viele Runden mit den neuen Daten ...
WEITER_TOLERANZ = 0.01     # ... solange der Pruefwert hoechstens 1 % schlechter wird
LUECKE = 7 * 24            # Pufferzeit zwischen Lern-, Pruef- und Testblock (Stunden)


def _ts(M, i):
    t = pd.Timestamp(M.t_utc.iloc[int(i)])
    return t.tz_localize("UTC") if t.tzinfo is None else t.tz_convert("UTC")


def _grenzen(M):
    """Zeitliche Dreiteilung: Lernen | Pruefen (Auswahl, Early Stopping) | Abschlusstest (nie bei der Suche gesehen)."""
    ende = int(M.daten_bis_idx - M.ti[0])
    test_h = min(8760, int(0.25 * ende))
    val_h = min(4380, int(0.15 * ende))
    lo_t = ende - test_h
    lo_v = lo_t - LUECKE - val_h
    return ende, lo_t, lo_v


def _gewichte(df, zeit, hwz):
    w = df.gewicht_stichprobe.to_numpy(dtype=np.float64)
    if hwz and len(df):
        alter_j = ((zeit.max() - zeit) / pd.Timedelta(days=365.25)).to_numpy()
        w = w * 0.5 ** (alter_j / hwz)
    return w


def _fit(df, zeit, feats, params, hwz, runden):
    X = df[feats].to_numpy(dtype=np.float32)
    return lgb.train(params, lgb.Dataset(X, df.y.values, weight=_gewichte(df, zeit, hwz), feature_name=feats), runden)


def _jobdir() -> Path:
    d = pfade.daten() / "jobs"
    d.mkdir(parents=True, exist_ok=True)
    return d


def _json_lesen(f: Path) -> dict:
    try:
        return json.loads(f.read_text())
    except (OSError, ValueError):
        return {}


def _json_schreiben(f: Path, d: dict):
    tmp = f.with_suffix(".tmp")
    tmp.write_text(json.dumps(d))
    tmp.replace(f)


def steuerung_lesen(name: str) -> dict:
    """Stopp-Regeln des laufenden Trainings (von der Oberflaeche waehrend des Laufs aenderbar)."""
    return _json_lesen(_jobdir() / f"steuerung_{name}.json")


def steuerung_setzen(name: str, **kw):
    d = steuerung_lesen(name)
    d.update(kw)
    _json_schreiben(_jobdir() / f"steuerung_{name}.json", d)


def live_lesen(name: str) -> dict:
    """Live-Stand des laufenden Trainings fuer die Oberflaeche."""
    return _json_lesen(_jobdir() / f"live_{name}.json")


def _suche(df, zeit, feats, M, name, log):
    """Optuna-Suche: gelernt wird auf dem Lernblock, gewaehlt wird nach der Poisson-Abweichung auf dem Pruefblock.
    Stopp-Regeln (Handstopp, Zeit, Qualitaet) werden laufend aus der Steuerungsdatei gelesen."""
    import optuna
    optuna.logging.set_verbosity(optuna.logging.WARNING)
    ende, lo_t, lo_v = _grenzen(M)
    t_val0, t_test0 = _ts(M, lo_v), _ts(M, lo_t - LUECKE)
    tr = (zeit < t_val0 - pd.Timedelta(hours=LUECKE)).to_numpy()
    va = ((zeit >= t_val0) & (zeit < t_test0)).to_numpy()
    if df.y[tr].sum() < 30 or df.y[va].sum() < 10:
        raise ValueError("Zu wenige Faelle fuer eine ehrliche Pruefung (Lern-/Pruefblock). Mehr Faelle importieren oder laenger Daten sammeln.")
    log(f"Aufteilung: Lernen {tr.sum():,} Zeilen ({df.y[tr].sum():.0f} Faelle), Pruefen {va.sum():,} Zeilen ({df.y[va].sum():.0f} Faelle), "
        f"danach Abschlusstest {_ts(M, lo_t):%Y-%m-%d} bis {_ts(M, ende - 1):%Y-%m-%d}.")
    Xtr = df.loc[tr, feats].to_numpy(dtype=np.float32)
    Xva = df.loc[va, feats].to_numpy(dtype=np.float32)
    dtr = lgb.Dataset(Xtr, df.y.values[tr], weight=df.gewicht_stichprobe.values[tr], feature_name=feats, params={"feature_pre_filter": False}, free_raw_data=False)
    dva = lgb.Dataset(Xva, df.y.values[va], weight=df.gewicht_stichprobe.values[va], feature_name=feats, reference=dtr, free_raw_data=False)
    zeit_tr = zeit[tr]
    gew = {h: _gewichte(df[tr], zeit_tr, h).astype(np.float32) for h in HWZ}
    start = time.time()
    verlauf, bester_iter = [], {}
    stand = {"best": None}
    z = {"runden_fertig": 0, "runde": 0, "versuch": 1, "letzt": 0.0, "grund": "", "kurve": [], "trial_min": None}
    live_f = _jobdir() / f"live_{name}.json"

    def regeln():
        r = {"geduld": None, "min_verb": MIN_VERBESSERUNG, "minuten": None, "stop": False}  # ab Werk: kein Stopp
        r.update(steuerung_lesen(name))
        return r

    def seit_verbesserung(r):
        best, seit = None, 0
        for v in (x["wert"] for x in verlauf):
            if best is None or v < best * (1 - r["min_verb"]):
                seit = 0
            else:
                seit += 1
            best = v if best is None else min(best, v)
        return seit

    def live(phase="suche", **kw):
        r = regeln()
        basis = verlauf[0]["wert"] if verlauf else None
        d = {"phase": phase, "start": start, "aktualisiert": time.time(), "versuch": z["versuch"], "runde": z["runde"],
             "runden_gesamt": z["runden_fertig"] + z["runde"], "fertige_versuche": len(verlauf), "regeln": r,
             "seit": seit_verbesserung(r) if verlauf else 0, "grund": z["grund"], "kurve": z["kurve"],
             "verlauf": [{"min": round(x["sekunden"] / 60, 2), "verb": round(100 * (basis - x["bester"]) / basis, 3)} for x in verlauf] if basis else []}
        d.update(kw)
        _json_schreiben(live_f, d)

    def stopp_grund():
        """Gibt den Grund zurueck, wenn die Suche enden soll (erst nach dem ersten fertigen Versuch)."""
        if not verlauf:
            return ""
        r = regeln()
        if r.get("stop"):
            return "von Hand beendet"
        if r["minuten"] is not None and (time.time() - start) / 60 >= r["minuten"]:
            return f"Zeitstopp nach {r['minuten']:g} Minuten"
        if r["geduld"] is not None and seit_verbesserung(r) >= r["geduld"]:
            return f"Qualitaetsstopp: seit {r['geduld']} Versuchen weniger als {r['min_verb'] * 100:g} % Verbesserung"
        return ""

    def beobachter(env):
        z["runde"] = env.iteration + 1
        if time.time() - z["letzt"] < 1.0:
            return
        z["letzt"] = time.time()
        if env.evaluation_result_list and env.iteration >= 20:  # Fortschrittskurve: bester Pruefwert bisher (inkl. laufendem Versuch)
            v = float(env.evaluation_result_list[0][2])
            z["trial_min"] = v if z["trial_min"] is None else min(z["trial_min"], v)
            bis = z["trial_min"] if stand["best"] is None else min(stand["best"], z["trial_min"])
            z["kurve"].append([round((time.time() - start) / 60, 3), bis])
            if len(z["kurve"]) > 500:
                z["kurve"][:] = z["kurve"][::2]
        live()
        g = stopp_grund()
        if g and "Qualitaet" not in g:  # Hand- und Zeitstopp wirken sofort, Qualitaet erst nach einem Versuch
            z["grund"] = g
            raise optuna.TrialPruned()

    def ziel(trial):
        hwz = trial.suggest_categorical("hwz", HWZ)
        p = dict(PARAMS,
                 learning_rate=trial.suggest_float("learning_rate", 0.02, 0.1, log=True),
                 num_leaves=trial.suggest_int("num_leaves", 4, 63, log=True),
                 min_data_in_leaf=trial.suggest_int("min_data_in_leaf", 20, 500, log=True),
                 feature_fraction=trial.suggest_float("feature_fraction", 0.5, 1.0),
                 bagging_fraction=trial.suggest_float("bagging_fraction", 0.5, 1.0),
                 lambda_l2=trial.suggest_float("lambda_l2", 0.1, 100.0, log=True), metric="poisson")
        dtr.set_weight(gew[hwz])
        z["versuch"], z["runde"], z["trial_min"] = trial.number + 1, 0, None
        rec = {}
        try:
            lgb.train(p, dtr, 3000, valid_sets=[dva], valid_names=["v"],
                      callbacks=[lgb.early_stopping(50, verbose=False), lgb.record_evaluation(rec), beobachter])
        finally:
            z["runden_fertig"] += z["runde"]
            z["runde"] = 0
        werte = rec["v"]["poisson"]
        bester_iter[trial.number] = int(np.argmin(werte)) + 1
        return float(min(werte))

    study = optuna.create_study(direction="minimize", sampler=optuna.samplers.TPESampler(seed=3, n_startup_trials=8))
    study.enqueue_trial({"hwz": 0, "learning_rate": 0.05, "num_leaves": 15, "min_data_in_leaf": 100, "feature_fraction": 0.8, "bagging_fraction": 0.8, "lambda_l2": 10.0})
    def nach_versuch(st, tri):
        if tri.state == optuna.trial.TrialState.COMPLETE:
            v = tri.value
            stand["best"] = v if stand["best"] is None else min(stand["best"], v)
            verlauf.append({"versuch": tri.number + 1, "sekunden": round(time.time() - start, 1), "wert": v, "bester": stand["best"]})
            basis = verlauf[0]["wert"]
            log(f"Versuch {tri.number + 1}: Pruefwert {v:.6f} (bisher bester {stand['best']:.6f}, {100 * (basis - stand['best']) / basis:+.2f} % gegenueber Startmodell), "
                f"{seit_verbesserung(regeln())} Versuche ohne Verbesserung")
        g = stopp_grund() or z["grund"]
        live()
        if g:
            z["grund"] = g
            log(f"Suche beendet: {g}.")
            st.stop()

    live()
    study.optimize(ziel, callbacks=[nach_versuch], gc_after_trial=True)
    b = study.best_trial
    p = dict(PARAMS, **{k: v for k, v in b.params.items() if k != "hwz"})
    dauer = round((time.time() - start) / 60, 1)
    live("abschlusstest", grund=z["grund"] or "Suche abgeschlossen")
    return p, b.params["hwz"], bester_iter[b.number], verlauf, dauer, live


def _ruecktest(M, df, zeit, feats, params, hwz, runden, log):
    """Abschlusstest: nur mit Daten vor dem Testblock lernen, Treffer in den top-5-%-Kacheln je Tag/Nacht auf dem Testblock."""
    ende, lo_t, _ = _grenzen(M)
    bis = _ts(M, lo_t - LUECKE)
    tr = (zeit < bis).to_numpy()
    model = _fit(df[tr], zeit[tr], feats, params, hwz, runden)
    langfr = df[tr].groupby("zelle_idx").y.sum()
    test = M.voll(lo_t, ende)
    k = int(np.ceil(0.05 * M.nc))
    sl = test.zelle_idx.map(langfr).fillna(0).values
    scores = {
        "Zufall": np.random.default_rng(1).random(len(test)),
        "Langfristig haeufig": sl,
        "Letzte 365 Tage": test.fall_zelle_365d.values + 1e-6 * sl,
        "Letzte 90 Tage": test.fall_zelle_90d.values + 1e-6 * sl,
        "Modell": model.predict(test[feats].to_numpy(dtype=np.float32)),
    }
    test["stunde"] = test.stunde.astype(int)
    out = {"zeitraum": f"{str(M.t_utc.iloc[lo_t])[:10]} bis {str(M.t_utc.iloc[ende - 1])[:10]}", "faelle_im_test": round(float(test.y.sum()), 1),
           "top_anteil": 0.05, "erstellt": datetime.now().strftime("%Y-%m-%d %H:%M")}
    res = {}
    for n, sc in scores.items():
        r = bewertung.trefferquote(test, sc, k)
        q, ci = bewertung.ci_quote(r)
        res[n] = {"treffer": round(float(q), 4), "ci95": [round(float(ci[0]), 4), round(float(ci[1]), 4)]}
        log(f"  {n}: {q:.1%} ({ci[0]:.1%} - {ci[1]:.1%})")
    out["ergebnisse"] = res
    return out


def live_phase(name: str, phase: str, **kw):
    """Schritt der Trainingskette (import, aufbereiten, ergaenzen ...) fuer die Oberflaeche."""
    _json_schreiben(_jobdir() / f"live_{name}.json", {"phase": phase, "start": time.time(), "aktualisiert": time.time(), **kw})


def live_loeschen(name: str):
    """Alten Live-Stand und alte Stopp-Regeln vor einem neuen Lauf entfernen."""
    for f in (f"live_{name}.json", f"steuerung_{name}.json"):
        (_jobdir() / f).unlink(missing_ok=True)


def trainiere_neu(projekt: Path, minuten=None, geduld=None, verbesserung=MIN_VERBESSERUNG * 100, log=print) -> dict:
    """Automatisch das beste Modell suchen und mit allen Daten fertig trainieren. Die Suche endet durch Handstopp, Zeitstopp oder Qualitaetsstopp
    (Regeln jederzeit aenderbar ueber steuerung_setzen)."""
    name = projekt.name
    live_phase(name, "vorbereiten")
    _json_schreiben(_jobdir() / f"steuerung_{name}.json", {"geduld": None if geduld is None else int(geduld), "min_verb": float(verbesserung) / 100,
                                                                "minuten": None if minuten is None else float(minuten), "stop": False})
    M = _kontext(projekt, log)
    if M.n_faelle == 0:
        raise ValueError("Keine aufbereiteten Faelle vorhanden. Erst Faelle importieren und aufbereiten.")
    feats = merkmale_fuer(None)
    log(f"Trainingstabelle bauen ({M.n_faelle} Faelle, {len(feats)} Merkmale) ...")
    df = M.training().reset_index(drop=True)
    zeit = pd.to_datetime(df.zeitpunkt_utc, utc=True)
    log("Suche nach dem besten Modell ...")
    params, hwz, iters, verlauf, dauer, live = _suche(df, zeit, feats, M, name, log)
    runden = max(20, int(iters * 1.1))
    log(f"Gewinner: {runden} Runden, Jahresgewichtung {'aus' if not hwz else f'Halbwertszeit {hwz} J.'}, "
        f"{params['num_leaves']} Blaetter, Lerntempo {params['learning_rate']:.3f}. Abschlusstest auf ungesehenen Daten ...")
    rueck = _ruecktest(M, df, zeit, feats, params, hwz, runden, log)
    md = projekt / "modell"
    md.mkdir(exist_ok=True)
    (md / "rueckblick.json").write_text(json.dumps(rueck, ensure_ascii=False, indent=1))
    log("Endgueltiges Modell mit allen Daten trainieren ...")
    live("final")
    model = _fit(df, zeit, feats, params, hwz, runden)
    basis, best = verlauf[0]["wert"], verlauf[-1]["bester"]
    (md / "suche_verlauf.json").write_text(json.dumps({"dauer_min": dauer, "verlauf": verlauf, "kurve": live_lesen(name).get("kurve", []), "erstellt": datetime.now().strftime("%Y-%m-%d %H:%M"),
                                                         "grund": live_lesen(name).get("grund", "")}, indent=1))
    info = {"merkmale": feats, "gruppen": list(GRUPPEN), "params": params, "hwz": hwz, "runden": runden, "historie": [],
            "variante": "Jahresgewichtung aus" if not hwz else f"neuere Jahre staerker (Halbwertszeit {hwz} J.)",
            "suche": {"versuche": len(verlauf), "dauer_min": dauer, "verbesserung_prozent": round(100 * (basis - best) / basis, 2)}}
    _speichern(projekt, model, info, f"neu trainiert ({len(verlauf)} Versuche)", M)
    live("fertig")
    return _info_lesen(projekt)


def weitertrainieren(projekt: Path, log=print) -> dict:
    """Das Gewinnermodell mit den neuen Daten (letzte 12 Monate) automatisch weiter trainieren; Early Stopping an den juengsten 8 Wochen."""
    alt = _info_lesen(projekt)
    if not alt:
        raise ValueError("Kein Modell vorhanden. Erst neu trainieren.")
    M = _kontext(projekt, log)
    feats = alt["merkmale"]
    log("Trainingstabelle bauen ...")
    df = M.training().reset_index(drop=True)
    zeit = pd.to_datetime(df.zeitpunkt_utc, utc=True)
    ende = int(M.daten_bis_idx - M.ti[0])
    fenster = (zeit >= _ts(M, max(ende - 8760, 0))).to_numpy()
    df, zeit = df[fenster].reset_index(drop=True), zeit[fenster].reset_index(drop=True)
    grenze = _ts(M, ende - 8 * 7 * 24)
    tr = (zeit < grenze - pd.Timedelta(hours=LUECKE)).to_numpy()
    va = (zeit >= grenze).to_numpy()
    alt_pfad = str(projekt / "modell" / "modell_endstand.txt")
    n0 = lgb.Booster(model_file=alt_pfad).current_iteration()
    p = dict(alt.get("params", PARAMS), learning_rate=0.03, metric="poisson")
    hwz = alt.get("hwz", 0)

    def ds(m, ref=None):
        return lgb.Dataset(df.loc[m, feats].to_numpy(dtype=np.float32), df.y.values[m], weight=_gewichte(df[m], zeit[m], hwz) if ref is None else df.gewicht_stichprobe.values[m],
                           feature_name=feats, reference=ref)
    dtr = ds(tr)
    log(f"Weitertraining: {tr.sum():,} Lernzeilen, {va.sum():,} Pruefzeilen (juengste 8 Wochen), bisher {n0} Runden ...")
    rec = {}
    m1 = lgb.train(p, dtr, 300, valid_sets=[ds(va, dtr)], valid_names=["v"], init_model=alt_pfad,
                   callbacks=[lgb.early_stopping(20, verbose=False), lgb.record_evaluation(rec)])
    werte = rec["v"]["poisson"]
    best = int(np.argmin(werte))  # Anzahl zusaetzlicher Runden mit dem besten Pruefwert (0 = keine)
    # Der neueste Datenbestand soll immer ins Modell eingehen, auch ohne messbare Verbesserung: mindestens
    # WEITER_MIN Runden, solange der Pruefwert dabei nicht spuerbar schlechter wird (WEITER_TOLERANZ).
    erlaubt = [i for i, w in enumerate(werte) if w <= werte[0] * (1 + WEITER_TOLERANZ)]
    neu = max(best, min(WEITER_MIN, max(erlaubt)))
    log(f"Pruefwert vorher {werte[0]:.6f}, bester nach {best} zusaetzlichen Runden: {min(werte):.6f}; "
        f"uebernommen werden {neu} Runden mit dem neuesten Datenbestand")
    if neu == 0:
        # Jede weitere Runde verschlechtert den Pruefwert: Modell unveraendert, aber Datenstand vermerken
        # (die Vorhersage rechnet ohnehin mit den neuesten Faellen, z. B. fuer Near-Repeat).
        log("Weitere Runden haetten das Modell verschlechtert; Modell unveraendert, Datenstand aktualisiert.")
        _speichern(projekt, lgb.Booster(model_file=alt_pfad), alt, "Datenstand aktualisiert (Modell unverändert)", M)
        return _info_lesen(projekt)
    gesamt = lgb.train(p, lgb.Dataset(df[feats].to_numpy(dtype=np.float32), df.y.values, weight=_gewichte(df, zeit, hwz), feature_name=feats),
                       neu, init_model=alt_pfad)
    alt["runden"] = int(alt.get("runden", RUNDEN)) + neu
    _speichern(projekt, gesamt, alt, f"weitertrainiert (+{neu} Runden)", M)
    return _info_lesen(projekt)


def rueckblick(projekt: Path, log=print) -> dict:
    """Ehrlicher Test auf dem Abschlussblock: nur mit Daten davor trainieren (mit den Einstellungen des Gewinnermodells)."""
    info = _info_lesen(projekt)
    if not info:
        raise ValueError("Kein Modell vorhanden.")
    M = _kontext(projekt, log)
    log("Trainingstabelle bauen ...")
    df = M.training().reset_index(drop=True)
    zeit = pd.to_datetime(df.zeitpunkt_utc, utc=True)
    out = _ruecktest(M, df, zeit, info["merkmale"], info.get("params", PARAMS), info.get("hwz", 0), int(info.get("runden", RUNDEN)), log)
    (projekt / "modell" / "rueckblick.json").write_text(json.dumps(out, ensure_ascii=False, indent=1))
    return out
