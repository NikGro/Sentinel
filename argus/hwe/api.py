"""Interne HTTP-Schnittstelle von Argus Predict fuer den Sentinel-Server (ersetzt die Streamlit-Oberflaeche).

Nur im Docker-Netz erreichbar (kein veroeffentlichter Port). Alle Antworten JSON. Rechnungen (Vorhersage, Training,
Rueckblick) laufen als Hintergrundjob (`job.py`, einer zur Zeit); der Zustand steht in `/status`.

    python -m hwe.api            # Port 8501 (ARGUS_PORT)
"""
import json
import os
import re
import threading
import time
import traceback
from datetime import date, datetime, timedelta
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

from . import auswertung, faelle, gebiet, job, modell, pfade, pruefung

NAME = re.compile(r"^[A-Za-z0-9_-]{1,40}$")
MAX_UPLOAD = 200 * 1024 * 1024
# Automatische Vorhersage: jeden Tag frisch und nach jedem Training; Fehlversuche (z. B. Wetterdienst) hoechstens stuendlich.
PLAN_INTERVALL = 300
PLAN_WIEDERHOLUNG = 3600
# Die Vorhersage reicht von heute an so viele Tage; zurueckliegende Tage bleiben so lange im Vorrat (Ringspeicher,
# siehe prognose.py), damit eine Lagevoraussicht auch fuer die letzten Wochen auswertbar bleibt.
VORHERSAGE_TAGE = 10
VORRAT_TAGE = pfade.VORRAT_TAGE
_letzter_versuch: dict[str, tuple[float, str]] = {}  # Projekt -> (Zeit, Eingangsstand)


def _json(p: Path):
    try:
        return json.loads(p.read_text()) if p.exists() else None
    except (OSError, ValueError):
        return None


def _eingangsstand(pr: Path) -> str:
    """Stand von Modell und Falldaten; aendert er sich, darf der Planer sofort neu rechnen."""
    minfo = _json(pr / "modell" / "modell_info.json") or {}
    aufb = pr / "faelle" / "aufbereitung.json"
    return f"{minfo.get('erstellt', '')}|{aufb.stat().st_mtime if aufb.exists() else ''}"


def _prognose_veraltet(pr: Path) -> bool:
    minfo = _json(pr / "modell" / "modell_info.json")
    pinfo = _json(pr / "prognose" / "info.json")
    if not minfo:
        return False
    if not pinfo:
        return True
    if str(pinfo.get("erzeugt", ""))[:10] != pfade.heute().isoformat():
        return True
    # Neue Faelle (Import, Aufbereitung) wirken sofort: Verlaufs- und Near-Repeat-Merkmale kommen aus den Falldaten.
    aufb = pr / "faelle" / "aufbereitung.json"
    faelle_stand = datetime.fromtimestamp(aufb.stat().st_mtime).strftime("%Y-%m-%d %H:%M") if aufb.exists() else ""
    erzeugt = str(pinfo.get("erzeugt", ""))
    return str(minfo.get("erstellt", "")) > erzeugt or faelle_stand > erzeugt


def _job_kurz(j: dict | None) -> dict | None:
    if not j:
        return None
    return {"id": j["id"], "projekt": j.get("projekt"), "beschreibung": j["beschreibung"], "art": _art(j),
            "status": j.get("status", "laeuft"), "start": j["start"], "protokoll": j.get("text", "")[-4000:]}


def _art(j: dict) -> str:
    """Art des Auftrags; aeltere Auftraege ohne Feld nach ihrer Beschreibung."""
    if j.get("art"):
        return j["art"]
    b = j.get("beschreibung", "")
    return "training" if b.startswith(("Neu trainieren", "Weitertrainieren")) else "rueckblick" if b.startswith("Rückblick") else "vorhersage"


