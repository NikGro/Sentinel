"""Kommandozeile (wird auch von der Oberflaeche als Hintergrundjob benutzt).

    python -m hwe.cli prognose   --projekt test_synthetisch [--tage 10]
    python -m hwe.cli import     --projekt NAME --datei faelle.csv [--modus anhaengen|ersetzen]
    python -m hwe.cli aufbereiten --projekt NAME
    python -m hwe.cli neu        --projekt NAME [--minuten M] [--geduld N] [--verbesserung PROZENT]
    python -m hwe.cli weiter     --projekt NAME
    python -m hwe.cli rueckblick --projekt NAME
"""
import argparse
import json
import sys

from . import faelle, modell, pfade, prognose


def main():
    p = argparse.ArgumentParser()
    p.add_argument("befehl", choices=["prognose", "import", "aufbereiten", "neu", "weiter", "rueckblick", "lauf"])
    p.add_argument("--projekt", required=True)
    p.add_argument("--tage", type=int, default=10)
    p.add_argument("--datei")
    p.add_argument("--modus", default="anhaengen")
    p.add_argument("--ziel", default="neu", choices=["neu", "weiter"])
    p.add_argument("--minuten", type=float, default=None)
    p.add_argument("--geduld", type=int, default=None)
    p.add_argument("--verbesserung", type=float, default=modell.MIN_VERBESSERUNG * 100)
    a = p.parse_args()
    pfade.init()
    pr = pfade.projekt(a.projekt)
    log = lambda s: print(s, flush=True)  # noqa: E731
    if a.befehl == "prognose":
        prognose.erzeuge(pr, a.tage, log)
    elif a.befehl == "import":
        log(json.dumps(faelle.importiere(pr, a.datei, a.modus, log), ensure_ascii=False))
        log("Import abgeschlossen. Als Nächstes: Aufbereiten.")
    elif a.befehl == "aufbereiten":
        log(json.dumps(faelle.aufbereite(pr), ensure_ascii=False, indent=1, default=str))
    elif a.befehl == "neu":
        info = modell.trainiere_neu(pr, a.minuten, a.geduld, a.verbesserung, log)
        log(f"Modell gespeichert: {info['runden']} Runden, {len(info['merkmale'])} Merkmale, bis {info['trainiert_bis'][:10]}")
    elif a.befehl == "weiter":
        info = modell.weitertrainieren(pr, log)
        log(f"Modell gespeichert: jetzt {info['runden']} Runden insgesamt")
    elif a.befehl == "lauf":  # ganze Kette: (Import) -> Aufbereiten -> Training
        roh = pr / "faelle" / "faelle_roh.csv"
        if a.datei:
            modell.live_phase(pr.name, "import")
            log("Import ...")
            log(json.dumps(faelle.importiere(pr, a.datei, a.modus, log), ensure_ascii=False))
        aufb = pr / "faelle" / "aufbereitung.json"
        # Neu trainieren legt auch das Gebiet neu fest (aeusserste Faelle = Rand) und bereitet deshalb immer auf.
        if roh.exists() and (a.ziel == "neu" or a.datei or not aufb.exists() or aufb.stat().st_mtime < roh.stat().st_mtime):
            modell.live_phase(pr.name, "aufbereiten")
            log("Aufbereiten ...")
            log(json.dumps(faelle.aufbereite(pr, gebiet_neu=a.ziel == "neu", log=log), ensure_ascii=False, indent=1, default=str))
        if a.ziel == "neu":
            info = modell.trainiere_neu(pr, a.minuten, a.geduld, a.verbesserung, log)
            log(f"Modell gespeichert: {info['runden']} Runden, {len(info['merkmale'])} Merkmale, bis {info['trainiert_bis'][:10]}")
        else:
            modell.live_phase(pr.name, "ergaenzen")
            info = modell.weitertrainieren(pr, log)
            log(f"Modell gespeichert: jetzt {info['runden']} Runden insgesamt")
    elif a.befehl == "rueckblick":
        modell.rueckblick(pr, log)
    log("FERTIG")


if __name__ == "__main__":
    sys.exit(main())
