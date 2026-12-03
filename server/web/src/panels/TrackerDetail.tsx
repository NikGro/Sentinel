import { useSignal } from '@preact/signals';
import { useEffect } from 'preact/hooks';
import { kernStand, lagekern } from '../map/kern';
import { api, attempt, tables } from '../store';

interface Zeile { titel: string; wert: string; warnung: boolean }
interface Nachricht { ts: number; text: string; richtung: 'ein' | 'aus' }
interface Antwort { status: Record<string, unknown> & { nachrichten: Nachricht[] }; empfang: boolean }

/**
 * Ein Tracker wie in den Apps: Zustand (alle 5 s nachgeladen), Zuordnung, Befehle über die Datenverbindung (nur
 * SinoTrack) und die letzten Nachrichten. Regeln und Texte kommen aus dem gemeinsamen Kern.
 */
export function TrackerDetail({ id }: { id: string }) {
  const antwort = useSignal<Antwort | null>(null);
  const intervall = useSignal(30);
  const eigener = useSignal('');
  const busy = useSignal(false);
  const tracker = tables.tracker.value[id];
  void kernStand.value;

  const reload = async () => {
    try {
      antwort.value = await api<Antwort>(`/trackers/${id}/status`);
    } catch {
      /* nächster Versuch in 5 s */
    }
  };
  useEffect(() => {
    intervall.value = tracker?.data.intervall ?? 30;
    void reload();
    const timer = window.setInterval(() => void reload(), 5000);
    return () => window.clearInterval(timer);
  }, [id]);

  if (!tracker) return null;
  const jetzt = Date.now();
  const a = antwort.value;
  const zeilen: Zeile[] = a ? JSON.parse(lagekern.trackerZeilen(id, JSON.stringify(a.status), jetzt)) : [];
  const zuordnungen: { art: string; name: string }[] = JSON.parse(lagekern.trackerZuordnungen(id));
  const empfang = a?.empfang ?? true;
  const sinotrack = tracker.data.anbieter === 'sinotrack';

  const send = (body: unknown) => {
    busy.value = true;
    void attempt(async () => {
      const r = await api<{ sofort: boolean }>(`/trackers/${id}/befehl`, { method: 'POST', body });
      alert(r.sofort ? 'Befehl gesendet.' : 'Der Tracker ist gerade nicht verbunden; der Befehl geht mit seiner nächsten Meldung raus.');
      await reload();
    }).finally(() => (busy.value = false));
  };

  return (
    <div class="tracker-detail">
      <h3>Zustand</h3>
      {a ? (
        <dl class="zustand">
          {zeilen.map((z) => (
            <>
              <dt>{z.titel}</dt>
              <dd class={`${z.warnung ? 'error' : ''} ${z.titel === 'Statuswort' ? 'mono' : ''}`}>{z.wert}</dd>
            </>
          ))}
        </dl>
      ) : (
        <p class="hint">Zustand wird geladen …</p>
      )}
      <p class="hint">{lagekern.trackerZustandHinweis(id)}</p>

      <h3>Zugeordnet</h3>
      {zuordnungen.length === 0 ? (
        <p class="hint">Keinem Ziel, Fahrzeug oder keiner Markierung zugeordnet.</p>
      ) : (
        <ul class="plain">
          {zuordnungen.map((z) => (
            <li key={z.art + z.name}>
              {z.name} <small class="hint">{z.art}</small>
            </li>
          ))}
        </ul>
      )}

      {sinotrack && (
        <>
          <h3>Befehle über die Datenverbindung</h3>
          <fieldset disabled={busy.value || !empfang} class="stack">
            <div class="row">
              <select value={String(intervall.value)} onChange={(e) => (intervall.value = Number(e.currentTarget.value))}>
                {Array.from(lagekern.trackerIntervalle()).map((s) => (
                  <option key={s} value={s}>
                    {lagekern.trackerIntervallText(s)}
                  </option>
                ))}
              </select>
              <button onClick={() => send({ art: 'intervall', sekunden: intervall.value })}>Intervall senden</button>
              <button onClick={() => send({ art: 'scharf' })}>Alarm scharf</button>
              <button onClick={() => send({ art: 'unscharf' })}>Alarm unscharf</button>
            </div>
            <div class="row">
              <input
                class="mono grow"
                value={eigener.value}
                placeholder={lagekern.trackerBefehlVorlage(id)}
                onInput={(e) => (eigener.value = e.currentTarget.value)}
                spellcheck={false}
                autocomplete="off"
              />
              <button disabled={!lagekern.trackerBefehlGueltig(id, eigener.value)} onClick={() => send({ art: 'eigen', text: eigener.value.trim() })}>
                Eigenen Befehl senden
              </button>
            </div>
          </fieldset>
          <p class="hint">{lagekern.trackerBefehlHinweis(empfang)}</p>
        </>
      )}

      {a && a.status.nachrichten.length > 0 && (
        <>
          <h3>Letzte Nachrichten</h3>
          <ul class="plain messages">
            {a.status.nachrichten.map((n, i) => (
              <li key={i}>
                <small class={n.richtung === 'ein' ? 'hint' : 'accent'}>{lagekern.trackerNachrichtTitel(n.ts, n.richtung)}</small>
                <code>{n.text}</code>
              </li>
            ))}
          </ul>
          <p class="hint">Rohdaten, wie sie am Server ankommen; nur bis zum nächsten Neustart des Servers.</p>
        </>
      )}
    </div>
  );
}
