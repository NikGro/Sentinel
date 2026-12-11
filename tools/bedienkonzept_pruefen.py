#!/usr/bin/env python3
"""Prüft die iOS-App auf typische Abweichungen vom Bedienkonzept (docs/BEDIENKONZEPT.md).

Findet Einzellösungen, für die es einen gemeinsamen Baustein gibt. Eine bewusste Ausnahme wird in derselben oder der
Zeile darüber mit dem Kommentar `bedienkonzept: ausnahme (Grund)` markiert. Ausgabe: Datei:Zeile, Regel, Abhilfe.
Rückgabewert 1, wenn etwas gefunden wurde (die Pipeline bricht dann ab).

Aufruf: python3 tools/bedienkonzept_pruefen.py [Verzeichnis]   (Standard: ios/Sentinel)
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "ios/Sentinel")
MARK = "bedienkonzept: ausnahme"

# (Regel, Muster, Abhilfe, Dateien, in denen der Baustein selbst liegt)
RULES = [
    ("Runder Glasknopf von Hand",
     re.compile(r"glassEffect\(.*in:\s*\.circle\)"),
     "GlassCircleButton bzw. .glassCircleFrame() + .glassCircle() verwenden",
     {"Shared/GlassCircleButton.swift"}),
    ("Tracker-Auswahl von Hand",
     re.compile(r"ForEach\(lage\.trackers\.values"),
     "TrackerChoiceSheet bzw. lage.trackerChoices() verwenden",
     {"Shared/ChoiceList.swift"}),
    ("Ziel-/Kräfte-Auswahl als Aufklappmenü oder Abhakliste",
     re.compile(r"ForEach\(lage\.(sortedTargets|sortedMembers)\)"),
     "gemeinsame Auswahlliste (ChoiceSheet) bzw. lage.targetChoices()/memberChoices() verwenden",
     {"Shared/ChoiceList.swift"}),
    ("Löschen ohne Rückfrage",
     re.compile(r"role:\s*\.destructive\)\s*\{\s*lage\.(delete|deleteMapObject)\("),
     "erst nachfragen: .confirmsDeletion(...)",
     set()),
    ("Gefüllter Systemknopf statt Glas",
     re.compile(r"\.buttonStyle\(\.borderedProminent\)"),
     ".buttonStyle(.glassProminent) für die Hauptaktion",
     set()),
    ("Schließen ohne Rolle",
     re.compile(r'Button\("(Schließen|Abbrechen)", systemImage: "xmark"\)'),
     'role: .close (Ansicht) bzw. role: .cancel (Editor) angeben',
     set()),
    ("Einzelne Auswahlzeile von Hand",
     re.compile(r"Image\(systemName: \"checkmark\"\)"),
     "ChoiceRow verwenden (Name, Zusatz, Haken)",
     {"Shared/ChoiceList.swift", "Shared/SelectionBars.swift"}),
]

findings = []
for path in sorted(ROOT.rglob("*.swift")):
    rel = path.relative_to(ROOT).as_posix()
    lines = path.read_text(encoding="utf-8").splitlines()
    for i, line in enumerate(lines):
        for name, pattern, fix, homes in RULES:
            if rel in homes or not pattern.search(line):
                continue
            context = line + (lines[i - 1] if i > 0 else "")
            if MARK in context:
                continue
            findings.append(f"{ROOT.as_posix()}/{rel}:{i + 1}: {name} – {fix}")

if findings:
    print("Abweichungen vom Bedienkonzept (docs/BEDIENKONZEPT.md):")
    print("\n".join(findings))
    print(f"\n{len(findings)} Stelle(n). Bewusste Ausnahme: Kommentar „{MARK} (Grund)“ in die Zeile oder darüber.")
    sys.exit(1)
print("Bedienkonzept: keine Abweichung gefunden.")
