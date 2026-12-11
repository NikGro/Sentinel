import { utmToWgs84, type GeoPoint } from './geo.js';

/**
 * Anbindung an Argus Predict, den Rechenkern der Lagevoraussicht (Container `Sentinel-Argus`, nur im internen Netz).
 * Der Rechenkern hält Projekte, Falldaten, Modelle und Vorhersagen; Sentinel reicht die Verwaltung durch und holt
 * Auswertungen für die Karte. Zellen heißen `Z500_<Ost>_<Nord>`: untere linke Ecke einer 500-m-Zelle in ETRS89/UTM 32N.
 */

const CELL_ID = /^Z(\d{2,5})_(\d{5,7})_(\d{6,8})$/;
export const ARGUS_PROJECT = /^[A-Za-z0-9_-]{1,40}$/;

export function cellCorners(zelleId: string): GeoPoint[] | null {
  const match = CELL_ID.exec(zelleId);
  if (!match) return null;
  const size = Number(match[1]);
  const east = Number(match[2]);
  const north = Number(match[3]);
  return [
    utmToWgs84(east, north),
    utmToWgs84(east + size, north),
    utmToWgs84(east + size, north + size),
    utmToWgs84(east, north + size),
  ];
}

/** Antwort des Rechenkerns mit Fehlerstatus; `daten` enthält Zusatzangaben wie `fehlendeTage` oder `rechnet`. */
export class ArgusError extends Error {
  constructor(
    readonly status: number,
    message: string,
    readonly daten: Record<string, unknown> = {},
  ) {
    super(message);
  }
}

export interface ArgusZelle {
  zelleId: string;
  rang: number;
  faktor: number;
  farbe: string;
  titel: string;
  notiz: string;
}

export interface ArgusAuswertung {
  projekt: string;
  ansicht: 'durchschnitt' | 'spitzen';
  zusammenfassung: string;
  hinweise: string[];
  stand: string;
  erzeugt: string;
  zellen: ArgusZelle[];
}

export interface ArgusAbfrage {
  projekt: string;
  von: string;
  bis: string;
  vonStunde: number;
  bisStunde: number;
  ansicht: 'durchschnitt' | 'spitzen';
  anzahl: number;
}

export interface ArgusProjektKurz {
  name: string;
  beschreibung: string;
  modell: { trainiertBis: string; faelle: number | null; erstellt: string } | null;
  vorhersage: { erzeugt: string; tage: string[]; veraltet: boolean } | null;
  faelleVorhanden: boolean;
}

export interface ArgusStatus {
  projekte: ArgusProjektKurz[];
  job: { id: string; projekt: string | null; beschreibung: string; status: string; start: string; protokoll: string } | null;
  standard: Record<string, number>;
}

export class ArgusClient {
  constructor(
    private readonly baseUrl: string,
    private readonly fetchImpl: typeof fetch = fetch,
  ) {}

  get available(): boolean {
    return this.baseUrl !== '';
  }

  /** Ruft den Rechenkern auf. Fehler kommen als `ArgusError` mit dem deutschen Text des Rechenkerns. */
  async request<T = unknown>(method: 'GET' | 'POST' | 'DELETE', path: string, options: { json?: unknown; csv?: Buffer; timeoutMs?: number } = {}): Promise<T> {
    if (!this.available) throw new ArgusError(503, 'Argus Predict ist auf diesem Server nicht eingerichtet.');
    let body: string | Blob | undefined;
    const headers: Record<string, string> = {};
    if (options.csv) {
      body = new Blob([new Uint8Array(options.csv)]);
      headers['Content-Type'] = 'text/csv';
    } else if (options.json !== undefined) {
      body = JSON.stringify(options.json);
      headers['Content-Type'] = 'application/json';
    }
    let response: Response;
    try {
      response = await this.fetchImpl(`${this.baseUrl}${path}`, { method, headers, body, signal: AbortSignal.timeout(options.timeoutMs ?? 30_000) });
    } catch {
      throw new ArgusError(503, 'Argus Predict ist gerade nicht erreichbar.');
    }
    const text = await response.text();
    let data: unknown = null;
    try {
      data = text ? JSON.parse(text) : null;
    } catch {
      throw new ArgusError(502, 'Argus Predict hat eine unlesbare Antwort geschickt.');
    }
    if (!response.ok) {
      const record = (data && typeof data === 'object' ? data : {}) as Record<string, unknown>;
      const { fehler, ...rest } = record;
      throw new ArgusError(response.status, typeof fehler === 'string' ? fehler : `Argus Predict: Fehler ${response.status}`, rest);
    }
    return data as T;
  }

  status(): Promise<ArgusStatus> {
    return this.request<ArgusStatus>('GET', '/status', { timeoutMs: 10_000 });
  }

  auswertung(q: ArgusAbfrage): Promise<ArgusAuswertung> {
    const params = new URLSearchParams({
      von: q.von,
      bis: q.bis,
      vonStunde: String(q.vonStunde),
      bisStunde: String(q.bisStunde),
      ansicht: q.ansicht,
      anzahl: String(q.anzahl),
    });
    return this.request<ArgusAuswertung>('GET', `/projekte/${encodeURIComponent(q.projekt)}/auswertung?${params}`, { timeoutMs: 120_000 });
  }
}
