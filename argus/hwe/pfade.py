"""Pfade und Erst-Einrichtung des Datenordners (HWE_DATA, im Container /data)."""
import json
import os
import shutil
from pathlib import Path

from datetime import date, datetime
from zoneinfo import ZoneInfo

SEED = Path(__file__).resolve().parent.parent / "seed"
# Ringspeicher der Vorhersage: so viele zurueckliegende Tage bleiben auswertbar (siehe prognose.py).
VORRAT_TAGE = 28


def daten() -> Path:
    return Path(os.environ.get("HWE_DATA", str(Path.cwd() / "daten_lokal"))).resolve()


def statisch() -> Path:
    return daten() / "statisch"


def projekte_dir() -> Path:
    return daten() / "projekte"


def init() -> None:
    """Kopiert fehlende Start-Daten (seed) in den Datenordner. Vorhandenes wird nie ueberschrieben."""
    d = daten()
    (d / "jobs").mkdir(parents=True, exist_ok=True)
    (d / "statisch").mkdir(exist_ok=True)
    projekte_dir().mkdir(exist_ok=True)
    for f in (SEED / "statisch").iterdir():
        if not (d / "statisch" / f.name).exists():
            shutil.copy(f, d / "statisch" / f.name)
    # Testprojekt aus dem Seed nur bei der allerersten Einrichtung (leerer Datenordner); geloeschte Projekte kommen nie wieder
    marke = d / ".seed_projekte_fertig"
    if not marke.exists():
        if not projekt_liste():
            for p in (SEED / "projekte").iterdir():
                if p.is_dir():
                    shutil.copytree(p, projekte_dir() / p.name)
                    (projekte_dir() / p.name / "prognose").mkdir(exist_ok=True)
                    cfg = projekte_dir() / p.name / "projekt.json"
                    if not cfg.exists():
                        cfg.write_text(json.dumps({"name": p.name, "beschreibung": "Test mit synthetischen Daten"}, ensure_ascii=False))
        marke.write_text("Testprojekt wurde eingerichtet; geloeschte Projekte werden nicht wieder angelegt.\n")


def projekt(name: str) -> Path:
    p = projekte_dir() / name
    if not p.exists():
        raise FileNotFoundError(f"Projekt {name} existiert nicht")
    return p


def _sauber(name: str) -> str:
    sauber = "".join(c for c in name if c.isalnum() or c in "-_").strip()
    if not sauber:
        raise ValueError("Ungueltiger Projektname (erlaubt: Buchstaben, Ziffern, - und _)")
    return sauber


def projekt_umbenennen(alt: str, neu: str) -> str:
    """Benennt den Projektordner um (samt Name in projekt.json und Job-Dateien). Gibt den neuen Namen zurueck."""
    neu = _sauber(neu)
    p = projekt(alt)
    if neu == alt:
        raise ValueError("Der neue Name ist derselbe wie der alte.")
    if (projekte_dir() / neu).exists():
        raise FileExistsError(f"Projekt {neu} gibt es schon")
    p.rename(projekte_dir() / neu)
    cfg = projekte_dir() / neu / "projekt.json"
    d = json.loads(cfg.read_text()) if cfg.exists() else {}
    d["name"] = neu
    cfg.write_text(json.dumps(d, ensure_ascii=False))
    for pre in ("live_", "steuerung_"):
        f = daten() / "jobs" / f"{pre}{alt}.json"
        if f.exists():
            f.rename(f.with_name(f"{pre}{neu}.json"))
    ak = daten() / "jobs" / "aktuell.json"
    if ak.exists():
        j = json.loads(ak.read_text())
        if j.get("projekt") == alt:
            j["projekt"] = neu
            ak.write_text(json.dumps(j))
    return neu


def projekt_loeschen(name: str) -> None:
    """Loescht den Projektordner endgueltig (Faelle, Modell, Vorhersagen)."""
    p = projekt(name)
    shutil.rmtree(p)
    for pre in ("live_", "steuerung_"):
        (daten() / "jobs" / f"{pre}{name}.json").unlink(missing_ok=True)


def projekt_anlegen(name: str, beschreibung: str = "") -> Path:
    sauber = _sauber(name)
    p = projekte_dir() / sauber
    if p.exists():
        raise FileExistsError(f"Projekt {sauber} gibt es schon")
    for sub in ("faelle", "modell", "prognose"):
        (p / sub).mkdir(parents=True)
    (p / "projekt.json").write_text(json.dumps({"name": sauber, "beschreibung": beschreibung}, ensure_ascii=False))
    return p


def projekt_liste() -> list[str]:
    return sorted(p.name for p in projekte_dir().iterdir() if p.is_dir()) if projekte_dir().exists() else []


def heute() -> date:
    """Heutiges Datum in deutscher Zeit (unabhaengig von der Zeitzone des Containers)."""
    return datetime.now(ZoneInfo("Europe/Berlin")).date()
