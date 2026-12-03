import { useSignal } from '@preact/signals';
import { useEffect } from 'preact/hooks';
import { mapCenter } from '../map';
import { lagekern, kernStand } from '../map/kern';
import { api, focusRequest, selectedObject } from '../store';

interface PlaceHit {
  id: string;
  titel: string;
  untertitel: string;
  punkt: { lat: number; lon: number };
  art: string;
}

interface ObjectHit {
  schluessel: string;
  titel: string;
  art: string;
  live: boolean;
  ort: [number, number] | null;
}

type SpeechCtor = new () => {
  lang: string;
  interimResults: boolean;
  onresult: ((e: { results: ArrayLike<ArrayLike<{ transcript: string }>> }) => void) | null;
  onend: (() => void) | null;
  start(): void;
  stop(): void;
};

const Speech: SpeechCtor | undefined =
  (window as unknown as { SpeechRecognition?: SpeechCtor; webkitSpeechRecognition?: SpeechCtor }).SpeechRecognition ??
  (window as unknown as { webkitSpeechRecognition?: SpeechCtor }).webkitSpeechRecognition;

/**
 * Suche über der Karte wie in den Apps: Objekte der Lage (aus dem Kern, bewegte mit „live“) und Orte aus der eigenen
 * Ortssuche. Spracheingabe, wenn der Browser sie anbietet.
 */
export function MapSearch() {
  const text = useSignal('');
  const places = useSignal<PlaceHit[]>([]);
  const error = useSignal<string | null>(null);
  const listening = useSignal(false);
  const open = useSignal(false);
  void kernStand.value;
  const objects: ObjectHit[] = text.value.trim() ? (JSON.parse(lagekern.objektsuche(text.value, Date.now())) as ObjectHit[]) : [];

  useEffect(() => {
    places.value = [];
    error.value = null;
    const q = text.value.trim();
    if (q.length < 2) return;
    const t = window.setTimeout(async () => {
      const params = new URLSearchParams({ q });
      const c = mapCenter();
      if (c) params.set('lat', String(c.lat)), params.set('lon', String(c.lon));
      try {
        places.value = (await api<{ treffer: PlaceHit[] }>(`/api/v1/suche?${params}`)).treffer;
      } catch (e) {
        error.value = e instanceof Error ? e.message : 'Suche fehlgeschlagen.';
      }
    }, 220);
    return () => window.clearTimeout(t);
  }, [text.value]);

  function listen() {
    if (!Speech) return;
    const r = new Speech();
    r.lang = 'de-DE';
    r.interimResults = true;
    r.onresult = (e) => {
      const parts = Array.from(e.results).map((x) => x[0]?.transcript ?? '');
      text.value = parts.join(' ');
      open.value = true;
    };
    r.onend = () => (listening.value = false);
    listening.value = true;
    r.start();
  }

  function go(lat: number, lon: number) {
    focusRequest.value = { lat, lon, at: Date.now() };
    open.value = false;
  }

  const show = open.value && text.value.trim().length > 0;
  return (
    <div class="map-search">
      <div class="map-search-field">
        <input
          type="search"
          placeholder="Adresse, Kreuzung, Ort oder Objekt"
          value={text.value}
          onFocus={() => (open.value = true)}
          onInput={(e) => ((text.value = e.currentTarget.value), (open.value = true))}
          onKeyDown={(e) => e.key === 'Escape' && (open.value = false)}
        />
        {Speech && (
          <button class={listening.value ? 'quiet active' : 'quiet'} title="Spracheingabe" aria-label="Spracheingabe" onClick={listen}>
            🎤
          </button>
        )}
      </div>
      {show && (
        <ul class="map-search-results">
          {objects.map((o) => (
            <li key={o.schluessel}>
              <button
                class="quiet"
                onClick={() => {
                  if (o.schluessel.startsWith('markierung:')) selectedObject.value = o.schluessel.slice('markierung:'.length);
                  if (o.ort) go(o.ort[0], o.ort[1]);
                  else open.value = false;
                }}
              >
                <span>
                  <b>{o.titel}</b> <small>{o.art}</small>
                </span>
                {o.live && <span class="live-tag">live</span>}
              </button>
            </li>
          ))}
          {places.value.map((p) => (
            <li key={p.id}>
              <button class="quiet" onClick={() => go(p.punkt.lat, p.punkt.lon)}>
                <span>
                  <b>{p.titel}</b> {p.untertitel && <small>{p.untertitel}</small>}
                </span>
              </button>
            </li>
          ))}
          {error.value && <li class="error">{error.value}</li>}
          {objects.length === 0 && places.value.length === 0 && !error.value && <li class="hint">Keine Treffer.</li>}
        </ul>
      )}
    </div>
  );
}
