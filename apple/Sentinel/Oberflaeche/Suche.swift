import SentinelKern
import SwiftUI

/// Was die Suche zurückgibt: ein Ort (Anschrift, Kreuzung, Einrichtung) oder ein Objekt der Lage.
enum Suchergebnis {
    case ort(Suchtreffer)
    case objekt(KartenObjekt, GeoPunkt?)
}

/// Suche wie in einer Navi-App: Objekte der Lage (A-Position zuerst, Kräfte, Ziele, Markierungen) und Orte aus der
/// eigenen Ortssuche (Anschriften, Kreuzungen, Orte, Einrichtungen). Gleicher Aufbau wie auf Android.
struct Suche: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let waehlen: (Suchergebnis) -> Void
    @State private var text = ""
    @State private var orte: [Suchtreffer] = []
    @State private var fehler: String?
    @FocusState private var fokus: Bool

    @State private var sprache = Spracheingabe()

    var body: some View {
        NavigationStack {
            List {
                let objekte = Objektsuche.shared.treffer(stand: modell.stand, text: text, jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000), hoechstens: 8)
                if !objekte.isEmpty {
                    Section("In der Lage") {
                        ForEach(objekte, id: \.objekt.schluessel) { t in
                            Button {
                                waehlen(.objekt(t.objekt, t.punkt))
                                schliessen()
                            } label: {
                                Label {
                                    HStack {
                                        VStack(alignment: .leading) { Text(t.titel).foregroundStyle(.primary); Text(t.art).font(.caption).foregroundStyle(.secondary) }
                                        Spacer()
                                        if t.live { LiveKennzeichen() }
                                    }
                                } icon: { Image(systemName: "mappin.circle.fill") }
                            }
                        }
                    }
                }
                Section {
                    ForEach(orte, id: \.id) { t in
                        Button {
                            waehlen(.ort(t))
                            schliessen()
                        } label: {
                            Label {
                                VStack(alignment: .leading) {
                                    Text(t.titel).foregroundStyle(.primary)
                                    if !t.untertitel.isEmpty { Text(t.untertitel).font(.caption).foregroundStyle(.secondary) }
                                }
                            } icon: { Image(systemName: symbol(t.art)) }
                        }
                    }
                } footer: {
                    if let fehler = fehler ?? sprache.fehler { Text(fehler).foregroundStyle(.red) }
                }
            }
            .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Adresse, Kreuzung, Ort oder Objekt")
            .searchFocused($fokus)
            .navigationTitle("Suchen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen") { sprache.stoppen(); schliessen() } }
                if sprache.verfuegbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button(sprache.hoert ? "Zuhören beenden" : "Spracheingabe", systemImage: sprache.hoert ? "mic.fill" : "mic") {
                            sprache.umschalten { text = $0 }
                        }
                        .tint(sprache.hoert ? .red : .accentColor)
                    }
                }
            }
            .onAppear { fokus = true }
            .onDisappear { sprache.stoppen() }
            .task(id: text) {
                orte = []
                fehler = nil
                guard text.trimmingCharacters(in: .whitespaces).count >= 2, let api = modell.api else { return }
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled else { return }
                let nahe = modell.standort.aktuell.map { GeoPunkt(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }
                do { orte = try await api.suche(text: text, nahe: nahe) } catch { fehler = error.localizedDescription }
            }
        }
    }

    private func symbol(_ art: String) -> String {
        switch art {
        case "kreuzung": "arrow.triangle.merge"
        case "adresse": "house.fill"
        case "ort": "building.2.crop.circle"
        case "poi": "building.2.fill"
        default: "mappin.circle"
        }
    }
}