def projekt_kurz(name: str) -> dict:
    pr = pfade.projekt(name)
    cfg = _json(pr / "projekt.json") or {}
    minfo = _json(pr / "modell" / "modell_info.json")
    pinfo = _json(pr / "prognose" / "info.json")
    return {
        "name": name,
        "beschreibung": cfg.get("beschreibung", ""),
        "modell": None if not minfo else {
            "trainiertBis": str(minfo.get("trainiert_bis", ""))[:10],
            "faelle": minfo.get("n_faelle"),
            "erstellt": minfo.get("erstellt", ""),
            "runden": minfo.get("runden"),
            "merkmale": len(minfo.get("merkmale", [])),
            "variante": minfo.get("variante", ""),
        },
        "vorhersage": None if not pinfo else {
            "erzeugt": pinfo.get("erzeugt", ""),
            "tage": pinfo.get("tage", []),
            "veraltet": _prognose_veraltet(pr),
        },
        "faelleVorhanden": (pr / "faelle" / "faelle_roh.csv").exists(),
        "gebiet": _gebiet(pr),
    }


def _gebiet(pr: Path) -> dict:
    """Projektgebiet in Kurzform; ohne eigenes Gebiet der alte Satz (PK 35)."""
    g = gebiet.beschreibung(pr)
    if g:
        return {"name": "Aus den Falldaten", "kacheln": g.get("kacheln"), "flaecheKm2": g.get("flaeche_km2"),
                "stadtteile": g.get("stadtteile"), "festgelegt": g.get("festgelegt")}
    try:
        n = len((gebiet.ordner(pr) / "zellen_info.csv").read_text().splitlines()) - 1
    except OSError:
        n = None
    return {"name": "PK 35 (bisheriges Gebiet)", "kacheln": n}


def projekt_detail(name: str) -> dict:
    pr = pfade.projekt(name)
    out = projekt_kurz(name)
    minfo = _json(pr / "modell" / "modell_info.json")
    if minfo:
        out["historie"] = minfo.get("historie", [])
        if minfo.get("suche"):
            out["suche"] = minfo["suche"]
        imp_f = pr / "modell" / "merkmal_wichtigkeit.csv"
        if imp_f.exists():
            gmap = {c: g for g, cs in modell.GRUPPEN.items() for c in cs}
            summen: dict[str, float] = {}
            for zeile in imp_f.read_text().splitlines()[1:]:
                teile = zeile.split(",")
                if len(teile) == 2:
                    g = gmap.get(teile[0], "Sonstige")
                    summen[g] = summen.get(g, 0.0) + float(teile[1])
            out["wichtigkeit"] = [{"gruppe": g, "prozent": round(v, 1)} for g, v in sorted(summen.items(), key=lambda x: -x[1])]
    sv = _json(pr / "modell" / "suche_verlauf.json")
    if sv:
        out["letzteSuche"] = {"versuche": len(sv.get("verlauf", [])), "dauerMin": sv.get("dauer_min"), "grund": sv.get("grund", ""),
                              "kurve": _qualitaet(sv.get("kurve", []))}
    rb = _json(pr / "modell" / "rueckblick.json")
    if rb:
        out["rueckblick"] = {"zeitraum": rb.get("zeitraum"), "faelle": rb.get("faelle_im_test"), "erstellt": rb.get("erstellt"),
                             "ergebnisse": [{"verfahren": k, "treffer": v["treffer"], "ci95": v["ci95"]} for k, v in rb.get("ergebnisse", {}).items()]}
    stat = _json(pr / "faelle" / "aufbereitung.json")
    if stat:
        out["faelle"] = {"gelesen": stat.get("gelesen"), "genutzt": stat.get("genutzt"),
                         "koordinatenNachgetragen": stat.get("koordinaten_nachgetragen"),
                         "letzterFall": str(stat.get("letzter_fall", ""))[:10], "gruppen": stat.get("gruppen"),
                         "ausgeschlossen": stat.get("ausgeschlossen")}
    imp = _json(pr / "faelle" / "import_pruefung.json")
    if imp:
        out["letzterImport"] = imp
    ctl = modell.steuerung_lesen(name)
    out["steuerung"] = {"geduld": ctl.get("geduld"), "minVerbesserungProzent": (ctl.get("min_verb") or modell.MIN_VERBESSERUNG) * 100,
                        "minuten": ctl.get("minuten")}
    out["standard"] = {"geduld": modell.GEDULD_STANDARD, "minVerbesserungProzent": modell.MIN_VERBESSERUNG * 100,
                       "minuten": modell.ZEIT_STANDARD_MIN}
    j = job.aktuell()
    if j and j["status"] == "laeuft" and j.get("projekt") == name:
        if _art(j) == "training":
            out["training"] = training_live(name)
        else:
            out["auftrag"] = _job_kurz(j)
    return out


