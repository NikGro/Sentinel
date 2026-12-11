import { ArgusError, cellCorners, type ArgusClient } from './argus.js';
import { voraussichtKey, type Lage } from './lage.js';

/** Wie oft offene Lagevoraussichten erneut versucht und fertige auf eine neuere Vorhersage geprüft werden. */
export const VORAUSSICHT_INTERVALL_MS = 2 * 60_000;

/**
 * Lagevoraussicht: Wertet neue oder geänderte Lagevoraussichten bei Argus Predict aus und zeichnet die Kacheln als Flächen.
 * Rechnet Argus die Vorhersage gerade, bleibt die Lagevoraussicht auf „rechnet“ und wird später erneut versucht.
 * Legt Argus eine neuere Vorhersage vor (täglich, nach einem Training), werden fertige Lagevoraussichten aufgefrischt.
 */
export class VoraussichtService {
  private readonly running = new Set<string>();
  private timer: NodeJS.Timeout | null = null;

  constructor(
    private readonly lage: Lage,
    private readonly argus: ArgusClient,
  ) {}

  start(): void {
    this.lage.on('event', (event) => {
      if (event.type !== 'put' || event.kind !== 'annotation') return;
      const data = (event.entity.data as { typ?: string; voraussicht?: { status: string } | null });
      if (data.typ === 'lagevoraussicht' && data.voraussicht?.status === 'rechnet') void this.evaluate(event.entity.id);
    });
    this.timer = setInterval(() => void this.tick(), VORAUSSICHT_INTERVALL_MS);
    this.timer.unref();
    void this.tick();
  }

  stop(): void {
    if (this.timer) clearInterval(this.timer);
    this.timer = null;
  }

  /** Offene erneut versuchen, fertige bei neuerer Vorhersage auffrischen. */
  async tick(): Promise<void> {
    const all = this.lage.voraussichten();
    if (all.length === 0 || !this.argus.available) return;
    let erzeugt = new Map<string, string>();
    try {
      const status = await this.argus.status();
      erzeugt = new Map(status.projekte.map((p) => [p.name, p.vorhersage?.erzeugt ?? '']));
    } catch {
      // Nicht erreichbar: offene bleiben offen und werden beim nächsten Mal versucht.
    }
    for (const { entity } of all) {
      const v = entity.data.voraussicht!;
      const fresh = erzeugt.get(v.projekt);
      if (v.status === 'rechnet' || (v.status === 'fertig' && fresh && v.stand !== fresh)) await this.evaluate(entity.id);
    }
  }

  /** Eine Lagevoraussicht auswerten. Gleichzeitige Auswertungen derselben Lagevoraussicht werden zusammengelegt. */
  async evaluate(id: string): Promise<void> {
    if (this.running.has(id)) return;
    const found = this.lage.voraussichten().find(({ entity }) => entity.id === id);
    if (!found) return;
    const v = found.entity.data.voraussicht!;
    const key = voraussichtKey(v);
    this.running.add(id);
    try {
      const result = await this.argus.auswertung(v);
      const kacheln = result.zellen.flatMap((z) => {
        const punkte = cellCorners(z.zelleId);
        return punkte ? [{ titel: z.titel, notiz: z.notiz, farbe: z.farbe, punkte, wert: Number(z.faktor.toFixed(3)) }] : [];
      });
      this.lage.applyVoraussicht(id, key, { status: 'fertig', zusammenfassung: result.zusammenfassung, stand: result.erzeugt, kacheln });
    } catch (error) {
      this.lage.applyVoraussicht(id, key, failure(error));
    } finally {
      this.running.delete(id);
    }
  }
}

function failure(error: unknown): { status: 'rechnet' | 'fehler'; meldung: string } {
  if (!(error instanceof ArgusError)) return { status: 'rechnet', meldung: 'Argus Predict ist gerade nicht erreichbar. Neuer Versuch in Kürze.' };
  if (error.status === 409 && error.daten.rechnet === true) return { status: 'rechnet', meldung: 'Argus Predict berechnet die Vorhersage. Die Kacheln erscheinen, sobald sie fertig ist.' };
  if (error.status >= 500) return { status: 'rechnet', meldung: `${error.message} Neuer Versuch in Kürze.` };
  return { status: 'fehler', meldung: error.message };
}
