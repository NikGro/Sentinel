import { useSignal } from '@preact/signals';
import { api, attempt, del, hiddenLayers, layers, newId, put, tables, targetLayer } from '../store';
import { Section } from '../ui';

const ART_TITEL = { lage: 'Laufende Lage', dauerhaft: 'Dauerhaft', paket: 'Paket', argus: 'Argus Predict' } as const;

/** Ebenen und Pakete: vorbereiten, in die Lage laden, ein- und ausblenden. */
export function LayersPanel() {
  const name = useSignal('');
  const counts = new Map<string, number>();
  for (const o of Object.values(tables.annotation.value)) counts.set(o.data.layerId, (counts.get(o.data.layerId) ?? 0) + 1);

  const toggleHidden = (id: string) => {
    const next = new Set(hiddenLayers.value);
    if (next.has(id)) next.delete(id);
    else next.add(id);
    hiddenLayers.value = next;
  };

  const importFile = async (file: File) => {
    await attempt(async () => {
      const body = JSON.parse(await file.text());
      const result = await api('/admin/ebenen/import', { method: 'POST', body });
      targetLayer.value = result.layerId;
    }, 'Paket als Entwurf importiert.');
  };

  return (
    <>
      <Section title="Ebenen" hint="Entwürfe sieht nur Sentinel Web. „Laden“ macht ein Paket für alle im Einsatz sichtbar.">
        <ul class="list">
          {layers.value.map((layer) => {
            const draft = layer.data.status === 'entwurf';
            const fixed = layer.id === 'lage' || layer.id === 'dauerhaft';
            return (
              <li key={layer.id} class={draft ? 'entwurf' : ''}>
                <input type="checkbox" title="Auf dieser Karte anzeigen" checked={!hiddenLayers.value.has(layer.id)} onChange={() => toggleHidden(layer.id)} />
                <div class="grow">
                  <b>{layer.data.name}</b>
                  <small>
                    {ART_TITEL[layer.data.art]}, {counts.get(layer.id) ?? 0} Objekte{draft ? ', Entwurf' : ''}
                  </small>
                </div>
                {!fixed && (
                  <>
                    <button class={draft ? 'primary' : ''} onClick={() => put('layer', layer.id, { ...layer.data, status: draft ? 'live' : 'entwurf' })}>
                      {draft ? 'Laden' : 'Zurückziehen'}
                    </button>
                    <a class="button quiet" href={`/api/v1/admin/ebenen/${layer.id}/export`} download title="Als Datei sichern">
                      Export
                    </a>
                    <button
                      class="quiet"
                      title="Löschen"
                      onClick={() => {
                        if (confirm(`Ebene „${layer.data.name}“ samt Inhalt löschen?`)) del('layer', layer.id);
                      }}
                    >
                      ✕
                    </button>
                  </>
                )}
              </li>
            );
          })}
        </ul>
      </Section>

      <Section title="Paket vorbereiten" hint="Neues Paket anlegen, dann über der Karte als Zielebene wählen und Marker setzen. Die Kräfte sehen es erst nach dem Laden.">
        <div class="row">
          <input placeholder="Name, z. B. Einsatz Dienstag" maxLength={60} value={name.value} onInput={(e) => (name.value = e.currentTarget.value)} />
          <button
            class="primary"
            disabled={!name.value.trim()}
            onClick={() => {
              const id = `paket-${newId().slice(0, 10)}`;
              if (put('layer', id, { name: name.value.trim(), art: 'paket', status: 'entwurf', beschreibung: '' })) {
                targetLayer.value = id;
                name.value = '';
              }
            }}
          >
            Anlegen
          </button>
        </div>
        <label class="button">
          Paketdatei importieren
          <input
            type="file"
            accept="application/json,.json"
            hidden
            onChange={(e) => {
              const file = e.currentTarget.files?.[0];
              if (file) void importFile(file);
              e.currentTarget.value = '';
            }}
          />
        </label>
      </Section>

    </>
  );
}
