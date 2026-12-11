"""Pruefung und Zusammenfuehrung von Falldaten beim Import.

Grobe Fehler (Datei leer, Trennzeichen, Pflichtspalten fehlen, kein gueltiges Datum) verhindern den Import und
werden erklaert. Alles andere wird uebernommen und als Hinweis gemeldet (im Auftragsprotokoll und in der Antwort).

Drei Sicherungen beim Anhaengen:
  1. Luecken: zwischen Bestand und neuer Datei sowie im ganzen Bestand. Zeit ohne Faelle wertet das Modell als
     „nichts passiert“; eine Luecke im Export verfaelscht deshalb Jahreszeit, Trend und Near-Repeat-Merkmale.
  2. Doppelte: Abgleich ueber die Pflichtspalten mit vereinheitlichter Schreibweise (nicht Zeichen fuer Zeichen).
     Ein Fall, dessen Ende spaeter nachgetragen wurde, ersetzt die alte Zeile ohne Ende.
  3. Aktenzeichen: Gibt es eine Spalte wie Aktenzeichen oder Vorgangsnummer, zaehlt jedes Zeichen nur einmal; die
     neueste Zeile gewinnt (z. B. nach einer Korrektur der Tatzeit).
"""
import re
from datetime import date, datetime

import numpy as np
import pandas as pd

PFLICHT = ["Strasse", "Hausnummer", "Plz", "Breitengrad", "Längengrad", "Datum", "BisDatum", "Uhrzeit", "BisUhrzeit"]
BEGINN = date(2017, 1, 1)
# Hamburg grosszuegig (Festland), fuer den Hinweis „Koordinaten ausserhalb Hamburgs“.
HH_LAT, HH_LON = (53.35, 53.80), (9.65, 10.40)
LUECKE_TAGE = 14          # Abstand Bestand -> neue Datei, ab dem gewarnt wird
LUECKE_ERWARTET = 8       # Luecke im Bestand: so viele Faelle waeren im Schnitt zu erwarten gewesen
MAX_BEISPIELE = 3


def _schluessel(name: str) -> str:
    s = name.strip().lower().replace("ä", "ae").replace("ö", "oe").replace("ü", "ue").replace("ß", "ss")
    return re.sub(r"[^a-z0-9]", "", s)


# Gaengige andere Schreibweisen der Spalten (Schluessel wie _schluessel) -> Spaltenname bei Argus.
ALIAS = {
    **{_schluessel(p): p for p in PFLICHT},
    "str": "Strasse", "strassenname": "Strasse",
    "hausnr": "Hausnummer", "hnr": "Hausnummer",
    "hausnummererw": "HausnummerErw", "hausnrerw": "HausnummerErw", "hausnummerzusatz": "HausnummerErw",
    "hausnummererweiterung": "HausnummerErw", "zusatz": "HausnummerErw",
    "postleitzahl": "Plz",
    "lat": "Breitengrad", "latitude": "Breitengrad", "breite": "Breitengrad", "ykoordinate": "Breitengrad",
    "lon": "Längengrad", "lng": "Längengrad", "longitude": "Längengrad", "laenge": "Längengrad", "xkoordinate": "Längengrad",
    "vondatum": "Datum", "datumvon": "Datum", "tatdatum": "Datum", "tatzeitdatum": "Datum",
    "datumbis": "BisDatum", "bistatdatum": "BisDatum",
    "vonuhrzeit": "Uhrzeit", "uhrzeitvon": "Uhrzeit", "zeit": "Uhrzeit", "tatuhrzeit": "Uhrzeit",
    "uhrzeitbis": "BisUhrzeit", "bisuhrzeit": "BisUhrzeit", "biszeit": "BisUhrzeit",
}
AKTENZEICHEN = {"aktenzeichen", "az", "vorgangsnummer", "vorgangsnr", "vorgang", "vorgangsid", "tagebuchnummer",
                "tgbnr", "tagebuchnr", "fallnummer", "fallnr", "fallid"}


class Ergebnis:
    def __init__(self):
        self.fehler: list[str] = []
        self.hinweise: list[str] = []
        self.daten: pd.DataFrame | None = None
        self.statistik: dict = {}


