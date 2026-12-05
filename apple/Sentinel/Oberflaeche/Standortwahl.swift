import SentinelKern
import SwiftUI

/// Standort wählen wie bisher: eigene Karte, Ort antippen (Vorschau), bei Bedarf per Anschrift hinspringen, dann
/// „Übernehmen“. Gleicher Ablauf für Ziele und überall, wo ein einzelner Ort gesetzt wird.
struct Standortwahl: View {
    let titel: String
    let anfang: GeoPunkt?
    let zielId: String
    let waehlen: (GeoPunkt) -> Void

    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    @State private var steuerung = KartenSteuerung()
    @State private var platzierung: Platzierung?
    @State private var text = ""
    @State private var treffer: [Suchtreffer] = []
    @State private var sucht = false
    @State private var fehler: String?
    /// Gewählter Vorschlag steht im Feld: dazu keine neuen Vorschläge suchen.
    @State private var gesetzt = false

    var body: some View {
        NavigationStack {
            let p = platzierung ?? Platzierung(zweck: PlatzierungZweckZielOrt(zielId: zielId), punkte: [])
            LageKarte(modell: modell, steuerung: steuerung, platzierung: p, beiTipp: { punkt in
                withAnimation(.snappy) { platzierung = p.tippen(p: punkt) }
            }, beiAuswahl: { _ in })
            .ignoresSafeArea(edges: .bottom)
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Adresse, Ort oder Kreuzung", text: $text)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .onSubmit { if let t = treffer.first { uebernehmen(t) } }
                        if sucht { ProgressView() }
                        if !text.isEmpty {
                            Button { text = ""; treffer = [] } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Eingabe löschen")
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .glassEffect(.regular, in: .capsule)
                    let vorschlaege = Array(treffer.prefix(6))
                    if !text.trimmingCharacters(in: .whitespaces).isEmpty, !vorschlaege.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(vorschlaege, id: \.id) { t in
                                Button { uebernehmen(t) } label: {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(t.titel).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                        if !t.untertitel.isEmpty { Text(t.untertitel).font(.caption).foregroundStyle(.secondary) }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                if t.id != vorschlaege.last?.id { Divider().padding(.leading, 14) }
                            }
                        }
                        .glassEffect(.regular, in: .rect(cornerRadius: 18))
                    }
                    if let fehler {
                        Text(fehler).font(.caption).foregroundStyle(.orange).padding(.horizontal, 4)
                    }
                    Hinweisleiste(hinweis: p.hinweis, uebernehmen: p.punkte.last.map { punkt -> () -> Void in { waehlen(punkt); schliessen() } }, abbrechen: { schliessen() }) { EmptyView() }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .navigationTitle(titel)
            .navigationBarTitleDisplayMode(.inline)
            .task {
                if let anfang { platzierung = Platzierung(zweck: PlatzierungZweckZielOrt(zielId: zielId), punkte: [anfang]) }
                // Die Karte braucht einen Moment, bis sie steht; dann auf den Anfangsort oder den eigenen Standort.
                try? await Task.sleep(for: .milliseconds(350))
                if let ziel = anfang ?? modell.standort.aktuell.map({ GeoPunkt(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }) {
                    steuerung.zeigen(ziel, zoom: 16)
                }
            }
            .task(id: text) {
                if gesetzt { gesetzt = false; return }
                treffer = []
                guard text.trimmingCharacters(in: .whitespaces).count >= 2, let api = modell.api else { return }
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled else { return }
                sucht = true
                defer { sucht = false }
                let nahe = platzierung?.punkte.last ?? modell.standort.aktuell.map { GeoPunkt(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }
                do { treffer = try await api.suche(text: text, nahe: nahe); fehler = nil } catch { fehler = error.localizedDescription }
            }
        }
    }

    /// Vorschlag übernehmen: Punkt dorthin setzen und die Karte hinfliegen lassen.
    private func uebernehmen(_ t: Suchtreffer) {
        fehler = nil
        gesetzt = true
        text = t.titel
        treffer = []
        steuerung.zeigen(t.punkt, zoom: 17)
        withAnimation(.easeInOut(duration: 0.6)) {
            platzierung = Platzierung(zweck: PlatzierungZweckZielOrt(zielId: zielId), punkte: [t.punkt])
        }
    }
}

/// Tracker wählen wie bisher: Liste aller GPS-Tracker mit letzter Position, Haken am gewählten, darunter „Tracker lösen“.
struct Trackerwahl: View {
    let gewaehlt: String?
    let waehlen: (String?) -> Void

    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        NavigationStack {
            let stand = modell.stand
            let jetzt = Int64(Date.now.timeIntervalSince1970 * 1000)
            let liste = stand.tracker.values.sorted { $0.data.name.localizedStandardCompare($1.data.name) == .orderedAscending }
            List {
                if liste.isEmpty {
                    Text("Noch kein Tracker angelegt. Tracker werden unter Mehr, GPS-Tracker angelegt.")
                        .foregroundStyle(.secondary)
                } else {
                    Section {
                        ForEach(liste, id: \.id) { t in
                            Button {
                                waehlen(t.id)
                                schliessen()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(t.data.name).foregroundStyle(.primary)
                                        Text(Zieleditor.shared.trackerZeile(stand: stand, trackerId: t.id, jetztMs: jetzt))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if t.id == gewaehlt { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.accentColor) }
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if gewaehlt != nil {
                        Section {
                            Button("Tracker lösen", role: .destructive) {
                                waehlen(nil)
                                schliessen()
                            }
                        }
                    }
                }
            }
            .navigationTitle("Tracker wählen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { schliessen() } } }
        }
    }
}
