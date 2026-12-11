import { useSignal } from '@preact/signals';
import { useEffect } from 'preact/hooks';
import { api, attempt, del, focusRequest, instanz, layers, newId, notice, put, tables, targetLayer } from '../store';
import type { MapObject, Voraussicht } from '../types';
import { Field, Section, TextInput } from '../ui';

/** Argus Predict: Lagevoraussichten der Instanz und Verwaltung der Projekte (Falldaten, Training, Rückblick-Test). */

interface ProjectSummary {
  name: string;
  beschreibung?: string;
  modell: { trainiertBis?: string; faelle?: number | null; erstellt?: string; runden?: number; merkmale?: number } | null;
  vorhersage: { erzeugt?: string; tage?: string[]; veraltet?: boolean } | null;
  faelleVorhanden?: boolean;
  gebiet?: { name: string; kacheln?: number | null; flaecheKm2?: number | null; stadtteile?: number | null } | null;
}

interface Job {
  beschreibung: string;
  status: 'laeuft' | 'fertig' | 'fehler';
  projekt: string | null;
  protokoll?: string;
}

interface Status {
  verfuegbar: boolean;
  fehler?: string;
  projekte: ProjectSummary[];
  job: Job | null;
}

interface Detail extends ProjectSummary {
  wichtigkeit?: { gruppe: string; prozent: number }[];
  rueckblick?: { zeitraum?: string; faelle?: number; ergebnisse: { verfahren: string; treffer: number; ci95?: number[] }[] };
  faelle?: { gelesen?: number; genutzt?: number; letzterFall?: string };
  letzterImport?: { zeit?: string; zeilenNeu?: number; netto?: number; doppelt?: number; hinweise?: string[] };
  standard?: { geduld?: number; minVerbesserungProzent?: number; minuten?: number };
  training?: { phase?: string; sekunden?: number; versuche?: number; qualitaet?: number | null };
}

const day = (iso?: string) => (iso && /^\d{4}-\d{2}-\d{2}/.test(iso) ? `${iso.slice(8, 10)}.${iso.slice(5, 7)}.${iso.slice(0, 4)}` : (iso ?? '–'));
const isoDay = (d: Date) => d.toLocaleDateString('sv-SE');
const percent = (x: number) => `${(x * 100).toLocaleString('de-DE', { maximumFractionDigits: 1 })} %`;

export function ArgusPanel() {
  const status = useSignal<Status | null>(null);
  const reload = async () => {
    try {
      status.value = await api<Status>('/admin/argus');
    } catch (error) {
      status.value = { verfuegbar: false, fehler: error instanceof Error ? error.message : 'Nicht erreichbar.', projekte: [], job: null };
    }
  };
  useEffect(() => {
    void reload();
    const timer = setInterval(() => void reload(), status.value?.job?.status === 'laeuft' ? 3000 : 15_000);
    return () => clearInterval(timer);
  }, [status.value?.job?.status]);

  const s = status.value;
  if (!s) return <p class="hint">Lade …</p>;
  if (!s.verfuegbar) {
    return (
      <Section title="Argus Predict">
        <p class="hint">{s.fehler ?? 'Argus Predict ist nicht erreichbar.'}</p>
      </Section>
    );
  }
  return (
    <>
      <Forecasts projects={s.projekte.filter((p) => p.modell)} />
      {s.job && (
        <Section title={s.job.status === 'laeuft' ? 'Läuft gerade' : 'Letzter Auftrag'}>
          <p>
            <b>{s.job.beschreibung}</b> {s.job.status === 'fehler' ? '(Fehler)' : s.job.status === 'fertig' ? '(fertig)' : ''}
          </p>
          {s.job.protokoll && <pre class="mono log">{s.job.protokoll.split('\n').slice(-8).join('\n')}</pre>}
        </Section>
      )}
      <Projects projects={s.projekte} reload={reload} />
    </>
  );
}

