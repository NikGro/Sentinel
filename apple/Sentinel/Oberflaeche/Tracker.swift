import SentinelKern
import SwiftUI

private func jetztMs() -> Int64 { Int64(Date.now.timeIntervalSince1970 * 1000) }

/// Tracker unter Mehr: Liste mit Kurzstand (Regeln im Kern, gleich auf Android und im Web).
struct TrackerListe: View {
    @Environment(AppModell.self) private var modell
    @State private var jetzt = jetztMs()

    var body: some View {
        let stand = modell.stand
        let liste = Trackeransicht.shared.sortiert(stand: stand)
        List {
            if liste.isEmpty {
                Text("Noch kein Tracker angelegt. Tracker werden in Sentinel Web angelegt oder unter Verwaltung übernommen.")
                    .foregroundStyle(.secondary)
            }
            ForEach(liste, id: \.id) { t in
                NavigationLink {
                    TrackerDetail(id: t.id)
                } label: {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(Trackeransicht.shared.aktiv(stand: stand, id: t.id, jetztMs: jetzt) ? Color.green : Color.secondary.opacity(0.4))
                            .frame(width: 10, height: 10)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.data.name)
                            Text(Trackeransicht.shared.kurzstand(stand: stand, t: t, jetztMs: jetzt))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Tracker")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            while !Task.isCancelled {
                jetzt = jetztMs()
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }
}

/// Ein Tracker: Zustand (alle 5 s nachgeladen), Gerät, Zuordnung, Befehle (SinoTrack), letzte Nachrichten, Löschen.
struct TrackerDetail: View {
    let id: String
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    @State private var zustand: TrackerZustandMitEmpfang?
    @State private var jetzt = jetztMs()
    @State private var name = ""
    @State private var intervall = 30
    @State private var eigener = ""
    @State private var beschaeftigt = false
    @State private var hinweis: String?
    @State private var loeschen = false

    var body: some View {
        if let tracker = modell.stand.tracker[id] {
            inhalt(tracker.data)
        } else {
            ContentUnavailableView("Tracker wurde entfernt", systemImage: "sensor.tag.radiowaves.forward")
        }
    }

    private func inhalt(_ t: Tracker) -> some View {
        let stand = modell.stand
        let ta = Trackeransicht.shared
        let empfang = zustand?.empfang ?? true
        return Form {
            Section {
                if let z = zustand {
                    ForEach(ta.zeilen(t: t, z: z.zustand, jetztMs: jetzt), id: \.titel) { zeile in
                        LabeledContent(zeile.titel) {
                            Text(zeile.wert)
                                .font(zeile.titel == "Statuswort" ? .footnote.monospaced() : .body)
                                .foregroundStyle(zeile.warnung ? Color.red : Color.secondary)
                        }
                    }
                } else {
                    ProgressView()
                }
            } header: {
                Text("Zustand")
            } footer: {
                Text(ta.zustandHinweis(t: t))
            }

            Section("Gerät") {
                TextField("Name", text: $name)
                LabeledContent("Anbieter", value: ta.anbieterTitel(t: t))
                LabeledContent("Kennung") {
                    Text(t.kennung).font(.body.monospaced()).textSelection(.enabled)
                }
                if !t.kontoEmail.isEmpty { LabeledContent("PAJ-Konto", value: t.kontoEmail) }
                if name.trimmingCharacters(in: .whitespaces) != t.name {
                    let neu = ta.umbenannt(t: t, name: name)
                    Button("Änderungen sichern", systemImage: "checkmark") {
                        if let neu { _ = modell.lage.setzen(art: .tracker, id: id, daten: neu) }
                    }
                    .disabled(neu == nil)
                }
            }

            Section {
                let zu = ta.zuordnungen(stand: stand, trackerId: id)
                if zu.isEmpty {
                    Text("Keinem Ziel, Fahrzeug oder keiner Markierung zugeordnet.").foregroundStyle(.secondary)
                }
                ForEach(zu, id: \.id) { z in
                    LabeledContent(z.name, value: z.art)
                }
            } header: {
                Text("Zugeordnet")
            } footer: {
                Text("Zuordnen beim Ziel (Standortquelle), beim Fahrzeug oder bei der Markierung.")
            }

            if ta.nimmtBefehle(t: t) {
                Section {
                    HStack {
                        Picker("Sendeintervall", selection: $intervall) {
                            ForEach(ta.intervalle.map { $0.intValue }, id: \.self) { s in
                                Text(ta.intervallText(sekunden: Int32(s))).tag(s)
                            }
                        }
                        Button("Senden") { senden { api in try await ta.intervallSenden(api: api, id: id, sekunden: Int32(intervall)) } }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                    }
                    Button("Alarm scharf schalten", systemImage: "lock.shield") { senden { api in try await ta.scharf(api: api, id: id, an: true) } }
                    Button("Alarm unscharf schalten", systemImage: "lock.open") { senden { api in try await ta.scharf(api: api, id: id, an: false) } }
                    VStack(alignment: .leading, spacing: 6) {
                        TextField(ta.befehlVorlage(t: t), text: $eigener, axis: .vertical)
                            .font(.callout.monospaced())
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        Button("Eigenen Befehl senden", systemImage: "paperplane") {
                            senden { api in try await ta.eigenerBefehl(api: api, id: id, text: eigener) }
                        }
                        .disabled(!ta.eigenerBefehlGueltig(t: t, text: eigener))
                    }
                } header: {
                    Text("Befehle über die Datenverbindung")
                } footer: {
                    Text(ta.befehlHinweis(empfang: empfang))
                }
                .disabled(beschaeftigt || !empfang)
            }

            if let nachrichten = zustand?.zustand.nachrichten, !nachrichten.isEmpty {
                Section {
                    ForEach(Array(nachrichten.enumerated()), id: \.offset) { _, n in
                        VStack(alignment: .leading, spacing: 2) {
                            Label(ta.nachrichtTitel(n: n), systemImage: n.vomGeraet ? "arrow.down.circle" : "arrow.up.circle")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(n.vomGeraet ? Color.secondary : Color.accentColor)
                            Text(n.text).font(.caption2.monospaced()).textSelection(.enabled)
                        }
                    }
                } header: {
                    Text("Letzte Nachrichten")
                } footer: {
                    Text("Rohdaten, wie sie am Server ankommen; nur bis zum nächsten Neustart des Servers.")
                }
            }

            Section {
                Button("Tracker löschen", systemImage: "trash", role: .destructive) { loeschen = true }
            } footer: {
                Text("Ziele an diesem Tracker bleiben an seiner letzten Position stehen.")
            }
        }
        .navigationTitle(t.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            name = t.name
            intervall = t.intervall?.intValue ?? 30
        }
        .task {
            while !Task.isCancelled {
                await neuLaden()
                try? await Task.sleep(for: .seconds(5))
            }
        }
        .alert("Hinweis", isPresented: Binding(get: { hinweis != nil }, set: { if !$0 { hinweis = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(hinweis ?? "")
        }
        .confirmationDialog("Tracker löschen?", isPresented: $loeschen, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) {
                _ = modell.lage.loeschen(art: .tracker, id: id)
                schliessen()
            }
        }
    }

    private func neuLaden() async {
        if let api = modell.api, let z = try? await Trackeransicht.shared.laden(api: api, id: id) { zustand = z }
        jetzt = jetztMs()
    }

    private func senden(_ befehl: @escaping (Api) async throws -> Befehlsantwort) {
        guard let api = modell.api else { return }
        beschaeftigt = true
        Task {
            let antwort = try? await befehl(api)
            hinweis = antwort?.text ?? "Befehl konnte nicht gesendet werden."
            beschaeftigt = false
            await neuLaden()
        }
    }
}
