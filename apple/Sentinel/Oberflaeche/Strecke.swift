import SentinelKern
import SwiftUI

/// Auswahl für das Sheet „ÖPNV-Strecke“: Ausgangspunkt der Suche und Zielebene (Lage oder Sonderbereich).
struct StreckenAuswahl: Identifiable {
    let id = UUID()
    let nahe: GeoPunkt?
    let ebene: String
}

/// ÖPNV-Strecke anlegen: Linie suchen, Richtung wählen, Abschnitt (Start/Ende), Abfahrt und Takt, sichtbare Ebenen.
/// Regeln im Kern (`Streckeneditor`), gleich in Android und Web.
struct StreckenEditor: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let auswahl: StreckenAuswahl

    @State private var text = ""
    @State private var treffer: [LinienTreffer] = []
    @State private var gewaehlt: LinienTreffer?
    @State private var entwurf: Streckenentwurf?
    @State private var laedt = false

    private var editor: Streckeneditor { Streckeneditor.shared }
    private var jetztMs: Int64 { Int64(Date.now.timeIntervalSince1970 * 1000) }

    var body: some View {
        NavigationStack {
            Group {
                if let g = gewaehlt { abschnitt(g) } else { suche }
            }
            .navigationTitle(gewaehlt.map { "Linie \($0.ref)" } ?? "ÖPNV-Strecke")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                if gewaehlt != nil {
                    ToolbarItem(placement: .navigation) {
                        Button("Andere Linie", systemImage: "chevron.backward") { gewaehlt = nil; entwurf = nil }
                    }
                }
            }
        }
        .task(id: text) {
            try? await Task.sleep(for: .milliseconds(250))
            guard let api = modell.api, !Task.isCancelled else { return }
            treffer = (try? await editor.suchen(api: api, text: text, nahe: auswahl.nahe)) ?? []
        }
    }

    private var suche: some View {
        List {
            if treffer.isEmpty {
                Text(text.isEmpty ? "Keine Linien in der Nähe. Nummer eingeben." : "Keine Linie „\(text)“ im eigenen Bereich.")
                    .foregroundStyle(.secondary)
            }
            ForEach(treffer, id: \.id) { t in
                Button { waehlen(t) } label: {
                    HStack(spacing: 10) {
                        Linienschild(name: t.ref, mode: t.typ, eigene: t.farbe, groesse: 15)
                        VStack(alignment: .leading) {
                            Text(t.titel)
                            Text(t.untertitel).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                .tint(.primary)
            }
        }
        .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Linie, z. B. U3 oder 269")
        .accessibilityIdentifier("Liniensuche")
    }

    @ViewBuilder
    private func abschnitt(_ g: LinienTreffer) -> some View {
        if let e = entwurf {
            let halte = e.linie.halte
            let fehlt = editor.fehlt(e: e)
            Form {
                let richtungen = editor.richtungen(treffer: treffer, gewaehlt: g)
                if richtungen.count > 1 {
                    Picker("Richtung", selection: Binding(get: { g.id }, set: { id in if let r = richtungen.first(where: { $0.id == id }) { waehlen(r) } })) {
                        ForEach(richtungen, id: \.id) { r in Text("→ \(r.richtung)").tag(r.id) }
                    }
                }
                Section("Abschnitt") {
                    Picker("Start", selection: Binding(get: { Int(e.start) }, set: { entwurf = editor.mitStart(e: e, i: Int32($0)) })) {
                        ForEach(0..<max(halte.count - 1, 0), id: \.self) { i in Text(halte[i].name).tag(i) }
                    }
                    Picker("Ende", selection: Binding(get: { Int(e.ende) }, set: { entwurf = editor.mitEnde(e: e, i: Int32($0)) })) {
                        ForEach(1..<max(halte.count, 1), id: \.self) { i in Text(halte[i].name).tag(i) }
                    }
                }
                Section("Fahrt") {
                    DatePicker(
                        "Abfahrt am Start",
                        selection: Binding(
                            get: { Date(timeIntervalSince1970: Double(e.abfahrtMs) / 1000) },
                            set: { entwurf = editor.mitAbfahrt(e: e, ms: Int64($0.timeIntervalSince1970 * 1000)) }
                        ),
                        displayedComponents: [.hourAndMinute]
                    )
                    Button("Jetzt") { entwurf = editor.mitAbfahrt(e: e, ms: editor.naechsteMinute(jetztMs: jetztMs)) }
                    Picker("Takt", selection: Binding(get: { Int(editor.takt(e: e)) }, set: { entwurf = editor.mitTakt(e: e, minuten: Int32($0)) })) {
                        ForEach(editor.takte.map { Int(truncating: $0) }, id: \.self) { t in Text(editor.taktText(minuten: Int32(t))).tag(t) }
                    }
                }
                Section("Auf der Karte") {
                    Toggle("Fahrzeug", isOn: Binding(get: { e.fahrzeug }, set: { entwurf = editor.mitEbenen(e: e, fahrzeug: $0, strecke: e.strecke, halte: e.halte) }))
                    Toggle("Strecke", isOn: Binding(get: { e.strecke }, set: { entwurf = editor.mitEbenen(e: e, fahrzeug: e.fahrzeug, strecke: $0, halte: e.halte) }))
                    Toggle("Halte", isOn: Binding(get: { e.halte }, set: { entwurf = editor.mitEbenen(e: e, fahrzeug: e.fahrzeug, strecke: e.strecke, halte: $0) }))
                }
                Section {
                    Button("Strecke anlegen") {
                        _ = modell.lage.markierungSichern(m: editor.markierung(e: e, layerId: auswahl.ebene, jetztMs: jetztMs), id: Lage.companion.neueId())
                        schliessen()
                    }
                    .disabled(fehlt != nil)
                    .accessibilityIdentifier("Strecke anlegen")
                } footer: {
                    Text(fehlt ?? editor.zusammenfassung(e: e)).foregroundStyle(fehlt != nil ? .red : .secondary)
                }
            }
        } else {
            ContentUnavailableView(laedt ? "Linie wird geladen …" : "Linie nicht verfügbar", systemImage: "tram")
        }
    }

    private func waehlen(_ t: LinienTreffer) {
        gewaehlt = t
        laedt = true
        Task {
            if let api = modell.api, let l = try? await editor.linie(api: api, id: t.id) {
                entwurf = editor.neu(linie: l, nahe: auswahl.nahe, jetztMs: jetztMs)
            } else {
                entwurf = nil
            }
            laedt = false
        }
    }
}