def _qualitaet(kurve: list) -> list:
    """Prueffehler -> Qualitaet in % gegenueber dem ersten Messpunkt (wie die fruehere Kurve)."""
    if len(kurve) < 2 or not kurve[0][1]:
        return []
    p0 = kurve[0][1]
    return [[round(k[0], 2), round(100.0 * (p0 - k[1]) / p0, 3)] for k in kurve]


def training_live(name: str) -> dict:
    lv = modell.live_lesen(name)
    kurve = _qualitaet(lv.get("kurve", []))
    return {"phase": lv.get("phase", "vorbereiten"), "grund": lv.get("grund", ""),
            "sekunden": int(time.time() - lv["start"]) if lv.get("start") else None,
            "versuche": lv.get("fertige_versuche"), "runden": lv.get("runden_gesamt"),
            "qualitaet": kurve[-1][1] if kurve else None, "kurve": kurve}


def status() -> dict:
    j = job.aktuell()
    return {"projekte": [projekt_kurz(n) for n in pfade.projekt_liste()], "job": _job_kurz(j),
            "hamburg": gebiet.hamburg_vorhanden(),
            "standard": {"geduld": modell.GEDULD_STANDARD, "minVerbesserungProzent": modell.MIN_VERBESSERUNG * 100,
                         "minuten": modell.ZEIT_STANDARD_MIN}}


def _laeuft() -> bool:
    j = job.aktuell()
    return bool(j and j["status"] == "laeuft")


def starte_prognose(name: str) -> dict:
    _letzter_versuch[name] = (time.time(), _eingangsstand(pfade.projekt(name)))
    return job.starte(f"Vorhersage berechnen ({name})", ["prognose", "--projekt", name, "--tage", str(VORHERSAGE_TAGE)],
                      "vorhersage")


def _planer_darf(name: str, pr: Path) -> bool:
    """Nach einem Fehlversuch eine Stunde Pause, ausser Modell oder Falldaten sind seitdem neu."""
    zeit, stand = _letzter_versuch.get(name, (0.0, ""))
    return time.time() - zeit > PLAN_WIEDERHOLUNG or _eingangsstand(pr) != stand


def planer() -> None:
    """Haelt die Vorhersage jedes Projekts mit Modell aktuell (taeglich, nach Training). Ein Job zur Zeit."""
    while True:
        try:
            if not _laeuft():
                for name in pfade.projekt_liste():
                    pr = pfade.projekt(name)
                    if _prognose_veraltet(pr) and _planer_darf(name, pr):
                        starte_prognose(name)
                        break
        except Exception:  # noqa: BLE001 - der Planer darf nie sterben
            traceback.print_exc()
        time.sleep(PLAN_INTERVALL)


class Fehler(Exception):
    def __init__(self, code: int, text: str, **extra):
        super().__init__(text)
        self.code, self.text, self.extra = code, text, extra


def _datum(s: str | None, name: str) -> date:
    try:
        return date.fromisoformat(s or "")
    except ValueError:
        raise Fehler(400, f"{name}: Datum als JJJJ-MM-TT angeben.") from None


def _projekt_name(s: str) -> str:
    if not NAME.match(s or ""):
        raise Fehler(400, "Ungültiger Projektname.")
    if s not in pfade.projekt_liste():
        raise Fehler(404, f"Projekt {s} gibt es nicht.")
    return s


