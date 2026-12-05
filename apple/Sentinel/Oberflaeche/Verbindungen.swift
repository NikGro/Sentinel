import SentinelKern
import SwiftUI

/// Zu Fuß mit Bus und Bahn: Verbindungen zum Navigationsziel, dann die Schrittfolge (aktueller Schritt hervorgehoben).
/// Die gewählte Verbindung zeichnet die Karte statt der Fußroute. Gleich aufgebaut wie auf Android.
struct VerbindungenAnsicht: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let von: GeoPunkt?
    let nach: GeoPunkt?
    @State private var liste: [Oepnvverbindung]?

    private var v: Verbindungen { Verbindungen.shared }

    var body: some View {
        NavigationStack {
            Group {
                if let gewaehlt = modell.oepnvVerbindung { schritte(gewaehlt) } else { auswahl }
            }
            .navigationTitle(modell.oepnvVerbindung.map { v.titel(v: $0) } ?? "Mit Bus und Bahn")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen") { schliessen() } }
                if modell.oepnvVerbindung != nil {
                    ToolbarItem(placement: .navigation) {
                        Button("Andere Verbindung", systemImage: "chevron.backward") { modell.oepnvVerbindung = nil }
                    }
                }
            }
        }
        .task {
            guard let api = modell.api, let von, let nach else { liste = []; return }
            liste = (try? await v.laden(api: api, von: von, nach: nach)) ?? []
        }
    }

    @ViewBuilder
    private var auswahl: some View {
        if let liste {
            if liste.isEmpty {
                ContentUnavailableView("Keine Verbindung gefunden", systemImage: "tram")
            } else {
                List(liste.indices, id: \.self) { i in
                    let c = liste[i]
                    Button { modell.oepnvVerbindung = c } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(v.titel(v: c)).font(.headline)
                            Text(v.untertitel(v: c)).font(.footnote).foregroundStyle(.secondary)
                            HStack(spacing: 6) {
                                ForEach(Array(v.linien(v: c).enumerated()), id: \.offset) { _, a in
                                    Linienschild(name: a.name, mode: a.mode)
                                }
                            }
                        }
                    }
                    .tint(.primary)
                }
            }
        } else {
            ProgressView("Verbindungen werden gesucht …").frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func schritte(_ c: Oepnvverbindung) -> some View {
        TimelineView(.periodic(from: .now, by: 15)) { kontext in
            let liste = v.schritte(v: c)
            let aktuell = Int(v.aktuell(schritte: liste, jetztMs: Int64(kontext.date.timeIntervalSince1970 * 1000)))
            List {
                Section { Text(v.untertitel(v: c)).foregroundStyle(.secondary) }
                Section {
                    ForEach(Array(liste.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .top, spacing: 12) {
                            Text(s.zeit).monospacedDigit().fontWeight(i == aktuell ? .bold : .regular)
                            Circle().fill(Color(hex: s.farbe)).frame(width: 10, height: 10).padding(.top, 5)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.titel).fontWeight(i == aktuell ? .bold : .regular)
                                    .foregroundStyle(i < aktuell ? .secondary : .primary)
                                if !s.zusatz.isEmpty { Text(s.zusatz).font(.footnote).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            if let linie = s.linie { Linienschild(name: linie, mode: s.mode, groesse: 12) }
                        }
                    }
                }
                Section {
                    Button("Nur zu Fuß") { modell.oepnvVerbindung = nil; schliessen() }
                    Button("Zur Karte") { schliessen() }
                }
            }
        }
    }
}