# ---------------------------------------------------------------- Lesen und Angleichen
def lies(roh: bytes) -> pd.DataFrame:
    try:
        text = roh.decode("utf-8-sig")
    except UnicodeDecodeError:
        text = roh.decode("latin-1")
    zeilen = [z for z in text.splitlines() if z.strip()]
    if not zeilen:
        raise ValueError("Die Datei ist leer.")
    kopf = zeilen[0]
    sep = ";" if kopf.count(";") >= kopf.count(",") else ","
    import io
    df = pd.read_csv(io.StringIO(text), sep=sep, dtype=str, skip_blank_lines=True)
    df.columns = [str(c).strip() for c in df.columns]
    return df


def angleichen(df: pd.DataFrame, hinweise: list[str]) -> pd.DataFrame:
    """Spaltennamen in anderer Schreibweise (gross/klein, ae statt ä, Lat/Lon ...) uebernehmen."""
    umbenennen, vorhanden = {}, set(df.columns)
    for c in df.columns:
        ziel = ALIAS.get(_schluessel(c))
        if ziel and ziel != c and ziel not in vorhanden and ziel not in umbenennen.values():
            umbenennen[c] = ziel
    if umbenennen:
        hinweise.append("Spalten zugeordnet: " + ", ".join(f"„{a}“ als „{b}“" for a, b in umbenennen.items()) + ".")
    return df.rename(columns=umbenennen)


def _datum(s) -> str | None:
    """'' = leer, None = ungueltig, sonst TT.MM.JJJJ."""
    if not isinstance(s, str) or not s.strip():
        return ""
    t = s.strip().split(" ")[0].split("T")[0]
    for f in ("%d.%m.%Y", "%d.%m.%y", "%Y-%m-%d", "%d/%m/%Y", "%d-%m-%Y"):
        try:
            return datetime.strptime(t, f).strftime("%d.%m.%Y")
        except ValueError:
            pass
    return None


def _uhrzeit(s) -> str | None:
    if not isinstance(s, str) or not s.strip():
        return ""
    t = s.strip().lower().removesuffix("uhr").strip().replace(".", ":")
    if re.fullmatch(r"\d{3,4}", t):
        t = t.zfill(4)[:2] + ":" + t.zfill(4)[2:]
    m = re.fullmatch(r"(\d{1,2}):(\d{2})(:\d{2})?", t)
    if not m or int(m.group(1)) > 24 or int(m.group(2)) > 59:
        return None
    h, mi = int(m.group(1)), int(m.group(2))
    return "23:59" if h == 24 else f"{h:02d}:{mi:02d}"


def _beispiele(df: pd.DataFrame, maske) -> str:
    idx = list(df.index[np.asarray(maske)][:MAX_BEISPIELE])
    teile = []
    for i in idx:
        r = df.loc[i]
        ort = " ".join(str(v) for v in (r.get("Strasse"), r.get("Hausnummer")) if isinstance(v, str) and v.strip())
        teile.append(f"Zeile {int(i) + 2}" + (f" ({ort})" if ort else ""))
    mehr = int(np.asarray(maske).sum()) - len(idx)
    return ", ".join(teile) + (f" und {mehr} weitere" if mehr > 0 else "")


def vereinheitlichen(df: pd.DataFrame, hinweise: list[str]) -> pd.DataFrame:
    """Datum TT.MM.JJJJ, Uhrzeit HH:MM, Koordinaten mit Punkt. Ungueltiges wird geleert und gemeldet."""
    df = df.copy()
    umgestellt = 0
    for spalte, art in (("Datum", "datum"), ("BisDatum", "datum"), ("Uhrzeit", "zeit"), ("BisUhrzeit", "zeit")):
        roh = df[spalte]
        neu = roh.map(_datum if art == "datum" else _uhrzeit)
        ungueltig = neu.isna()
        if ungueltig.any():
            was = "kein lesbares Datum (erwartet TT.MM.JJJJ)" if art == "datum" else "keine lesbare Uhrzeit (erwartet HH:MM)"
            folge = ("Der Fall wird nicht genutzt." if spalte == "Datum"
                     else "Die Angabe wird als leer behandelt.")
            hinweise.append(f"{int(ungueltig.sum())}× „{spalte}“ {was}: {_beispiele(df, ungueltig)}. {folge}")
        gueltig = neu.notna() & (neu != "")
        umgestellt += int((gueltig & (neu != roh.fillna("").str.strip())).sum())
        df[spalte] = neu.where(gueltig, np.nan)
    if umgestellt:
        hinweise.append(f"{umgestellt} Datums- oder Zeitangaben auf das einheitliche Format (TT.MM.JJJJ, HH:MM) umgestellt.")
    for c in ("Breitengrad", "Längengrad"):
        df[c] = df[c].astype("string").str.strip().str.replace(",", ".", regex=False).replace("", pd.NA)
    return df


