#!/bin/sh
# Setzt den Server auf der NAS auf eine gesicherte Version zurück (Server-Quellen, Compose-Datei, SideStore-Quelle).
# Aufruf (als root, im Ordner /volume1/docker/sentinel):
#   tools/rueckkehr.sh <Sicherung, z. B. backup/vor-0.43.tar> [--mit-daten]
# Ohne --mit-daten bleibt die Datenbank, wie sie ist (nur sinnvoll, wenn sich das Schema nicht geändert hat).
# Vorher wird der aktuelle Stand vollständig (mit Daten, Container gestoppt) unter backup/vor-rueckkehr-<Zeit>.tar gesichert.
# Die Datei deploy/.env (Schlüssel) wird nie angefasst.
set -eu
cd "${SENTINEL_DIR:-/volume1/docker/sentinel}"
SICHERUNG="$1"; MIT_DATEN="${2:-}"
[ -f "$SICHERUNG" ] || { echo "Sicherung $SICHERUNG nicht gefunden"; exit 1; }
tar tf "$SICHERUNG" server/src/index.ts >/dev/null 2>&1 || { echo "Sicherung enthält keinen Server"; exit 1; }

ZEIT=$(date +%Y%m%d%H%M)
(cd deploy && docker compose stop)
tar cf "backup/vor-rueckkehr-$ZEIT.tar" server deploy/docker-compose.yml deploy/data
echo "Aktueller Stand gesichert: backup/vor-rueckkehr-$ZEIT.tar"

rm -rf server.alt && mv server server.alt
tar xf "$SICHERUNG" server deploy/docker-compose.yml
tar xf "$SICHERUNG" deploy/data/releases 2>/dev/null || echo "Sicherung enthält keine SideStore-Quelle, sie bleibt unverändert"
if [ "$MIT_DATEN" = "--mit-daten" ]; then
  tar xf "$SICHERUNG" deploy/data
  echo "Daten aus der Sicherung übernommen"
fi
sed -i '/pids_limit/d' deploy/docker-compose.yml
(cd deploy && docker compose up -d --build)
sleep 5
curl -fsS http://127.0.0.1:8790/api/v1/health && echo
curl -fsS http://127.0.0.1:8790/sidestore/source.json | grep -o '"version": *"[^"]*"\|"buildVersion": *"[^"]*"' | head -2
