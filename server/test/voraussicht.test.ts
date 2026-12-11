import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ArgusClient } from '../src/argus.js';
import { LAYER_LAGE } from '../src/lage.js';
import { VoraussichtService } from '../src/voraussicht.js';
import { fahnder, newLage } from './helpers.js';

const settings = (over: Record<string, unknown> = {}) => ({
  projekt: 'hamburg',
  von: '2026-12-11',
  bis: '2026-12-13',
  vonStunde: 16,
  bisStunde: 22,
  ansicht: 'durchschnitt',
  anzahl: 2,
  ...over,
});

const voraussicht = (over: Record<string, unknown> = {}) => ({
  layerId: LAYER_LAGE,
  typ: 'lagevoraussicht',
  titel: 'Lagevoraussicht',
  punkte: [{ lat: 53.55, lon: 10.0 }],
  voraussicht: settings(over),
});

const auswertung = {
  projekt: 'hamburg',
  ansicht: 'durchschnitt',
  zusammenfassung: '2 Kacheln, 11.–13.12.',
  hinweise: [],
  stand: 'Vorhersage vom 11.12.2026, 06:00 Uhr',
  erzeugt: '2026-12-11T06:00:00',
  zellen: [
    { zelleId: 'Z500_568000_5942000', rang: 1, faktor: 3.2, farbe: '#8f1d3a', titel: '1. Barmbek-Süd', notiz: 'Rang 1 von 2' },
    { zelleId: 'Z500_568500_5942000', rang: 2, faktor: 2.1, farbe: '#ffe9bf', titel: '2. Uhlenhorst', notiz: 'Rang 2 von 2' },
  ],
};

/** Nachgebauter Rechenkern: antwortet mit `respond(pfad)`. */
function fakeArgus(respond: (path: string) => { status: number; body: unknown }) {
  const calls: string[] = [];
  const fetchImpl = (async (url: string | URL) => {
    const path = String(url).replace('http://argus', '');
    calls.push(path);
    const { status, body } = respond(path);
    return new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
  }) as typeof fetch;
  return { client: new ArgusClient('http://argus', fetchImpl), calls };
}

const kacheln = (lage: ReturnType<typeof newLage>, id: string) => lage.list('annotation').filter((a) => a.data.vorlageId === id);

test('Lagevoraussicht: Auswertung zeichnet Kacheln als Flächen mit Titel und Notiz', async () => {
  const lage = newLage();
  const { client, calls } = fakeArgus(() => ({ status: 200, body: auswertung }));
  const service = new VoraussichtService(lage, client);
  const parent = lage.put(fahnder('a'), 'annotation', 'lv1', voraussicht());
  assert.equal(parent.data.voraussicht?.status, 'rechnet');
  await service.evaluate('lv1');
  assert.match(calls[0]!, /^\/projekte\/hamburg\/auswertung\?von=2026-12-11&bis=2026-12-13&vonStunde=16&bisStunde=22&ansicht=durchschnitt&anzahl=2$/);
  const tiles = kacheln(lage, 'lv1');
  assert.equal(tiles.length, 2);
  const first = tiles.find((t) => t.data.titel === '1. Barmbek-Süd')!;
  assert.equal(first.data.typ, 'flaeche');
  assert.equal(first.data.notiz, 'Rang 1 von 2');
  assert.equal(first.data.farbe, '#8f1d3a');
  assert.equal(first.data.punkte.length, 4);
  assert.equal(first.data.wert, 3.2);
  const done = lage.get('annotation', 'lv1')!.data.voraussicht!;
  assert.equal(done.status, 'fertig');
  assert.equal(done.zusammenfassung, '2 Kacheln, 11.–13.12.');
  assert.equal(done.stand, '2026-12-11T06:00:00');
});

test('Lagevoraussicht: Kacheln sind nur über die Lagevoraussicht änderbar und verschwinden mit ihr', async () => {
  const lage = newLage();
  const { client } = fakeArgus(() => ({ status: 200, body: auswertung }));
  const service = new VoraussichtService(lage, client);
  lage.put(fahnder('a'), 'annotation', 'lv1', voraussicht());
  await service.evaluate('lv1');
  const tile = kacheln(lage, 'lv1')[0]!;
  assert.throws(() => lage.put(fahnder('b'), 'annotation', tile.id, { ...tile.data, titel: 'x' }), /Lagevoraussicht bearbeiten/);
  assert.throws(() => lage.del(fahnder('b'), 'annotation', tile.id), /Lagevoraussicht löschen/);
  // Eine Kachel-Kennung kann ein Client nicht selbst setzen.
  const fake = lage.put(fahnder('b'), 'annotation', 'f1', { layerId: LAYER_LAGE, typ: 'marker', punkte: [{ lat: 53.5, lon: 10 }], vorlageId: 'lv1' });
  assert.equal(fake.data.vorlageId, null);
  lage.del(fahnder('b'), 'annotation', 'lv1');
  assert.equal(kacheln(lage, 'lv1').length, 0);
});

