"""Hintergrundjobs fuer die Oberflaeche (ein Job zur Zeit). Ausgabe landet in DATA/jobs/<id>.log."""
import json
import os
import subprocess
import sys
import time
from pathlib import Path

from . import pfade

WURZEL = Path(__file__).resolve().parent.parent


def _jobs() -> Path:
    d = pfade.daten() / "jobs"
    d.mkdir(parents=True, exist_ok=True)
    return d


def _lebt(pid: int) -> bool:
    try:
        os.kill(pid, 0)
    except OSError:
        return False
    try:  # Zombie (beendet, aber nicht abgeholt) zaehlt als beendet; fremde Prozesse mit gleicher PID (nach Neustart) zaehlen nicht
        if b"hwe.cli" not in Path(f"/proc/{pid}/cmdline").read_bytes():
            return False
        return Path(f"/proc/{pid}/stat").read_text().split(") ")[-1][0] != "Z"
    except OSError:
        return True


def aktuell() -> dict | None:
    """Letzter Job mit Status 'laeuft', 'fertig' oder 'fehler'."""
    f = _jobs() / "aktuell.json"
    if not f.exists():
        return None
    j = json.loads(f.read_text())
    log = Path(j["log"])
    text = log.read_text(errors="replace") if log.exists() else ""
    if "FERTIG" in text.splitlines()[-1:] or text.rstrip().endswith("FERTIG"):
        j["status"] = "fertig"
    elif _lebt(j["pid"]):
        j["status"] = "laeuft"
    else:
        j["status"] = "fehler"
    j["text"] = text[-6000:]
    return j


def starte(beschreibung: str, argumente: list[str], art: str = "") -> dict:
    """art: training, vorhersage oder rueckblick (fuer die Anzeige)."""
    a = aktuell()
    if a and a["status"] == "laeuft":
        raise RuntimeError("Es laeuft bereits ein Job: " + a["beschreibung"])
    jid = time.strftime("%Y%m%d-%H%M%S")
    log = _jobs() / f"{jid}.log"
    with open(log, "w") as fh:
        p = subprocess.Popen([sys.executable, "-m", "hwe.cli", *argumente], cwd=WURZEL, stdout=fh, stderr=subprocess.STDOUT,
                             start_new_session=True)
    projekt = argumente[argumente.index("--projekt") + 1] if "--projekt" in argumente else None
    j = {"id": jid, "projekt": projekt, "beschreibung": beschreibung, "art": art, "pid": p.pid, "log": str(log),
         "start": time.strftime("%Y-%m-%d %H:%M:%S")}
    (_jobs() / "aktuell.json").write_text(json.dumps(j))
    return {**j, "status": "laeuft", "text": ""}