class Handler(BaseHTTPRequestHandler):
    server_version = "ArgusPredict"

    def log_message(self, fmt, *args):  # knappes Protokoll ohne Abfrageparameter
        print(f"{self.command} {urlparse(self.path).path} -> {args[1] if len(args) > 1 else ''}", flush=True)

    def _antwort(self, code: int, daten) -> None:
        body = json.dumps(daten, ensure_ascii=False, default=str).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _body(self) -> bytes:
        n = int(self.headers.get("Content-Length") or 0)
        if n > MAX_UPLOAD:
            raise Fehler(413, "Datei zu groß.")
        return self.rfile.read(n) if n > 0 else b""

    def _json_body(self) -> dict:
        roh = self._body()
        if not roh:
            return {}
        try:
            d = json.loads(roh)
        except ValueError:
            raise Fehler(400, "Ungültiges JSON.") from None
        if not isinstance(d, dict):
            raise Fehler(400, "Ungültiges JSON.")
        return d

    def do_GET(self):
        self._ausfuehren("GET")

    def do_POST(self):
        self._ausfuehren("POST")

    def do_DELETE(self):
        self._ausfuehren("DELETE")

    def _ausfuehren(self, methode: str) -> None:
        try:
            url = urlparse(self.path)
            teile = [t for t in url.path.split("/") if t]
            q = {k: v[-1] for k, v in parse_qs(url.query).items()}
            self._antwort(200, self._route(methode, teile, q))
        except Fehler as e:
            self._antwort(e.code, {"fehler": e.text, **e.extra})
        except (FileNotFoundError, FileExistsError, ValueError) as e:
            self._antwort(400, {"fehler": str(e)})
        except RuntimeError as e:  # z. B. „Es laeuft bereits ein Job“
            self._antwort(409, {"fehler": str(e).replace("laeuft", "läuft")})
        except Exception as e:  # noqa: BLE001
            traceback.print_exc()
            self._antwort(500, {"fehler": f"Interner Fehler: {e}"})

    def _route(self, m: str, t: list[str], q: dict):
        if m == "GET" and t == ["gesundheit"]:
            return {"ok": True}
        if m == "GET" and t == ["status"]:
            return status()
        if m == "POST" and t == ["projekte"]:
            d = self._json_body()
            return projekt_kurz(pfade.projekt_anlegen(str(d.get("name", "")), str(d.get("beschreibung", ""))[:200]).name)
        if len(t) >= 2 and t[0] == "projekte":
            name = _projekt_name(t[1])
            rest = t[2:]
            if m == "GET" and not rest:
                return projekt_detail(name)
            if m == "DELETE" and not rest:
                if _laeuft():
                    raise Fehler(409, "Solange ein Auftrag läuft, lässt sich kein Projekt löschen.")
                if len(pfade.projekt_liste()) < 2:
                    raise Fehler(409, "Das letzte Projekt lässt sich nicht löschen. Lege zuerst ein anderes an.")
                pfade.projekt_loeschen(name)
                return {"ok": True}
            if m == "POST" and rest == ["umbenennen"]:
                if _laeuft():
                    raise Fehler(409, "Solange ein Auftrag läuft, lässt sich kein Projekt umbenennen.")
                return projekt_kurz(pfade.projekt_umbenennen(name, str(self._json_body().get("name", ""))))
            if m == "POST" and rest == ["training"]:
                return self._training(name, q)
            if m == "POST" and rest == ["steuerung"]:
                d = self._json_body()
                kw = {}
                if d.get("stop"):
                    kw["stop"] = True
                if "geduld" in d:
                    kw["geduld"] = None if d["geduld"] is None else int(d["geduld"])
                if "minVerbesserungProzent" in d and d["minVerbesserungProzent"] is not None:
                    kw["min_verb"] = float(d["minVerbesserungProzent"]) / 100
                if "minuten" in d:
                    kw["minuten"] = None if d["minuten"] is None else float(d["minuten"])
                modell.steuerung_setzen(name, **kw)
                return {"ok": True}
            if m == "POST" and rest == ["rueckblick"]:
                if not (pfade.projekt(name) / "modell" / "modell_info.json").exists():
                    raise Fehler(409, "Noch kein Modell.")
                return _job_kurz(job.starte(f"Rückblick-Test ({name})", ["rueckblick", "--projekt", name], "rueckblick"))
            if m == "POST" and rest == ["vorhersage"]:
                if not (pfade.projekt(name) / "modell" / "modell_info.json").exists():
                    raise Fehler(409, "Für dieses Projekt gibt es noch kein Modell.")
                return _job_kurz(starte_prognose(name))
            if m == "GET" and rest == ["auswertung"]:
                return self._auswertung(name, q)
        raise Fehler(404, "Unbekannter Pfad.")

    def _training(self, name: str, q: dict) -> dict:
        ziel = q.get("ziel", "neu")
        if ziel not in ("neu", "weiter"):
            raise Fehler(400, "Ziel: neu oder weiter.")
        pr = pfade.projekt(name)
        if ziel == "weiter" and not (pr / "modell" / "modell_info.json").exists():
            raise Fehler(409, "Ergänzen geht erst, wenn ein Modell trainiert ist.")
        if _laeuft():
            raise Fehler(409, "Es läuft bereits ein Auftrag.")
        args = ["lauf", "--projekt", name, "--ziel", ziel]
        daten = self._body()
        hinweise: list[str] = []
        if daten:
            alt_datei = pr / "faelle" / "faelle_roh.csv"
            alt = faelle.lese_csv(alt_datei) if (ziel == "weiter" and alt_datei.exists()) else None
            pruef = pruefung.pruefe(daten, alt, pfade.heute())
            if pruef.fehler:
                raise Fehler(422, "Die Datei kann so nicht übernommen werden: " + " ".join(pruef.fehler), fehlerliste=pruef.fehler)
            hinweise = pruef.hinweise
            datei = pr / "faelle" / f"upload_{datetime.now():%Y%m%d_%H%M%S}.csv"
            datei.parent.mkdir(parents=True, exist_ok=True)
            datei.write_bytes(daten)
            args += ["--datei", str(datei), "--modus", "ersetzen" if ziel == "neu" else "anhaengen"]
        elif not (pr / "faelle" / "faelle_roh.csv").exists():
            raise Fehler(409, "Im Projekt liegen noch keine Fälle. Bitte eine CSV-Datei mitschicken.")
        if ziel == "neu":
            if q.get("geduld"):
                args += ["--geduld", str(int(q["geduld"])), "--verbesserung", str(float(q.get("verbesserung", modell.MIN_VERBESSERUNG * 100)))]
            if q.get("minuten"):
                args += ["--minuten", str(float(q["minuten"]))]
        modell.live_loeschen(name)
        beschreibung = "Neu trainieren" if ziel == "neu" else "Weitertrainieren"
        return {**_job_kurz(job.starte(f"{beschreibung} ({name})", args, "training")), "hinweise": hinweise}

    def _auswertung(self, name: str, q: dict) -> dict:
        """Zeitraum von (Tag + Stunde) bis (Tag + Stunde, exklusiv), durchgehend; hoechstens 10 Tage."""
        pr = pfade.projekt(name)
        von = _datum(q.get("von"), "von")
        bis = _datum(q.get("bis") or q.get("von"), "bis")
        v0, v1 = int(q.get("vonStunde", 0)), int(q.get("bisStunde", 24))
        if (bis - von).days > 10:
            raise Fehler(400, "Höchstens 10 Tage.")
        heute = pfade.heute()
        erster = heute - timedelta(days=VORRAT_TAGE)
        if bis < erster:
            raise Fehler(409, f"Die Vorhersage reicht nur bis {erster:%d.%m.%Y} zurück.", fehlendeTage=[], rechnet=False)
        if (bis - heute).days >= VORHERSAGE_TAGE:
            letzter = heute + timedelta(days=VORHERSAGE_TAGE - 1)
            raise Fehler(409, f"Die Vorhersage reicht bis {letzter:%d.%m.%Y}.", fehlendeTage=[], rechnet=False)
        # Tage vor dem Vorrat fallen weg.
        if von < erster:
            von, v0 = erster, 0
        try:
            return auswertung.auswerten(pr, von, bis, v0, v1, q.get("ansicht", "durchschnitt"), int(q.get("anzahl", 20)))
        except LookupError as e:
            fehlt = [t for t in auswertung.fehlende_tage(pr, von, bis) if t >= heute.isoformat()]
            # Fehlt die Vorhersage nur, weil sie noch nicht gerechnet ist: gleich anstossen (wenn moeglich).
            rechnet = False
            if fehlt and (pr / "modell" / "modell_info.json").exists() and not _laeuft():
                try:
                    starte_prognose(name)
                    rechnet = True
                except RuntimeError:
                    pass
            raise Fehler(409, str(e), fehlendeTage=fehlt, rechnet=rechnet or bool(fehlt and _laeuft())) from None


def main() -> None:
    pfade.init()
    threading.Thread(target=planer, daemon=True).start()
    port = int(os.environ.get("ARGUS_PORT", "8501"))
    print(f"Argus Predict (Schnittstelle) auf Port {port}", flush=True)
    ThreadingHTTPServer(("0.0.0.0", port), Handler).serve_forever()


if __name__ == "__main__":
    main()
