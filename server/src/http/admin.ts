import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { LageError } from '../lage.js';
import { RateLimiter, randomToken } from '../security.js';
import { ENTITY_SCHEMAS } from '../schemas.js';
import { HttpError, SESSION_COOKIE, type Guards, type Services } from './app.js';
import { registerArgusRoutes } from './argus.js';

const loginBody = z.object({ passwort: z.string().min(1).max(200) });
const passwordBody = z.object({ aktuell: z.string().min(1).max(200), neu: z.string().min(12).max(200) });
const pajBody = z.object({ email: z.string().email().max(120), passwort: z.string().min(1).max(200) });
const packageBody = z.object({
  format: z.literal('sentinel-paket/1'),
  ebene: ENTITY_SCHEMAS.layer,
  objekte: z.array(ENTITY_SCHEMAS.annotation).max(5000),
});

/** Routen der Kommandozentrale: Anmeldung, Geräteverwaltung, Tracker-Anbieter, Pakete und Argus Predict. */
export function registerAdminRoutes(app: FastifyInstance, services: Services, guards: Guards): void {
  const { auth, lage, hub, db, config, argus, paj, vault, releases, reach, unknownTrackers, mapkit } = services;
  const loginLimiter = new RateLimiter(6, 10 * 60_000);
  const zentrale = { id: 'zentrale', role: 'zentrale' } as const;

  app.post('/api/v1/admin/login', async (request, reply) => {
    guards.limit(loginLimiter, request);
    const body = loginBody.safeParse(request.body);
    const session = body.success ? await auth.login(body.data.passwort) : null;
    if (!session) throw new HttpError(401, 'Passwort ist nicht korrekt.');
    reply.setCookie(SESSION_COOKIE, session.token, {
      httpOnly: true,
      secure: config.production,
      sameSite: 'strict',
      path: '/',
      expires: new Date(session.expiresAt),
    });
    return { ok: true };
  });

  app.post('/api/v1/admin/logout', async (request, reply) => {
    auth.logout(request.cookies[SESSION_COOKIE]);
    reply.clearCookie(SESSION_COOKIE, { path: '/' });
    return { ok: true };
  });

  app.get('/api/v1/admin/status', async (request) => {
    guards.admin(request);
    return {
      zugangscode: auth.joinCode,
      geraete: auth.devices(),
      tracker: {
        h02Port: config.trackerPort,
        unbekannt: [...unknownTrackers].map(([kennung, zuletzt]) => ({ kennung, zuletzt })),
        paj: { aktiv: paj.active, fehler: paj.lastError },
      },
      argus: { verfuegbar: argus.available },
      routing: reach.routingConfigured,
      sperrungen: {
        tomtom: services.incidents.configured,
        tomtomAbschnitte: services.incidents.count,
        tomtomStand: services.incidents.loadedAt,
        tomtomFehler: services.incidents.lastError,
        autobahn: services.closures.count,
      },
      oepnv: { linien: services.oepnv.count, stand: services.oepnv.loadedAt, fehler: services.oepnv.lastError },
      karte: mapkit.configured ? 'apple' : 'osm',
      release: releases.current(),
      sidestoreQuelle: `${config.publicUrl}/sidestore/source.json`,
    };
  });

  app.get('/api/v1/admin/mapkit-token', async (request) => {
    guards.admin(request);
    const token = mapkit.issue();
    if (!token) throw new HttpError(404, 'Apple Maps ist auf diesem Server nicht eingerichtet.');
    return { token };
  });

  app.post('/api/v1/admin/zugangscode', async (request) => {
    guards.admin(request);
    db.audit('zentrale', 'zugangscode.erneuert');
    return { zugangscode: auth.rotateJoinCode() };
  });

  app.post('/api/v1/admin/geraete/:id/sperren', async (request) => {
    guards.admin(request);
    const { id } = request.params as { id: string };
    auth.revokeDevice(id);
    hub.disconnect(id);
    lage.del(zentrale, 'member', id);
    return { ok: true };
  });

  app.post('/api/v1/admin/passwort', async (request, reply) => {
    guards.zentrale(request);
    const body = passwordBody.safeParse(request.body);
    if (!body.success) throw new HttpError(400, 'Das neue Passwort braucht mindestens 12 Zeichen.');
    if (!(await auth.changePassword(body.data.aktuell, body.data.neu))) throw new HttpError(403, 'Aktuelles Passwort ist nicht korrekt.');
    reply.clearCookie(SESSION_COOKIE, { path: '/' });
    return { ok: true };
  });

  // ───────────── TomTom (Sperrungen) ─────────────

  app.put('/api/v1/admin/tomtom', async (request) => {
    guards.admin(request);
    const body = z.object({ schluessel: z.string().trim().min(10).max(200) }).safeParse(request.body);
    if (!body.success) throw new HttpError(400, 'Schlüssel der TomTom-API angeben.');
    db.setKv('tomtom', vault.seal(body.data.schluessel));
    db.audit('zentrale', 'tomtom.eingerichtet');
    await services.incidents.refresh();
    return { ok: true, fehler: services.incidents.lastError, abschnitte: services.incidents.count };
  });

  app.delete('/api/v1/admin/tomtom', async (request) => {
    guards.admin(request);
    db.deleteKv('tomtom');
    services.incidents.replace([]);
    db.audit('zentrale', 'tomtom.entfernt');
    return { ok: true };
  });

  // ───────────── PAJ ─────────────

  app.put('/api/v1/admin/paj', async (request) => {
    guards.admin(request);
    const body = pajBody.safeParse(request.body);
    if (!body.success) throw new HttpError(400, 'E-Mail und Passwort des PAJ-Kontos angeben.');
    const credentials = { email: body.data.email, password: body.data.passwort };
    db.setKv('paj', vault.seal(JSON.stringify(credentials)));
    paj.configure(credentials);
    db.audit('zentrale', 'paj.eingerichtet');
    return { ok: true };
  });

  app.delete('/api/v1/admin/paj', async (request) => {
    guards.admin(request);
    db.deleteKv('paj');
    paj.configure(null);
    db.audit('zentrale', 'paj.entfernt');
    return { ok: true };
  });

  app.get('/api/v1/admin/paj/geraete', async (request) => {
    guards.admin(request);
    try {
      return { geraete: await paj.listDevices() };
    } catch (error) {
      throw new HttpError(502, error instanceof Error ? error.message : 'PAJ nicht erreichbar.');
    }
  });

  // ───────────── Argus Predict ─────────────
  registerArgusRoutes(app, services, guards);

  // ───────────── Pakete ─────────────

  app.get('/api/v1/admin/ebenen/:id/export', async (request, reply) => {
    guards.admin(request);
    const { id } = request.params as { id: string };
    const layer = lage.get('layer', id);
    if (!layer) throw new HttpError(404, 'Ebene nicht gefunden.');
    const objekte = lage.list('annotation').filter((a) => a.data.layerId === id).map((a) => a.data);
    reply.header('Content-Disposition', `attachment; filename="sentinel-paket-${id}.json"`);
    return { format: 'sentinel-paket/1', ebene: layer.data, objekte };
  });

  app.post('/api/v1/admin/ebenen/import', { bodyLimit: 8 * 1024 * 1024 }, async (request) => {
    guards.admin(request);
    const body = packageBody.safeParse(request.body);
    if (!body.success) throw new HttpError(400, 'Die Datei ist kein gültiges Sentinel-Paket.');
    const layerId = `paket-${randomToken(6)}`;
    try {
      db.transaction(() => {
        lage.put(zentrale, 'layer', layerId, { ...body.data.ebene, art: 'paket', status: 'entwurf' });
        for (const objekt of body.data.objekte) lage.put(zentrale, 'annotation', randomToken(9), { ...objekt, layerId });
      });
    } catch (error) {
      throw new HttpError(400, error instanceof LageError ? error.message : 'Import fehlgeschlagen.');
    }
    db.audit('zentrale', 'paket.importiert', body.data.ebene.name);
    return { layerId };
  });

  // ───────────── Nachvollziehbarkeit ─────────────

  app.get('/api/v1/admin/protokoll', async (request) => {
    guards.admin(request);
    return { eintraege: db.sql.prepare('SELECT ts, actor, action, detail FROM audit ORDER BY id DESC LIMIT 300').all() };
  });

  app.get('/api/v1/admin/export', async (request, reply) => {
    guards.admin(request);
    reply.header('Content-Disposition', `attachment; filename="sentinel-lage-${new Date().toISOString().slice(0, 10)}.json"`);
    return { format: 'sentinel-lage/1', erstellt: new Date().toISOString(), ...lage.snapshot(), bestreifung: lage.coverage() };
  });
}