/** Lagevoraussichten der Instanz anlegen und verwalten (in der App über das Plus auf der Karte). */
function Forecasts(props: { projects: ProjectSummary[] }) {
  const items = Object.values(tables.annotation.value).filter((a) => a.data.typ === 'lagevoraussicht');
  const today = new Date();
  const last = new Date(today.getTime() + 9 * 86_400_000);
  // Zurückliegende Tage hält Argus 28 Tage im Vorrat.
  const first = new Date(today.getTime() - 28 * 86_400_000);
  const draft = useSignal<Voraussicht>({ projekt: '', von: isoDay(today), bis: isoDay(today), vonStunde: 0, bisStunde: 24, ansicht: 'durchschnitt', anzahl: 20 });
  const titel = useSignal('Lagevoraussicht');
  const v = { ...draft.value, projekt: draft.value.projekt || props.projects[0]?.name || '' };
  const change = (patch: Partial<Voraussicht>) => (draft.value = { ...v, ...patch });
  const days = (Date.parse(v.bis) - Date.parse(v.von)) / 86_400_000;
  const valid = v.projekt !== '' && days >= 0 && days <= 9 && (days > 0 || v.vonStunde < v.bisStunde);
  const hours = (from: number, to: number) =>
    Array.from({ length: to - from + 1 }, (_, i) => from + i).map((h) => (
      <option key={h} value={String(h)}>
        {h} Uhr
      </option>
    ));

  const create = () => {
    const layerId = layers.value.some((l) => l.id === targetLayer.value) ? targetLayer.value : 'lage';
    const object: Partial<MapObject> = { layerId, typ: 'lagevoraussicht', titel: titel.value.slice(0, 80), farbe: '#8F1D3A', punkte: [{ lat: 53.55, lon: 10.0 }], voraussicht: v };
    put('annotation', newId(), object);
    notice.value = 'Lagevoraussicht angelegt. Die Kacheln erscheinen, sobald Argus sie berechnet hat.';
  };

  return (
    <Section title={`Lagevoraussicht (${instanz.value === 'haupt' ? 'Hauptinstanz' : (tables.instance.value[instanz.value]?.data.name ?? instanz.value)})`} hint="Argus Predict zeichnet die auffälligsten Kacheln als Flächen auf die Karte. Alle in der Instanz sehen sie.">
      <ul class="list">
        {items.length === 0 && <li class="hint">Noch keine Lagevoraussicht. Unten anlegen oder in der App über das Plus auf der Karte.</li>}
        {items.map((item) => {
          const x = item.data.voraussicht;
          return (
            <li key={item.id}>
              <div>
                <b>{item.data.titel || 'Lagevoraussicht'}</b>
                <br />
                <small class="hint">
                  {x ? `${x.projekt}, ${day(x.von)} ${x.vonStunde} Uhr bis ${day(x.bis)} ${x.bisStunde} Uhr, ${x.ansicht === 'spitzen' ? 'Spitzenstunden' : 'Durchschnitt'}, ${x.anzahl} Kacheln` : ''}
                  {x?.status === 'fertig' ? ` · ${x.zusammenfassung ?? ''}` : x?.meldung ? ` · ${x.meldung}` : ''}
                </small>
              </div>
              <div class="row">
                <button class="quiet" onClick={() => item.data.punkte[0] && (focusRequest.value = { ...item.data.punkte[0], at: Date.now() })}>
                  Zeigen
                </button>
                <button
                  class="danger"
                  onClick={() => {
                    if (confirm(`„${item.data.titel || 'Lagevoraussicht'}“ für alle löschen? Ihre Kacheln verschwinden mit.`)) del('annotation', item.id);
                  }}
                >
                  Löschen
                </button>
              </div>
            </li>
          );
        })}
      </ul>
      {props.projects.length === 0 ? (
        <p class="hint">Noch kein Projekt mit Modell. Unten ein Projekt anlegen und trainieren.</p>
      ) : (
        <>
          <div class="grid2">
            <Field label="Titel">
              <TextInput value={titel.value} onInput={(x) => (titel.value = x)} maxLength={80} />
            </Field>
            <Field label="Projekt">
              <select value={v.projekt} onChange={(e) => change({ projekt: e.currentTarget.value })}>
                {props.projects.map((p) => (
                  <option key={p.name} value={p.name}>
                    {p.name}
                  </option>
                ))}
              </select>
            </Field>
            <Field label="Von">
              <div class="row">
                <input type="date" min={isoDay(first)} max={isoDay(last)} value={v.von} onInput={(e) => change({ von: e.currentTarget.value, bis: e.currentTarget.value > v.bis ? e.currentTarget.value : v.bis })} />
                <select value={String(v.vonStunde)} onChange={(e) => change({ vonStunde: Number(e.currentTarget.value) })}>
                  {hours(0, 23)}
                </select>
              </div>
            </Field>
            <Field label="Bis">
              <div class="row">
                <input type="date" min={v.von} max={isoDay(last)} value={v.bis} onInput={(e) => change({ bis: e.currentTarget.value })} />
                <select value={String(v.bisStunde)} onChange={(e) => change({ bisStunde: Number(e.currentTarget.value) })}>
                  {hours(v.bis > v.von ? 1 : v.vonStunde + 1, 24)}
                </select>
              </div>
            </Field>
            <Field label="Ansicht">
              <select value={v.ansicht} onChange={(e) => change({ ansicht: e.currentTarget.value as Voraussicht['ansicht'] })}>
                <option value="durchschnitt">Durchschnitt</option>
                <option value="spitzen">Spitzenstunden</option>
              </select>
            </Field>
            <Field label="Kacheln">
              <input type="number" min={1} max={100} value={v.anzahl} onInput={(e) => change({ anzahl: Math.min(100, Math.max(1, Number(e.currentTarget.value) || 1)) })} />
            </Field>
          </div>
          <button class="primary" disabled={!valid} onClick={create}>
            Lagevoraussicht anlegen
          </button>
        </>
      )}
    </Section>
  );
}

