import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ARGUS_PROJECT, ArgusError, type ArgusStatus } from '../argus.js';
import { HttpError, parse, type Guards, type Services } from './app.js';

/** Falldaten als CSV; Argus Predict nimmt bis 200 MB an. */
const MAX_CSV_BYTES = 200 * 1024 * 1024;

const projectParams = z.object({ projekt: z.string().regex(ARGUS_PROJECT) });
const createBody = z.object({ name: z.string().regex(ARGUS_PROJECT, 'Name: Buchstaben, Ziffern, - und _ (höchstens 40).'), beschreibung: z.string().max(200).default('') });
const renameBody = z.object({ name: z.string().regex(ARGUS_PROJECT, 'Name: Buchstaben, Ziffern, - und _ (höchstens 40).') });
const trainingQuery = z.object({
  ziel: z.enum(['neu', 'weiter']).default('neu'),
  geduld: z.coerce.number().int().min(1).max(10_000).optional(),
  verbesserung: z.coerce.number().min(0).max(100).optional(),
  minuten: z.coerce.number().min(1).max(24 * 60).optional(),
});
const controlBody = z.object({
  stop: z.boolean().optional(),
  geduld: z.number().int().min(1).max(10_000).nullable().optional(),
  minVerbesserungProzent: z.number().min(0).max(100).nullable().optional(),
  minuten: z.number().min(1).max(24 * 60).nullable().optional(),
});

/**
 * Argus Predict: Projekte für die Lagevoraussicht (alle) und Verwaltung (Kommandozentrale und App): Projekte, Falldaten,
 * Training, Rückblick-Test. Der Server reicht an den Rechenkern durch; Falldaten werden hier nicht gespeichert.
 */
export function registerArgusRoutes(app: FastifyInstance, services: Services, guards: Guards): void {
  const { argus, db } = services;

  const call = async <T>(fn: () => Promise<T>): Promise<T> => {
    try {
      return await fn();
    } catch (error) {
      if (error instanceof ArgusError) throw new HttpError(error.status >= 500 ? 503 : error.status, error.message);
      throw error;
    }
  };
  const project = (params: unknown) => encodeURIComponent(parse(projectParams, params, 'Projekt nicht gefunden.').projekt);

  /** Projekte mit Modell, für die Auswahl in der Lagevoraussicht. */
  app.get('/api/v1/argus/projekte', async (request) => {
    guards.actor(request);
    if (!argus.available) return { verfuegbar: false, projekte: [] };
    try {
      const status = await argus.status();
      return {
        verfuegbar: true,
        projekte: status.projekte
          .filter((p) => p.modell !== null)
          .map((p) => ({ name: p.name, beschreibung: p.beschreibung, trainiertBis: p.modell?.trainiertBis ?? '', tage: p.vorhersage?.tage ?? [] })),
      };
    } catch (error) {
      return { verfuegbar: false, projekte: [], fehler: error instanceof Error ? error.message : 'Argus Predict ist nicht erreichbar.' };
    }
  });

  app.get('/api/v1/admin/argus', async (request) => {
    guards.admin(request);
    if (!argus.available) return { verfuegbar: false, fehler: 'Argus Predict ist auf diesem Server nicht eingerichtet.', projekte: [], job: null };
    try {
      const status: ArgusStatus = await argus.status();
      return { verfuegbar: true, ...status };
    } catch (error) {
      return { verfuegbar: false, fehler: error instanceof Error ? error.message : 'Argus Predict ist nicht erreichbar.', projekte: [], job: null };
    }
  });

  app.post('/api/v1/admin/argus/projekte', async (request) => {
    const actor = guards.admin(request);
    const body = parse(createBody, request.body);
    const result = await call(() => argus.request('POST', '/projekte', { json: body }));
    db.audit(actor.id, 'argus.projekt.angelegt', body.name);
    return result;
  });

  app.get('/api/v1/admin/argus/projekte/:projekt', async (request) => {
    guards.admin(request);
    return call(() => argus.request('GET', `/projekte/${project(request.params)}`));
  });

  app.delete('/api/v1/admin/argus/projekte/:projekt', async (request) => {
    const actor = guards.admin(request);
    const name = project(request.params);
    const result = await call(() => argus.request('DELETE', `/projekte/${name}`));
    db.audit(actor.id, 'argus.projekt.geloescht', decodeURIComponent(name));
    return result;
  });

  app.post('/api/v1/admin/argus/projekte/:projekt/umbenennen', async (request) => {
    const actor = guards.admin(request);
    const name = project(request.params);
    const body = parse(renameBody, request.body);
    const result = await call(() => argus.request('POST', `/projekte/${name}/umbenennen`, { json: body }));
    db.audit(actor.id, 'argus.projekt.umbenannt', `${decodeURIComponent(name)} → ${body.name}`);
    return result;
  });

  app.post('/api/v1/admin/argus/projekte/:projekt/steuerung', async (request) => {
    guards.admin(request);
    const body = parse(controlBody, request.body);
    return call(() => argus.request('POST', `/projekte/${project(request.params)}/steuerung`, { json: body }));
  });

  app.post('/api/v1/admin/argus/projekte/:projekt/rueckblick', async (request) => {
    guards.admin(request);
    return call(() => argus.request('POST', `/projekte/${project(request.params)}/rueckblick`));
  });

  app.post('/api/v1/admin/argus/projekte/:projekt/vorhersage', async (request) => {
    guards.admin(request);
    return call(() => argus.request('POST', `/projekte/${project(request.params)}/vorhersage`));
  });

  // Training mit oder ohne neue Falldaten (CSV im Rumpf). Neu: Fälle ersetzen; weiter: Fälle anhängen.
  app.register(async (scope) => {
    scope.addContentTypeParser('*', { parseAs: 'buffer', bodyLimit: MAX_CSV_BYTES }, (_request, body, done) => done(null, body));
    scope.post('/api/v1/admin/argus/projekte/:projekt/training', { bodyLimit: MAX_CSV_BYTES }, async (request) => {
      const actor = guards.admin(request);
      const name = project(request.params);
      const query = parse(trainingQuery, request.query);
      const params = new URLSearchParams({ ziel: query.ziel });
      if (query.geduld !== undefined) params.set('geduld', String(query.geduld));
      if (query.verbesserung !== undefined) params.set('verbesserung', String(query.verbesserung));
      if (query.minuten !== undefined) params.set('minuten', String(query.minuten));
      const csv = Buffer.isBuffer(request.body) && request.body.length > 0 ? request.body : undefined;
      const result = await call(() => argus.request('POST', `/projekte/${name}/training?${params}`, { csv, timeoutMs: 300_000 }));
      db.audit(actor.id, query.ziel === 'neu' ? 'argus.training.neu' : 'argus.training.weiter', `${decodeURIComponent(name)}${csv ? `, ${csv.length} Bytes Falldaten` : ''}`);
      return result;
    });
  });
}
