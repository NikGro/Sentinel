import { signal } from '@preact/signals';
import { lagekern } from '../map/kern';
import { api } from '../store';

/** Angebot nach Klick auf ein Objekt mit Verlauf (Fahnder, Fahrzeug, Ziel, Markierung mit Tracker). */
export const historyOffer = signal<{ schluessel: string; titel: string } | null>(null);
/** Laufender Verlauf; `stamp` zählt Änderungen (Karte zeichnet neu). */
export const history = signal<{ titel: string; art: string; id: string; stamp: number; anteil: number; stelle: string | null; punkt: [number, number] | null } | null>(null);

const midnight = () => new Date(new Date().setHours(0, 0, 0, 0)).getTime();
const toInput = (ms: number) => {
  const d = new Date(ms - new Date(ms).getTimezoneOffset() * 60_000);
  return d.toISOString().slice(0, 16);
};

async function load(von: number, bis: number, titel: string, frei: boolean) {
  const h = history.value;
  if (!h) return;
  const params = new URLSearchParams({ art: h.art, id: h.id, von: String(Math.round(von)), bis: String(Math.round(bis)) });
  try {
    const antwort = await api<unknown>(`/api/v1/spur?${params}`);
    lagekern.verlaufGeladen(JSON.stringify(antwort), titel, von, bis, frei);
  } catch {
    lagekern.verlaufGeladen('{"punkte":[]}', titel, von, bis, frei);
  }
  if (history.value) history.value = { ...history.value, stamp: history.value.stamp + 1, anteil: 1, stelle: null, punkt: null };
}

/** Verlauf beginnen (wie „Verlauf“ in der Kurzübersicht der Apps), Vorgabe vier Stunden. */
export function startHistory(schluessel: string, titel: string): void {
  historyOffer.value = null;
  const q = lagekern.verlaufBeginnen(schluessel, titel);
  if (!q) return;
  const { art, id } = JSON.parse(q) as { art: string; id: string };
  history.value = { titel, art, id, stamp: 0, anteil: 1, stelle: null, punkt: null };
  const z = (JSON.parse(lagekern.verlaufZeitraeume(Date.now(), midnight())) as { titel: string; von: number; bis: number }[])[1]!;
  void load(z.von, z.bis, z.titel, false);
}

/** Angeklickte Stelle auf der Karte: Regler dorthin, Werte anzeigen. `true`, wenn die Stelle auf der Spur lag. */
export function historyClick(lat: number, lon: number): boolean {
  if (!history.value) return false;
  const st = lagekern.verlaufStelle(lat, lon, 60);
  if (!st) return false;
  const s = JSON.parse(st) as { anteil: number; ort: [number, number]; text: string };
  history.value = { ...history.value, anteil: s.anteil, stelle: s.text, punkt: s.ort };
  return true;
}

function close() {
  lagekern.verlaufBeenden();
  history.value = null;
}

/** Leiste unten wie in den Apps: Zeitraum (Vorgaben oder von–bis), Regler, Werte, schließen. */
export function HistoryBar() {
  const offer = historyOffer.value;
  const h = history.value;
  if (!h) {
    if (!offer) return null;
    return (
      <div class="history-offer">
        <button onClick={() => startHistory(offer.schluessel, offer.titel)}>Verlauf von {offer.titel}</button>
        <button class="quiet" onClick={() => (historyOffer.value = null)} aria-label="Schließen">
          ✕
        </button>
      </div>
    );
  }
  void h.stamp;
  const presets = JSON.parse(lagekern.verlaufZeitraeume(Date.now(), midnight())) as { titel: string; von: number; bis: number }[];
  const current = lagekern.verlaufZeitraum();
  const bei = lagekern.verlaufBei(h.anteil);
  const info = bei ? (JSON.parse(bei) as { zeit: number; ort: [number, number] | null; text: string }) : null;
  const custom = current && !presets.some((p) => p.titel === current);
  return (
    <div class="history-bar">
      <header>
        <div>
          <strong>Verlauf {h.titel}</strong>
          <small>{lagekern.verlaufZusammenfassung()}</small>
        </div>
        <button class="quiet" onClick={close}>
          Schließen
        </button>
      </header>
      <div class="history-ranges">
        {presets.map((p) => (
          <button key={p.titel} class={current === p.titel ? 'active' : ''} onClick={() => void load(p.von, p.bis, p.titel, false)}>
            {p.titel}
          </button>
        ))}
        {custom && <button class="active">{current}</button>}
      </div>
      <form
        class="history-free"
        onSubmit={(e) => {
          e.preventDefault();
          const f = new FormData(e.currentTarget);
          const von = new Date(String(f.get('von'))).getTime();
          const bis = Math.min(new Date(String(f.get('bis'))).getTime(), Date.now());
          if (Number.isFinite(von) && Number.isFinite(bis)) void load(von, bis, '', true);
        }}
      >
        <label>
          Von <input type="datetime-local" name="von" defaultValue={toInput(midnight())} />
        </label>
        <label>
          bis <input type="datetime-local" name="bis" defaultValue={toInput(Date.now())} />
        </label>
        <button type="submit">Laden</button>
      </form>
      {info && (
        <>
          <input
            type="range"
            min={0}
            max={1000}
            value={Math.round(h.anteil * 1000)}
            onInput={(e) => (history.value = { ...h, anteil: Number(e.currentTarget.value) / 1000, stelle: null, punkt: null })}
          />
          <small>{h.stelle ?? info.text}</small>
        </>
      )}
    </div>
  );
}
