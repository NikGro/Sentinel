import SentinelKern
import SwiftUI

private func jetztMs() -> Int64 { Int64(Date.now.timeIntervalSince1970 * 1000) }

/// „GPS-Tracker“ wie bisher: Liste mit Zustand und Menü, Anlegen (SinoTrack oder PAJ mit Konto), SinoTrack-Empfang
/// mit unbekannten Geräten und das PAJ-Portal (Regeln und Texte im Kern).
struct TrackerListe: View {
    @Environment(AppModell.self) private var modell
    @State private var lader = Verwaltungslader()
    @State private var jetzt = jetztMs()
    @State private var zustaende: [String: TrackerZustand] = [:]
    @State private var bearbeiten: String?
    @State private var umbenennen: Versioniert<Tracker>?
    @State private var neuerName = ""
    @State private var name = ""
    @State private var anbieter = "sinotrack"
    @State private var kennung = ""
    @State private var email = ""
    @State private var passwort = ""
    @State private var pajEmail = ""
    @State private var pajPasswort = ""
    @State private var pajGeraete: [PajGeraet] = []

    private var ta: Trackeransicht { Trackeransicht.shared }
    private var z: Zentrale { Zentrale.shared }

    var body: some View {
        let stand = modell.stand
        let liste = ta.sortiert(stand: stand)
        Form {
            Section {
                if liste.isEmpty {
                    Text(ta.LEER).foregroundStyle(.secondary)
                }
                ForEach(liste, id: \.id) { t in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.data.name).font(.headline)
                            Text(ta.untertitel(t: t.data)).font(.caption.monospaced()).foregroundStyle(.secondary)
                            Text(ta.positionZeile(stand: stand, id: t.id, jetztMs: jetzt)).font(.caption).foregroundStyle(.secondary)
                            if let zu = zustaende[t.id] { StatusZeile(marken: ta.marken(t: t.data, z: zu)) }
                        }
                        Spacer()
                        Menu {
                            Button("Bearbeiten", systemImage: "slider.horizontal.3") { bearbeiten = t.id }
                            Button("Umbenennen", systemImage: "pencil") {
                                neuerName = t.data.name
                                umbenennen = t
                            }
                            Button("Löschen", systemImage: "trash", role: .destructive) { _ = modell.lage.loeschen(art: .tracker, id: t.id) }
                        } label: {
                            Image(systemName: "ellipsis.circle").font(.title3)
                        }
                    }
                    .contentShape(.rect)
                    .onTapGesture { bearbeiten = t.id }
                }
            } header: {
                Text("Tracker")
            } footer: {
                Text(ta.LISTE_HINWEIS)
            }

            Section {
                TextField("Name, z. B. ST-901 Nr. 3", text: $name).leerbar($name)
                Picker("Anbieter", selection: $anbieter) {
                    Text("SinoTrack (direkt)").tag("sinotrack")
                    Text("PAJ").tag("paj")
                }
                TextField(ta.kennungFeld(anbieter: anbieter), text: $kennung)
                    .keyboardType(anbieter == "paj" ? .numberPad : .asciiCapable)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .leerbar($kennung)
                if anbieter == "paj" {
                    TextField("E-Mail des PAJ-Kontos", text: $email)
                        .keyboardType(.emailAddress)
                        .textContentType(.username)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .leerbar($email)
                    SecureField("Passwort des PAJ-Kontos", text: $passwort)
                        .textContentType(.password)
                }
                Button {
                    anlegen()
                } label: {
                    if lader.beschaeftigt { ProgressView() } else { Text(anbieter == "paj" ? "Prüfen und anlegen" : "Anlegen") }
                }
                .disabled(!ta.kannAnlegen(name: name, anbieter: anbieter, kennung: kennung, email: email, passwort: passwort) || lader.beschaeftigt)
            } header: {
                Text("Tracker anlegen")
            } footer: {
                if anbieter == "paj" { Text(ta.PAJ_ANLEGEN_HINWEIS) }
            }

            if let s = lader.stand {
                Section {
                    if s.tracker.h02Port > 0 {
                        LabeledContent("Empfang", value: "\(URL(string: modell.zugang?.server ?? "")?.host() ?? "Server"), Port \(s.tracker.h02Port)")
                        ForEach(s.tracker.unbekannt, id: \.kennung) { u in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(u.kennung).font(.body.monospaced())
                                    Text("hat sich gemeldet, \(Format.shared.vor(ms: u.zuletzt, jetztMs: jetzt))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Übernehmen") { hinzufuegen(z.sinotrackTracker(u: u)) }
                                    .buttonStyle(.bordered)
                                    .buttonBorderShape(.capsule)
                            }
                        }
                    } else {
                        Text("Der Tracker-Empfang ist auf diesem Server abgeschaltet.").foregroundStyle(.secondary)
                    }
                } header: {
                    Text("SinoTrack direkt")
                } footer: {
                    Text(ta.SINOTRACK_HINWEIS)
                }

                Section {
                    if s.tracker.paj.aktiv {
                        Label("Verbunden", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        if let f = s.tracker.paj.fehler {
                            Text("Letzter Fehler: \(f)").foregroundStyle(.red)
                        }
                        Button("Geräte abrufen") {
                            guard let api = modell.api else { return }
                            Task {
                                if let liste = try? await z.pajGeraete(api: api) { pajGeraete = liste } else { lader.fehler = "Geräte konnten nicht abgerufen werden." }
                            }
                        }
                        ForEach(pajGeraete, id: \.kennung) { g in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(g.name)
                                    Text(g.kennung).font(.caption.monospaced()).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if !z.pajNeu(stand: stand, geraete: [g]).isEmpty {
                                    Button("Übernehmen") { hinzufuegen(z.pajTracker(g: g)) }
                                        .buttonStyle(.bordered)
                                        .buttonBorderShape(.capsule)
                                }
                            }
                        }
                        Button("Zugang entfernen", role: .destructive) {
                            Task { await lader.ausfuehren(modell.api) { api in try await z.pajTrennen(api: api) } }
                        }
                    } else {
                        TextField("E-Mail des PAJ-Kontos", text: $pajEmail)
                            .keyboardType(.emailAddress)
                            .textContentType(.username)
                            .textInputAutocapitalization(.never)
                            .leerbar($pajEmail)
                        SecureField("Passwort", text: $pajPasswort)
                            .textContentType(.password)
                        Button("Verbinden") {
                            let e = pajEmail, p = pajPasswort
                            Task {
                                await lader.ausfuehren(modell.api) { api in try await z.pajVerbinden(api: api, email: e, passwort: p) }
                                pajPasswort = ""
                            }
                        }
                        .disabled(pajEmail.isEmpty || pajPasswort.isEmpty)
                    }
                } header: {
                    Text("PAJ-Portal")
                } footer: {
                    Text(ta.PAJ_PORTAL_HINWEIS)
                }
            }
        }
        .navigationTitle("GPS-Tracker")
        .navigationBarTitleDisplayMode(.inline)
        .task { await lader.laden(modell.api) }
        .task {
            // Zustand der Tracker (Akku, Verbindung) laufend aktualisieren.
            while !Task.isCancelled {
                if let api = modell.api, let neu = try? await ta.alleLaden(api: api) { zustaende = neu }
                jetzt = jetztMs()
                try? await Task.sleep(for: .seconds(15))
            }
        }
        .navigationDestination(item: $bearbeiten) { id in
            TrackerDetail(id: id)
        }
        .refreshable { await lader.laden(modell.api) }
        .alert("Hinweis", isPresented: Binding(get: { lader.fehler != nil }, set: { if !$0 { lader.fehler = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(lader.fehler ?? "")
        }
        .alert("Tracker umbenennen", isPresented: Binding(get: { umbenennen != nil }, set: { if !$0 { umbenennen = nil } })) {
            TextField("Name", text: $neuerName)
            Button("Sichern") {
                if let t = umbenennen, let neu = ta.umbenannt(t: t.data, name: neuerName) {
                    _ = modell.lage.setzen(art: .tracker, id: t.id, daten: neu)
                }
            }
            Button("Abbrechen", role: .cancel) {}
        }
    }

    private func anlegen() {
        if anbieter == "paj" {
            guard let api = modell.api else { return }
            let n = name, k = kennung, e = email, p = passwort
            lader.beschaeftigt = true
            Task {
                let antwort = try? await ta.pajAnlegen(api: api, id: Lage.companion.neueId(), name: n, kennung: k, email: e, passwort: p)
                lader.beschaeftigt = false
                if antwort?.ok == true {
                    name = ""; kennung = ""; passwort = ""
                } else {
                    lader.fehler = antwort?.text ?? "Anlegen fehlgeschlagen."
                }
                await lader.laden(modell.api)
            }
        } else {
            hinzufuegen(ta.neu(name: name, anbieter: anbieter, kennung: kennung))
            name = ""
            kennung = ""
        }
    }

    private func hinzufuegen(_ t: Tracker) {
        _ = modell.lage.setzen(art: .tracker, id: Lage.companion.neueId(), daten: t)
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            await lader.laden(modell.api)
        }
    }
}