# ---------------------------------------------------------------- Inhaltliche Pruefung
def _zeitfenster(df: pd.DataFrame) -> pd.DataFrame:
    from .faelle import zeitfenster
    return zeitfenster(df)


def inhalt(df: pd.DataFrame, hinweise: list[str], heute: date) -> None:
    z = _zeitfenster(df)
    if not z.start.notna().any():
        return
    nur_bis = z.gruppe == "nur_bis_ausgeschlossen"
    if nur_bis.any():
        hinweise.append(f"{int(nur_bis.sum())}× nur ein Bis-Datum ohne Beginn: {_beispiele(df, nur_bis)}. "
                        "Ohne Beginn lässt sich die Tatzeit nicht verteilen; diese Fälle zählen nur für die jüngste Lage.")
    rueck = z.ende.notna() & z.start.notna() & (z.ende < z.start)
    if rueck.any():
        hinweise.append(f"{int(rueck.sum())}× liegt das Ende vor dem Beginn: {_beispiele(df, rueck)}. "
                        "Der Fall zählt nur in der Beginnstunde; bitte Datum und Uhrzeit prüfen.")
    lang = (z.ende - z.start) > pd.Timedelta(days=30)
    if lang.any():
        hinweise.append(f"{int(lang.sum())}× ist der Tatzeitraum länger als 30 Tage: {_beispiele(df, lang)}. "
                        "Das Gewicht verteilt sich dünn über alle Stunden; das ist so gewollt, bitte nur auf Tippfehler prüfen.")
    zukunft = z.start.dt.date > heute
    if zukunft.any():
        hinweise.append(f"{int(zukunft.sum())}× liegt der Beginn in der Zukunft: {_beispiele(df, zukunft)}. Bitte prüfen.")
    alt = z.start.notna() & (z.start.dt.date < BEGINN)
    if alt.any():
        hinweise.append(f"{int(alt.sum())}× beginnt der Fall vor dem {BEGINN:%d.%m.%Y}: {_beispiele(df, alt)}. "
                        "Argus rechnet erst ab diesem Tag; diese Fälle werden nicht genutzt.")
    lat = pd.to_numeric(df["Breitengrad"], errors="coerce")
    lon = pd.to_numeric(df["Längengrad"], errors="coerce")
    kaputt = (df["Breitengrad"].notna() & lat.isna()) | (df["Längengrad"].notna() & lon.isna())
    if kaputt.any():
        hinweise.append(f"{int(kaputt.sum())}× sind die Koordinaten keine Zahl: {_beispiele(df, kaputt)}. "
                        "Argus sucht die Adresse dann selbst.")
    draussen = lat.notna() & lon.notna() & ~(lat.between(*HH_LAT) & lon.between(*HH_LON))
    if draussen.any():
        vertauscht = draussen & lon.between(*HH_LAT) & lat.between(*HH_LON)
        extra = " Breiten- und Längengrad scheinen vertauscht." if vertauscht.sum() * 2 >= draussen.sum() else ""
        hinweise.append(f"{int(draussen.sum())}× liegen die Koordinaten außerhalb Hamburgs: {_beispiele(df, draussen)}."
                        f"{extra} Diese Fälle liegen nicht im Gebiet und werden nicht genutzt.")
    ohne = df["Breitengrad"].isna() | df["Längengrad"].isna()
    if ohne.any():
        hinweise.append(f"{int(ohne.sum())}× fehlen Koordinaten: Argus sucht die Adresse (Straße, Hausnummer, PLZ) "
                        "über OpenStreetMap; was nicht gefunden wird, bleibt ungenutzt.")


