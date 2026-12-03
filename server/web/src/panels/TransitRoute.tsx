import { signal, useSignal } from '@preact/signals';
import { useEffect } from 'preact/hooks';
import { mapCenter } from '../map';
import { lagekern } from '../map/kern';
import { api, isLocked, newId, saveObject, tables, targetLayer } from '../store';
import type { MapObject } from '../types';

/** Streckeneditor offen? (Knopf „ÖPNV-Strecke“ in der Werkzeugleiste) */
export const routeEditorOpen = signal(false);

interface LineHit {
  id: string;
  ref: string;
  typ: string;
  richtung: string;
  farbe: string | null;
  meter: number | null;
}

interface Line {
  id: string;
  ref: string;
  typ: string;
  nach: string;
  halte: { name: string; lat: number; lon: number }[];
}

interface Evaluation {
  start: number;
  ende: number;
  fehlt: string | null;
  zusammenfassung: string;
  markierung?: MapObject;
}

const nextMinute = () => (Math.floor(Date.now() / 60_000) + 1) * 60_000;
const timeOf = (ms: number) => new Date(ms).toLocaleTimeString('de-DE', { hour: '2-digit', minute: '2-digit' });

/**
 * ÖPNV-Strecke anlegen wie in den Apps: Linie suchen, Richtung, Start/Ende, Abfahrt, Takt, sichtbare Ebenen.
 * Die Regeln (Abschnitt, Fahrweg, Markierung) kommen aus dem gemeinsamen Kern.
 */
export function TransitRouteEditor() {
  if (!routeEditorOpen.value) return null;
  return <Editor />;
}