test('Lagevoraussicht: Umbenennen behält den Stand, geänderte Einstellungen rechnen neu', async () => {
  const lage = newLage();
  const { client, calls } = fakeArgus(() => ({ status: 200, body: auswertung }));
  const service = new VoraussichtService(lage, client);
  lage.put(fahnder('a'), 'annotation', 'lv1', voraussicht());
  await service.evaluate('lv1');
  const renamed = lage.put(fahnder('a'), 'annotation', 'lv1', { ...voraussicht(), titel: 'Abend' });
  assert.equal(renamed.data.voraussicht?.status, 'fertig');
  const changed = lage.put(fahnder('a'), 'annotation', 'lv1', voraussicht({ ansicht: 'spitzen' }));
  assert.equal(changed.data.voraussicht?.status, 'rechnet');
  await service.evaluate('lv1');
  assert.match(calls.at(-1)!, /ansicht=spitzen/);
  assert.equal(kacheln(lage, 'lv1').length, 2, 'alte Kacheln ersetzt, nicht verdoppelt');
});

test('Lagevoraussicht: Rechnet Argus noch, bleibt sie offen; ungültige Anfragen werden Fehler', async () => {
  const lage = newLage();
  let reply: { status: number; body: unknown } = { status: 409, body: { fehler: 'Für 13.12. liegt keine Vorhersage vor.', fehlendeTage: ['2026-12-13'], rechnet: true } };
  const { client } = fakeArgus(() => reply);
  const service = new VoraussichtService(lage, client);
  lage.put(fahnder('a'), 'annotation', 'lv1', voraussicht());
  await service.evaluate('lv1');
  let v = lage.get('annotation', 'lv1')!.data.voraussicht!;
  assert.equal(v.status, 'rechnet');
  assert.match(v.meldung, /berechnet die Vorhersage/);
  reply = { status: 404, body: { fehler: 'Projekt hamburg gibt es nicht.' } };
  await service.evaluate('lv1');
  v = lage.get('annotation', 'lv1')!.data.voraussicht!;
  assert.equal(v.status, 'fehler');
  assert.equal(v.meldung, 'Projekt hamburg gibt es nicht.');
});

test('Lagevoraussicht: Ergebnis zu überholten Einstellungen wird verworfen', async () => {
  const lage = newLage();
  let release: () => void = () => {};
  const fetchImpl = (async () => {
    await new Promise<void>((resolve) => (release = resolve));
    return new Response(JSON.stringify(auswertung), { status: 200 });
  }) as typeof fetch;
  const service = new VoraussichtService(lage, new ArgusClient('http://argus', fetchImpl));
  lage.put(fahnder('a'), 'annotation', 'lv1', voraussicht());
  const pending = service.evaluate('lv1');
  lage.put(fahnder('a'), 'annotation', 'lv1', voraussicht({ anzahl: 5 }));
  release();
  await pending;
  assert.equal(lage.get('annotation', 'lv1')!.data.voraussicht!.status, 'rechnet');
  assert.equal(kacheln(lage, 'lv1').length, 0);
});

test('Lagevoraussicht: Zeitraum höchstens 10 Tage, Uhrzeit von vor bis', () => {
  const lage = newLage();
  assert.throws(() => lage.put(fahnder('a'), 'annotation', 'x', voraussicht({ bis: '2026-12-25' })), /höchstens 10 Tage/);
  assert.throws(() => lage.put(fahnder('a'), 'annotation', 'x', voraussicht({ bis: '2026-12-11', vonStunde: 22, bisStunde: 16 })), /Uhrzeit/);
  // Über Nacht (durchgehender Zeitraum): 22 Uhr bis 6 Uhr am Folgetag ist erlaubt.
  lage.put(fahnder('a'), 'annotation', 'nacht', voraussicht({ bis: '2026-12-12', vonStunde: 22, bisStunde: 6 }));
  assert.throws(() => lage.put(fahnder('a'), 'annotation', 'x', { ...voraussicht(), voraussicht: null }), /Einstellungen fehlen/);
});