def luecken(alt: pd.DataFrame | None, neu: pd.DataFrame, alles: pd.DataFrame, hinweise: list[str]) -> dict:
    """Sicherung 1: Luecke zwischen Bestand und neuer Datei, Luecken im ganzen Bestand."""
    info = {}
    s_neu = _zeitfenster(neu).start.dropna()
    if alt is not None and len(alt) and len(s_neu):
        s_alt = _zeitfenster(alt).start.dropna()
        if len(s_alt):
            ende_alt, beginn_neu = s_alt.max().normalize(), s_neu.min().normalize()
            abstand = (beginn_neu - ende_alt).days
            info["abstand_tage"] = abstand
            if abstand > LUECKE_TAGE:
                hinweise.append(
                    f"Lücke: Der bisherige Bestand endet am {ende_alt:%d.%m.%Y}, die neue Datei beginnt erst am "
                    f"{beginn_neu:%d.%m.%Y} ({abstand} Tage). Argus wertet diese Zeit als „keine Fälle“; das verfälscht "
                    "Jahreszeit, Trend und Near-Repeat. Bitte den fehlenden Zeitraum nachliefern (Überschneidungen sind kein Problem).")
    s = _zeitfenster(alles).start.dropna()
    s = s[s.dt.date >= BEGINN].dt.normalize().sort_values().drop_duplicates()
    if len(s) >= 20:
        tage_gesamt = max((s.iloc[-1] - s.iloc[0]).days, 1)
        rate = len(_zeitfenster(alles).start.dropna()) / tage_gesamt
        abst = s.diff().dt.days
        funde = [(s.iloc[i - 1], s.iloc[i], int(abst.iloc[i])) for i in range(1, len(s))
                 if abst.iloc[i] >= 21 and abst.iloc[i] * rate >= LUECKE_ERWARTET]
        info["luecken_bestand"] = len(funde)
        if funde:
            liste = "; ".join(f"{a:%d.%m.%Y} bis {b:%d.%m.%Y} ({d} Tage)" for a, b, d in funde[:MAX_BEISPIELE])
            mehr = f" und {len(funde) - MAX_BEISPIELE} weitere" if len(funde) > MAX_BEISPIELE else ""
            hinweise.append(f"Im Bestand gibt es Zeiträume ohne einen einzigen Fall, obwohl im Schnitt mindestens "
                            f"{LUECKE_ERWARTET} zu erwarten wären: {liste}{mehr}. Fehlen dort Daten im Export? Wenn ja, bitte nachliefern.")
    return info


# ---------------------------------------------------------------- Zusammenfuehren (Sicherungen 2 und 3)
def _norm(s: pd.Series) -> pd.Series:
    return s.fillna("").astype(str).str.strip().str.lower().str.replace(r"\s+", " ", regex=True)


def _strasse(s: pd.Series) -> pd.Series:
    return _norm(s).str.replace("straße", "str", regex=False).str.replace("strasse", "str", regex=False).str.replace("str.", "str", regex=False)


def aktenzeichen_spalte(df: pd.DataFrame) -> str | None:
    return next((c for c in df.columns if _schluessel(c) in AKTENZEICHEN), None)