/** Projekte: anlegen, Falldaten hochladen, trainieren, Rückblick-Test, umbenennen, löschen. */
function Projects(props: { projects: ProjectSummary[]; reload: () => Promise<void> }) {
  const open = useSignal<string | null>(null);
  const name = useSignal('');
  const beschreibung = useSignal('');
  return (
    <Section title="Projekte" hint="Jedes Projekt hat eigene Falldaten und ein eigenes Modell. Falldaten bleiben auf dem Server.">
      <ul class="list">
        {props.projects.length === 0 && <li class="hint">Noch keine Projekte.</li>}
        {props.projects.map((p) => (
          <li key={p.name} class="column">
            <div class="row spread">
              <div>
                <b>{p.name}</b>
                <br />
                <small class="hint">
                  {p.modell ? `Modell bis ${day(p.modell.trainiertBis)}${p.modell.faelle ? `, ${p.modell.faelle} Fälle` : ''}` : p.faelleVorhanden ? 'Falldaten vorhanden, noch kein Modell' : 'Noch keine Falldaten'}
                  {p.vorhersage?.veraltet ? ' · Vorhersage veraltet' : ''}
                </small>
              </div>
              <button class="quiet" onClick={() => (open.value = open.value === p.name ? null : p.name)}>
                {open.value === p.name ? 'Zuklappen' : 'Öffnen'}
              </button>
            </div>
            {open.value === p.name && <ProjectDetail name={p.name} reload={props.reload} close={() => (open.value = null)} />}
          </li>
        ))}
      </ul>
      <div class="grid2">
        <Field label="Neues Projekt">
          <TextInput value={name.value} onInput={(x) => (name.value = x)} placeholder="z. B. hamburg-wed" maxLength={40} />
        </Field>
        <Field label="Beschreibung">
          <TextInput value={beschreibung.value} onInput={(x) => (beschreibung.value = x)} maxLength={200} />
        </Field>
      </div>
      <button
        disabled={!/^[A-Za-z0-9_-]{1,40}$/.test(name.value)}
        onClick={async () => {
          if (await attempt(() => api('/admin/argus/projekte', { method: 'POST', body: { name: name.value, beschreibung: beschreibung.value } }), 'Projekt angelegt.')) {
            name.value = '';
            beschreibung.value = '';
            await props.reload();
          }
        }}
      >
        Projekt anlegen
      </button>
      <p class="hint">Das Gebiet eines Projekts ergibt sich aus den ersten Falldaten: Die äußersten Fälle bilden den Rand, innerhalb Hamburgs.</p>
    </Section>
  );
}

