import { distanceMeters, type GeoPoint } from '../geo.js';

/**
 * Meidepunkte für die Navigation, an einer Stelle (bewusster Umweg, `docs/ARCHITEKTUR.md`): Valhalla kann keine
 * gesperrten Flächen meiden, nur einzelne Kanten (`exclude_locations`). Sperrungen (TomTom, Autobahn GmbH) und der
 * Parallel-Modus (Straße des Ziels) werden deshalb hier in Punkte entlang der Strecke übersetzt, zusammengeführt und
 * auf die Höchstzahl begrenzt.
 */

/** Ein zu meidender Punkt im Valhalla-Format (`exclude_locations`): die Kante dort, in dieser Fahrtrichtung. */
export interface Meiden {
  lat: number;
  lon: number;
  heading?: number;
  heading_tolerance?: number;
  radius?: number;
}

/** Höchstzahl der Meidepunkte je Anfrage (Valhalla: `service_limits.max_exclude_locations`, auf dem NAS angehoben). */
export const MAX_MEIDEPUNKTE = 150;
/** Davon höchstens so viele für Autobahn-Sperrungen; der Rest für Sperrungen in der Stadt (TomTom). */
export const MAX_AUTOBAHN = 30;

/** Rechteck um Punkte plus Rand in Metern, mit Mitte (für „Sperrungen im Umfeld einer Strecke“). */
export interface Umfeld {
  s: number;
  n: number;
  w: number;
  e: number;
  mitte: GeoPoint;
}

export function umfeld(points: GeoPoint[], rand: number): Umfeld | null {
  if (points.length === 0) return null;
  const lats = points.map((p) => p.lat);
  const lons = points.map((p) => p.lon);
  const dLat = rand / 111_000;
  const dLon = rand / (111_000 * Math.cos((lats[0]! * Math.PI) / 180));
  const [s, n, w, e] = [Math.min(...lats) - dLat, Math.max(...lats) + dLat, Math.min(...lons) - dLon, Math.max(...lons) + dLon];
  return { s, n, w, e, mitte: { lat: (s + n) / 2, lon: (w + e) / 2 } };
}

export function liegtIn(p: GeoPoint, u: Umfeld): boolean {
  return p.lat >= u.s && p.lat <= u.n && p.lon >= u.w && p.lon <= u.e;
}

/** Nächste zur Mitte zuerst, höchstens `max`. */
export function naechsteZuerst<T extends GeoPoint>(punkte: T[], mitte: GeoPoint, max: number): T[] {
  return [...punkte].sort((a, b) => distanceMeters(a, mitte) - distanceMeters(b, mitte)).slice(0, max);
}

/** Quellen der Meidepunkte (Dienste des Servers; in Tests ersetzbar). */
export interface MeideQuellen {
  stadt: { near(points: GeoPoint[], max: number): Meiden[]; refreshIfStale(): void };
  autobahn: { near(points: GeoPoint[]): Meiden[]; refreshIfStale(): void };
  strassen: { ready: boolean; pointsAhead(from: GeoPoint, heading: number, meters: number): { punkte: GeoPoint[] } | null };
}

export interface ParallelWunsch {
  lat: number;
  lon: number;
  kurs: number;
  meter: number;
}

/**
 * Alle Meidepunkte einer Navigationsanfrage:
 * - `parallel`: Straße des Ziels vom Ziel aus in Fahrtrichtung (ohne Fahrtrichtung: in beiden Richtungen belegt),
 * - `sperrungen`: nur mit dem Auto, Stadt (TomTom) zuerst, dann Autobahnen, zusammen höchstens `MAX_MEIDEPUNKTE`.
 */
export function meidepunkteFuerNavigation(
  quellen: MeideQuellen,
  anfrage: { costing?: string; locations: GeoPoint[]; parallel?: ParallelWunsch },
): { sperrungen: Meiden[]; parallel: Meiden[] } {
  const parallel: Meiden[] = [];
  if (anfrage.parallel && quellen.strassen.ready) {
    const { lat, lon, kurs, meter } = anfrage.parallel;
    for (const p of quellen.strassen.pointsAhead({ lat, lon }, kurs, meter)?.punkte ?? []) parallel.push({ lat: p.lat, lon: p.lon, radius: 5 });
  }
  const sperrungen: Meiden[] = [];
  const { locations } = anfrage;
  if (anfrage.costing === 'auto' && locations.length >= 2) {
    quellen.autobahn.refreshIfStale();
    quellen.stadt.refreshIfStale();
    const ends = [locations[0]!, locations[locations.length - 1]!];
    sperrungen.push(...quellen.stadt.near(ends, MAX_MEIDEPUNKTE - MAX_AUTOBAHN), ...quellen.autobahn.near(ends));
  }
  return { sperrungen: sperrungen.slice(0, MAX_MEIDEPUNKTE), parallel };
}

/** Anfrage um Meidepunkte ergänzen (höchstens `MAX_MEIDEPUNKTE`); ohne Punkte unverändert. */
export function mitMeiden(body: Record<string, unknown>, meiden: Meiden[]): Record<string, unknown> {
  return meiden.length ? { ...body, exclude_locations: meiden.slice(0, MAX_MEIDEPUNKTE) } : body;
}