def zusammenfuehren(alt: pd.DataFrame | None, neu: pd.DataFrame, hinweise: list[str]) -> tuple[pd.DataFrame, dict]:
    alt = alt if alt is not None else pd.DataFrame(columns=neu.columns)
    teile = [alt.assign(_neu=False), neu.assign(_neu=True)]
    alles = pd.concat(teile, ignore_index=True)
    stat = {"aktenzeichen": 0, "doppelt": 0, "nachgetragen": 0}

    # Sicherung 3: Aktenzeichen
    az = aktenzeichen_spalte(alles)
    if az:
        wert = _norm(alles[az])
        mit = wert != ""
        doppelt_az = mit & wert.duplicated(keep="last")
        stat["aktenzeichen"] = int(doppelt_az.sum())
        alles = alles[~doppelt_az]
        if stat["aktenzeichen"]:
            hinweise.append(f"{stat['aktenzeichen']} Fälle über die Spalte „{az}“ als schon vorhanden erkannt; "
                            "die neueste Fassung wurde übernommen.")

    # Sicherung 2: gleiche Pflichtangaben in einheitlicher Schreibweise
    erw = alles["HausnummerErw"] if "HausnummerErw" in alles else pd.Series("", index=alles.index)
    ort = _strasse(alles["Strasse"]) + "|" + _norm(alles["Hausnummer"]) + _norm(erw) + "|" + _norm(alles["Plz"]).str.replace(".0", "", regex=False)
    beginn = ort + "|" + _norm(alles["Datum"]) + "|" + _norm(alles["Uhrzeit"])
    voll = beginn + "|" + _norm(alles["BisDatum"]) + "|" + _norm(alles["BisUhrzeit"])
    gleich = voll.duplicated(keep="last")
    stat["doppelt"] = int(gleich.sum())
    alles, beginn = alles[~gleich], beginn[~gleich]

    # Ende nachgetragen: alte Zeile ohne Ende, neue Zeile mit gleichem Beginn und Ende -> alte Zeile entfaellt.
    ohne_ende = alles["BisDatum"].isna() & alles["BisUhrzeit"].isna()
    neu_mit_ende = alles["_neu"] & ~ohne_ende
    beginne_mit_ende = set(beginn[neu_mit_ende])
    ersetzt = ~alles["_neu"] & ohne_ende & beginn.isin(beginne_mit_ende)
    stat["nachgetragen"] = int(ersetzt.sum())
    alles = alles[~ersetzt]
    if stat["nachgetragen"]:
        hinweise.append(f"{stat['nachgetragen']} Fälle hatten bisher kein Ende; die neue Datei trägt es nach, die alte Zeile wurde ersetzt.")
    return alles.drop(columns="_neu").reset_index(drop=True), stat


# ---------------------------------------------------------------- Gesamtablauf
def pruefe(roh: bytes, alt: pd.DataFrame | None, heute: date) -> Ergebnis:
    """Prueft eine neue Datei gegen den Bestand (alt=None: ersetzen) und liefert den zusammengefuehrten Bestand."""
    e = Ergebnis()
    try:
        neu = lies(roh)
    except Exception as ex:  # noqa: BLE001 - jede Lesefehler-Art erklaeren
        e.fehler.append(f"Die Datei lässt sich nicht als CSV lesen ({ex}). Erwartet wird eine Textdatei mit Kopfzeile, "
                        "getrennt durch Semikolon oder Komma.")
        return e
    if len(neu) == 0:
        e.fehler.append("Die Datei enthält nur eine Kopfzeile, aber keine Fälle.")
        return e
    if len(neu.columns) == 1:
        e.fehler.append(f"Die Datei hat nur eine Spalte („{neu.columns[0][:60]}“). Vermutlich stimmt das Trennzeichen nicht: "
                        "Spalten müssen durch Semikolon oder Komma getrennt sein (z. B. Excel: „CSV UTF-8“ speichern).")
        return e
    neu = angleichen(neu, e.hinweise)
    fehlt = [c for c in PFLICHT if c not in neu.columns]
    if fehlt:
        e.fehler.append(
            "Es fehlen Spalten: " + ", ".join(fehlt) + ". Gefunden wurden: " + ", ".join(neu.columns[:20]) +
            (" …" if len(neu.columns) > 20 else "") + ". Nötig sind " + ", ".join(PFLICHT) +
            " (Groß- und Kleinschreibung egal, ae/oe/ue statt Umlaut geht auch). Die Spalten dürfen leer sein, "
            "müssen aber vorhanden sein.")
        return e
    neu = vereinheitlichen(neu, e.hinweise)
    if neu["Datum"].isna().all() and neu["BisDatum"].isna().all():
        e.fehler.append("In keiner Zeile steht ein lesbares Datum. Erwartet wird TT.MM.JJJJ, z. B. 09.12.2026.")
        return e
    inhalt(neu, e.hinweise, heute)
    if alt is not None and len(alt):
        alt = vereinheitlichen(angleichen(alt, []), [])
    alles, stat = zusammenfuehren(alt, neu, e.hinweise)
    stat.update(luecken(alt, neu, alles, e.hinweise))
    e.daten, e.statistik = alles, {**stat, "zeilen_neu": len(neu)}
    return e