function Editor() {
  const query = useSignal('');
  const hits = useSignal<LineHit[]>([]);
  const chosen = useSignal<LineHit | null>(null);
  const line = useSignal<{ json: string; data: Line } | null>(null);
  const loading = useSignal(false);
  const start = useSignal(0);
  const ende = useSignal(0);
  const departure = useSignal(nextMinute());
  const takt = useSignal(0);
  const show = useSignal({ fahrzeug: true, strecke: true, halte: true });
  const near = mapCenter();

  useEffect(() => {
    const t = window.setTimeout(async () => {
      const params = new URLSearchParams({ q: query.value.trim() });
      if (near) params.set('lat', String(near.lat)), params.set('lon', String(near.lon));
      try {
        hits.value = (await api<{ linien: LineHit[] }>(`/api/v1/oepnv/linien?${params}`)).linien;
      } catch {
        hits.value = [];
      }
    }, 250);
    return () => window.clearTimeout(t);
  }, [query.value]);

  async function choose(hit: LineHit) {
    chosen.value = hit;
    loading.value = true;
    try {
      const data = await api<Line>(`/api/v1/oepnv/linien/${encodeURIComponent(hit.id)}`);
      const json = JSON.stringify(data);
      line.value = { json, data };
      start.value = lagekern.streckenStart(json, near?.lat ?? 0, near?.lon ?? 0, near !== null);
      ende.value = data.halte.length - 1;
    } catch {
      line.value = null;
    }
    loading.value = false;
  }

  const layer = tables.layer.value[targetLayer.value] && !isLocked(targetLayer.value) ? targetLayer.value : 'lage';
  const l = line.value;
  const result: Evaluation | null = l
    ? (JSON.parse(
        lagekern.strecke(l.json, start.value, ende.value, departure.value, takt.value, show.value.fahrzeug, show.value.strecke, show.value.halte, layer, Date.now()),
      ) as Evaluation)
    : null;
  const directions = chosen.value ? hits.value.filter((h) => h.ref === chosen.value!.ref && h.typ === chosen.value!.typ) : [];
  const close = () => (routeEditorOpen.value = false);

  return (
    <div class="object-editor route-editor">
      <header>
        <strong>{chosen.value ? `Linie ${chosen.value.ref}` : 'ÖPNV-Strecke'}</strong>
        <button class="quiet" onClick={close}>
          Abbrechen
        </button>
      </header>
      {!chosen.value ? (
        <>
          <label class="field">
            <span>Linie</span>
            <input autoFocus placeholder="z. B. U3 oder 269" value={query.value} onInput={(e) => (query.value = e.currentTarget.value)} />
          </label>
          {hits.value.length === 0 && <p class="hint">{query.value.trim() ? `Keine Linie „${query.value}“ im eigenen Bereich.` : 'Keine Linien in der Nähe. Nummer eingeben.'}</p>}
          <ul class="route-hits">
            {hits.value.map((h) => (
              <li key={h.id}>
                <button class="quiet" onClick={() => void choose(h)}>
                  <b>{h.ref}</b> → {h.richtung}
                  {h.meter !== null && <small> {h.meter < 1000 ? `${h.meter} m` : `${(h.meter / 1000).toFixed(1)} km`}</small>}
                </button>
              </li>
            ))}
          </ul>
        </>
      ) : !l || !result ? (
        <p class="hint">{loading.value ? 'Linie wird geladen …' : 'Linie konnte nicht geladen werden.'}</p>
      ) : (
        <>
          <button class="quiet" onClick={() => ((chosen.value = null), (line.value = null))}>
            ← Andere Linie
          </button>
          {directions.length > 1 && (
            <label class="field">
              <span>Richtung</span>
              <select value={chosen.value.id} onChange={(e) => void choose(directions.find((d) => d.id === e.currentTarget.value)!)}>
                {directions.map((d) => (
                  <option key={d.id} value={d.id}>
                    → {d.richtung}
                  </option>
                ))}
              </select>
            </label>
          )}
          <label class="field">
            <span>Start</span>
            <select
              value={result.start}
              onChange={(e) => {
                start.value = Number(e.currentTarget.value);
                ende.value = Math.max(ende.value, start.value + 1);
              }}
            >
              {l.data.halte.slice(0, -1).map((h, i) => (
                <option key={i} value={i}>
                  {h.name}
                </option>
              ))}
            </select>
          </label>
          <label class="field">
            <span>Ende</span>
            <select
              value={result.ende}
              onChange={(e) => {
                ende.value = Number(e.currentTarget.value);
                start.value = Math.min(start.value, ende.value - 1);
              }}
            >
              {l.data.halte.map((h, i) =>
                i === 0 ? null : (
                  <option key={i} value={i}>
                    {h.name}
                  </option>
                ),
              )}
            </select>
          </label>
          <div class="row">
            <label class="field">
              <span>Abfahrt am Start</span>
              <input
                type="time"
                value={timeOf(departure.value)}
                onChange={(e) => {
                  const [hh, mm] = e.currentTarget.value.split(':').map(Number);
                  const d = new Date();
                  d.setHours(hh ?? 0, mm ?? 0, 0, 0);
                  departure.value = d.getTime();
                }}
              />
            </label>
            <button class="quiet" onClick={() => (departure.value = nextMinute())}>
              Jetzt
            </button>
          </div>
          <label class="field">
            <span>Takt</span>
            <select value={takt.value} onChange={(e) => (takt.value = Number(e.currentTarget.value))}>
              {Array.from(lagekern.streckenTakte).map((t) => (
                <option key={t} value={t}>
                  {lagekern.streckenTaktText(t)}
                </option>
              ))}
            </select>
          </label>
          <div class="field">
            <span>Auf der Karte</span>
            {(['fahrzeug', 'strecke', 'halte'] as const).map((k) => (
              <label key={k} class="check">
                <input type="checkbox" checked={show.value[k]} onChange={() => (show.value = { ...show.value, [k]: !show.value[k] })} />
                {{ fahrzeug: 'Fahrzeug', strecke: 'Strecke', halte: 'Halte' }[k]}
              </label>
            ))}
          </div>
          <p class={result.fehlt ? 'error' : 'hint'}>{result.fehlt ?? result.zusammenfassung}</p>
          <button
            class="primary"
            disabled={!result.markierung}
            onClick={() => {
              if (!result.markierung) return;
              saveObject(newId(), result.markierung);
              close();
            }}
          >
            Strecke anlegen
          </button>
        </>
      )}
    </div>
  );
}
