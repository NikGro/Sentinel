import assert from 'node:assert/strict';
import { test } from 'node:test';
import { MAX_MEIDEPUNKTE, meidepunkteFuerNavigation, mitMeiden, umfeld, liegtIn, type MeideQuellen } from '../src/reach/avoid.js';

function quellen(stadt: number, autobahn: number, strassen = true): MeideQuellen & { refreshed: string[] } {
  const refreshed: string[] = [];
  const punkte = (n: number) => Array.from({ length: n }, (_, i) => ({ lat: 53.5 + i * 1e-4, lon: 10 }));
  return {
    refreshed,
    stadt: { near: (_p, max) => punkte(Math.min(stadt, max)), refreshIfStale: () => refreshed.push('stadt') },
    autobahn: { near: () => punkte(autobahn), refreshIfStale: () => refreshed.push('autobahn') },
    strassen: { ready: strassen, pointsAhead: () => ({ punkte: [{ lat: 53.6, lon: 10.1 }, { lat: 53.61, lon: 10.1 }] }) },
  };
}

const route = [{ lat: 53.5, lon: 10 }, { lat: 53.6, lon: 10.1 }];

test('Meidepunkte: Sperrungen nur mit dem Auto, zusammen höchstens die Höchstzahl', () => {
  const q = quellen(500, 30);
  const auto = meidepunkteFuerNavigation(q, { costing: 'auto', locations: route });
  assert.equal(auto.sperrungen.length, MAX_MEIDEPUNKTE);
  assert.deepEqual(q.refreshed.sort(), ['autobahn', 'stadt']);
  const fuss = meidepunkteFuerNavigation(quellen(500, 30), { costing: 'pedestrian', locations: route });
  assert.equal(fuss.sperrungen.length, 0);
});

test('Meidepunkte: Parallel-Modus nur mit Straßenverzeichnis, ohne Fahrtrichtung', () => {
  const wunsch = { lat: 53.6, lon: 10.1, kurs: 90, meter: 800 };
  const mit = meidepunkteFuerNavigation(quellen(0, 0), { costing: 'auto', locations: route, parallel: wunsch });
  assert.equal(mit.parallel.length, 2);
  assert.equal(mit.parallel[0]!.heading, undefined);
  const ohne = meidepunkteFuerNavigation(quellen(0, 0, false), { costing: 'auto', locations: route, parallel: wunsch });
  assert.equal(ohne.parallel.length, 0);
});

test('Meidepunkte: Anfrage ohne Punkte bleibt unverändert, sonst begrenzt', () => {
  const body = { locations: [] };
  assert.equal(mitMeiden(body, []), body);
  const viele = Array.from({ length: 400 }, () => ({ lat: 1, lon: 1 }));
  assert.equal((mitMeiden(body, viele).exclude_locations as unknown[]).length, MAX_MEIDEPUNKTE);
});

test('Umfeld: Rechteck um die Punkte mit Rand', () => {
  const u = umfeld(route, 1000)!;
  assert.ok(liegtIn({ lat: 53.505, lon: 10.05 }, u));
  assert.ok(liegtIn({ lat: 53.495, lon: 10 }, u));
  assert.ok(!liegtIn({ lat: 53.4, lon: 10 }, u));
  assert.equal(umfeld([], 1000), null);
});