/// Kurzer Zustand eines Trackers in der Liste: Verbindung, Akku, GPS, Alarm.
private struct StatusZeile: View {
    let marken: [Statusmarke]

    var body: some View {
        HStack(spacing: 10) {
            ForEach(marken, id: \.text) { m in
                Label(m.text, systemImage: m.symbol)
                    .foregroundStyle(farbe(m.farbe))
                    .lineLimit(1)
            }
        }
        .font(.caption)
        .labelStyle(.titleAndIcon)
    }

    private func farbe(_ f: String) -> Color {
        switch f {
        case "gruen": .green
        case "rot": .red
        case "orange": .orange
        default: .secondary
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
                    .onSubmit { if let neu = ta.umbenannt(t: t, name: name) { _ = modell.lage.setzen(art: .tracker, id: id, daten: neu) } }
                    .leerbar($name)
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
                    Text("Keinem Ziel, Fahrzeug oder Marker zugeordnet.").foregroundStyle(.secondary)
                }
                ForEach(zu, id: \.id) { z in
                    Label(z.name, systemImage: zuordnungSymbol(z, stand))
                }
            } header: {
                Text("Zugeordnet")
            } footer: {
                Text("Zuordnen beim Ziel (Standortquelle), beim Fahrzeug oder beim Marker.")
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

    private func zuordnungSymbol(_ z: Trackerzuordnung, _ stand: LageStand) -> String {
        switch z.art {
        case "Ziel":
            switch stand.ziele[z.id]?.data.art {
            case .person: "person.fill"
            case .fahrzeug: "car.fill"
            default: "house.fill"
            }
        case "Fahrzeug": "car.fill"
        default: "mappin"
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