function ProjectDetail(props: { name: string; reload: () => Promise<void>; close: () => void }) {
  const detail = useSignal<Detail | null>(null);
  const file = useSignal<File | null>(null);
  const geduld = useSignal('');
  const verbesserung = useSignal('');
  const minuten = useSignal('');
  const path = `/admin/argus/projekte/${encodeURIComponent(props.name)}`;

  const load = async () => {
    try {
      detail.value = await api<Detail>(path);
    } catch (error) {
      notice.value = error instanceof Error ? error.message : 'Fehler';
    }
  };
  useEffect(() => {
    void load();
    const timer = setInterval(() => void load(), detail.value?.training ? 3000 : 20_000);
    return () => clearInterval(timer);
  }, [props.name, Boolean(detail.value?.training)]);

  const train = async (ziel: 'neu' | 'weiter') => {
    const params = new URLSearchParams({ ziel });
    if (ziel === 'neu') {
      if (geduld.value) params.set('geduld', geduld.value);
      if (verbesserung.value) params.set('verbesserung', verbesserung.value.replace(',', '.'));
      if (minuten.value) params.set('minuten', minuten.value);
    }
    try {
      const response = await fetch(`/api/v1${path}/training?${params}`, {
        method: 'POST',
        credentials: 'same-origin',
        headers: file.value ? { 'content-type': 'text/csv' } : undefined,
        body: file.value ?? undefined,
      });
      const body = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(body.fehler ?? `Fehler ${response.status}`);
      notice.value = ziel === 'neu' ? 'Training gestartet.' : 'Weitertrainieren gestartet.';
      file.value = null;
      await Promise.all([load(), props.reload()]);
    } catch (error) {
      notice.value = error instanceof Error ? error.message : 'Fehler';
    }
  };

  const d = detail.value;
  if (!d) return <p class="hint">Lade …</p>;
  return (
    <div class="argus-detail">
      {d.training && (
        <p>
          <b>Training läuft:</b> {d.training.phase ?? 'Vorbereitung'}
          {d.training.versuche != null ? `, ${d.training.versuche} Versuche` : ''}
          {d.training.qualitaet != null ? `, ${d.training.qualitaet.toLocaleString('de-DE', { maximumFractionDigits: 1 })} % besser` : ''}
          {d.training.sekunden != null ? `, ${Math.round(d.training.sekunden / 60)} Min.` : ''}{' '}
          <button class="quiet" onClick={() => attempt(() => api(`${path}/steuerung`, { method: 'POST', body: { stop: true } }), 'Training wird beendet.')}>
            Beenden
          </button>
        </p>
      )}
      {d.modell && (
        <p class="hint">
          Modell bis {day(d.modell.trainiertBis)}, {d.modell.faelle ?? '–'} Fälle, {d.modell.runden ?? '–'} Runden, {d.modell.merkmale ?? '–'} Merkmale. Vorhersage {d.vorhersage?.tage?.length ? `${day(d.vorhersage.tage[0])} bis ${day(d.vorhersage.tage.at(-1))}` : 'folgt automatisch'}; Argus rechnet sie täglich und nach jedem Training neu.
        </p>
      )}
      {d.gebiet && (
        <p class="hint">
          Gebiet: {d.gebiet.name}
          {d.gebiet.kacheln != null ? `, ${d.gebiet.kacheln} Kacheln` : ''}
          {d.gebiet.flaecheKm2 != null ? `, ${d.gebiet.flaecheKm2.toLocaleString('de-DE')} km²` : ''}
          {d.gebiet.stadtteile != null ? `, ${d.gebiet.stadtteile} Stadtteile` : ''}. Neu trainieren legt es aus den Falldaten fest (äußerste Fälle bilden den Rand, innerhalb Hamburgs).
        </p>
      )}
      {d.faelle && (
        <p class="hint">
          Falldaten: {d.faelle.gelesen ?? '–'} gelesen, {d.faelle.genutzt ?? '–'} genutzt, letzter Fall {day(d.faelle.letzterFall)}.
        </p>
      )}
      {d.letzterImport && (
        <div class="hint">
          Letzter Import{d.letzterImport.zeit ? ` vom ${d.letzterImport.zeit}` : ''}: {d.letzterImport.zeilenNeu ?? '–'} Zeilen, {d.letzterImport.netto ?? '–'} neue Fälle
          {d.letzterImport.doppelt ? `, ${d.letzterImport.doppelt} schon vorhanden` : ''}.
          {(d.letzterImport.hinweise ?? []).length > 0 ? (
            <ul>
              {d.letzterImport.hinweise!.map((h) => (
                <li key={h}>{h}</li>
              ))}
            </ul>
          ) : (
            ' Keine Auffälligkeiten.'
          )}
        </div>
      )}
      <Field label="Falldaten (CSV)">
        <input type="file" accept=".csv,text/csv,text/plain" onChange={(e) => (file.value = e.currentTarget.files?.[0] ?? null)} />
      </Field>
      <div class="grid2">
        <Field label={`Geduld (Versuche, Standard ${d.standard?.geduld ?? '–'})`}>
          <TextInput type="number" value={geduld.value} onInput={(x) => (geduld.value = x)} />
        </Field>
        <Field label={`Mindestverbesserung % (Standard ${d.standard?.minVerbesserungProzent ?? '–'})`}>
          <TextInput value={verbesserung.value} onInput={(x) => (verbesserung.value = x)} />
        </Field>
        <Field label={`Höchstens Minuten (Standard ${d.standard?.minuten ?? '–'})`}>
          <TextInput type="number" value={minuten.value} onInput={(x) => (minuten.value = x)} />
        </Field>
      </div>
      <div class="row">
        <button class="primary" disabled={Boolean(d.training)} onClick={() => train('neu')}>
          Neu trainieren
        </button>
        <button disabled={!d.modell || !file.value || Boolean(d.training)} onClick={() => train('weiter')}>
          Mit neuen Fällen weitertrainieren
        </button>
        <button disabled={!d.modell} onClick={() => attempt(() => api(`${path}/rueckblick`, { method: 'POST' }), 'Rückblick-Test gestartet.')}>
          Rückblick-Test
        </button>
      </div>
      {d.wichtigkeit && d.wichtigkeit.length > 0 && (
        <>
          <h3>Was das Modell nutzt</h3>
          <ul class="bars">
            {d.wichtigkeit.map((w) => (
              <li key={w.gruppe}>
                <span>{w.gruppe}</span>
                <meter min={0} max={100} value={w.prozent} />
                <span class="mono">{w.prozent.toLocaleString('de-DE', { maximumFractionDigits: 1 })} %</span>
              </li>
            ))}
          </ul>
        </>
      )}
      {d.rueckblick && (
        <>
          <h3>Rückblick-Test {d.rueckblick.zeitraum ? `(${d.rueckblick.zeitraum})` : ''}</h3>
          <ul class="bars">
            {d.rueckblick.ergebnisse.map((r) => (
              <li key={r.verfahren}>
                <span>{r.verfahren}</span>
                <span />
                <span class="mono">
                  {percent(r.treffer)}
                  {r.ci95 ? ` (${percent(r.ci95[0] ?? 0)}–${percent(r.ci95[1] ?? 0)})` : ''}
                </span>
              </li>
            ))}
          </ul>
        </>
      )}
      <div class="row">
        <button
          onClick={async () => {
            const target = prompt('Neuer Name', props.name);
            if (target && target !== props.name && (await attempt(() => api(`${path}/umbenennen`, { method: 'POST', body: { name: target } }), 'Projekt umbenannt.'))) {
              props.close();
              await props.reload();
            }
          }}
        >
          Umbenennen
        </button>
        <button
          class="danger"
          onClick={async () => {
            if (!confirm(`„${props.name}“ löschen? Falldaten, Modell und Vorhersage verschwinden.`)) return;
            if (await attempt(() => api(path, { method: 'DELETE' }), 'Projekt gelöscht.')) {
              props.close();
              await props.reload();
            }
          }}
        >
          Löschen
        </button>
      </div>
    </div>
  );
}
