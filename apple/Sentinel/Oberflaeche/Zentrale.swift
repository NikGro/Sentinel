import SentinelKern
import SwiftUI

/// Verwaltung unter Mehr (wie in Sentinel Web, Regeln im Kern, gleich auf Android): Geräte und Zugangscode, Tracker
/// übernehmen, Ebenen, Argus-Import, Lage abschließen.
struct ZentraleAnsicht: View {
    enum Teil { case geraete, ebenen, argus }
    @Environment(AppModell.self) private var modell
    var teil: Teil = .geraete
    @State private var s: Verwaltungsstand?
    @State private var fehler = false
    @State private var hinweis: String?
    @State private var sperren: Geraet?
    @State private var pajGeraete: [PajGeraet]?
    @State private var email = ""
    @State private var passwort = ""
    @State private var mitZielen = false
    @State private var abschliessen = false
    @State private var loeschen: String?
    // Argus
    @State private var projekt = ""
    @State private var tag = Date.now
    @State private var von = Calendar.current.component(.hour, from: .now)
    @State private var bis = 23
    @State private var top = 40

    private var z: Zentrale { Zentrale.shared }
    private var jetzt: Int64 { Int64(Date.now.timeIntervalSince1970 * 1000) }

    var body: some View {
        Group {
            if let s {
                inhalt(s)
            } else if fehler {
                ContentUnavailableView("Verwaltung nicht erreichbar", systemImage: "wifi.exclamationmark")
            } else {
                ProgressView()
            }
        }
        .navigationTitle(teil == .geraete ? "Geräte und Zugangscode" : (teil == .ebenen ? "Ebenen und Pakete" : "Argus Predict"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await neuLaden() }
        .alert("Hinweis", isPresented: Binding(get: { hinweis != nil }, set: { if !$0 { hinweis = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(hinweis ?? "") }
        .confirmationDialog("„\(sperren?.name ?? "")“ sperren?", isPresented: Binding(get: { sperren != nil }, set: { if !$0 { sperren = nil } }), titleVisibility: .visible) {
            Button("Sperren", role: .destructive) {
                if let g = sperren { aktion { api in try await z.sperren(api: api, g: g) } }
            }
        } message: {
            Text("Das Gerät wird sofort abgemeldet und braucht danach den Zugangscode, um wieder hineinzukommen.")
        }
        .confirmationDialog("Ebene samt Inhalt löschen?", isPresented: Binding(get: { loeschen != nil }, set: { if !$0 { loeschen = nil } }), titleVisibility: .visible) {
            Button("Löschen", role: .destructive) {
                if let id = loeschen { _ = modell.lage.loeschen(art: .ebene, id: id) }
            }
        }
        .confirmationDialog("Lage für alle zurücksetzen?", isPresented: $abschliessen, titleVisibility: .visible) {
            Button("Zurücksetzen", role: .destructive) {
                _ = z.lageZuruecksetzen(lage: modell.lage, mitZielen: mitZielen)
                hinweis = "Lage zurückgesetzt."
            }
        } message: { Text("Das kann nicht rückgängig gemacht werden.") }
    }

    private func inhalt(_ s: Verwaltungsstand) -> some View {
        let stand = modell.stand
        return Form {
            if teil == .geraete {
            Section {
                LabeledContent("Zugangscode") {
                    Text(s.zugangscode).font(.title3.monospaced()).textSelection(.enabled)
                }
                Button("Zugangscode erneuern", systemImage: "arrow.clockwise") {
                    aktion { api in try await z.zugangscodeErneuern(api: api) }
                }
            } footer: {
                Text("Für neue Geräte und Sentinel Web.")
            }

            Section("Geräte") {
                ForEach(z.geraete(s: s), id: \.id) { g in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(g.name.isEmpty ? g.id : g.name)
                            Text(z.geraetUntertitel(g: g, jetztMs: jetzt)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if !g.revoked {
                            Button("Sperren", role: .destructive) { sperren = g }
                                .buttonStyle(.borderless)
                        }
                    }
                }
            }

            Section {
                ForEach(z.unbekannt(stand: stand, s: s), id: \.kennung) { u in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(u.kennung).font(.body.monospaced())
                            Text("Unbekannter SinoTrack, \(Format.shared.vor(ms: u.zuletzt, jetztMs: jetzt))").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Übernehmen") { _ = modell.lage.setzen(art: .tracker, id: Lage.companion.neueId(), daten: z.sinotrackTracker(u: u)) }
                            .buttonStyle(.bordered).buttonBorderShape(.capsule)
                    }
                }
                LabeledContent("PAJ-Konto", value: z.pajText(s: s))
                if s.tracker.paj.aktiv {
                    Button("Geräte abrufen", systemImage: "arrow.down.circle") {
                        guard let api = modell.api else { return }
                        Task { pajGeraete = (try? await z.pajGeraete(api: api)) ?? [] }
                    }
                    if let liste = pajGeraete {
                        let neu = z.pajNeu(stand: stand, geraete: liste)
                        if neu.isEmpty { Text("Alle Geräte des Kontos sind angelegt.").foregroundStyle(.secondary) }
                        ForEach(neu, id: \.kennung) { g in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(g.name.isEmpty ? g.kennung : g.name)
                                    Text(g.kennung).font(.caption.monospaced()).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Übernehmen") { _ = modell.lage.setzen(art: .tracker, id: Lage.companion.neueId(), daten: z.pajTracker(g: g)) }
                                    .buttonStyle(.bordered).buttonBorderShape(.capsule)
                            }
                        }
                    }
                    Button("PAJ-Zugang entfernen", role: .destructive) { aktion { api in try await z.pajTrennen(api: api) } }
                } else {
                    TextField("E-Mail des PAJ-Kontos", text: $email)
                        .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Passwort", text: $passwort)
                    Button("Verbinden") {
                        let e = email, p = passwort
                        passwort = ""
                        aktion { api in try await z.pajVerbinden(api: api, email: e, passwort: p) }
                    }
                    .disabled(z.pajFehlt(email: email, passwort: passwort) != nil)
                }
            } header: {
                Text("Tracker übernehmen")
            } footer: {
                Text(z.empfangText(s: s) + " PAJ-Positionen holt Sentinel alle 20 Sekunden beim Hersteller ab; die Zugangsdaten werden verschlüsselt gespeichert.")
            }
            }

            if teil == .ebenen {
            Section {
                ForEach(z.ebenen(stand: stand), id: \.id) { e in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.name)
                            Text(e.untertitel).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if !e.fest {
                            Button(e.entwurf ? "Laden" : "Zurückziehen") {
                                if let v = stand.ebenen[e.id] { _ = modell.lage.setzen(art: .ebene, id: e.id, daten: z.umgeschaltet(e: v)) }
                            }
                            .buttonStyle(.borderless)
                            Button("Löschen", systemImage: "trash", role: .destructive) { loeschen = e.id }
                                .labelStyle(.iconOnly).buttonStyle(.borderless)
                        }
                    }
                }
            } header: {
                Text("Ebenen")
            } footer: {
                Text("„Laden“ macht ein Paket für alle im Einsatz sichtbar. Pakete anlegen über das Hauptmenü.")
            }

            }
            if teil == .argus { argus(s) }
            if teil == .ebenen {
            Section {
                Toggle("Zielpersonen ebenfalls ausblenden", isOn: $mitZielen)
                Button("Bestreifung zurücksetzen") {
                    _ = z.bestreifungZuruecksetzen(lage: modell.lage)
                    hinweis = "Bestreifung zurückgesetzt."
                }
                Button("Lage zurücksetzen", role: .destructive) { abschliessen = true }
            } header: {
                Text("Lage abschließen")
            } footer: {
                Text(Zentrale.shared.ABSCHLUSS_HINWEIS)
            }
            }
        }
    }

    @ViewBuilder private func argus(_ s: Verwaltungsstand) -> some View {
        Section {
            if !s.argus.verfuegbar || s.argus.projekte.isEmpty {
                Text("Der Argus-Datenordner ist auf diesem Server nicht eingebunden.").foregroundStyle(.secondary)
            } else {
                let gewaehlt = s.argus.projekte.first { $0.name == projekt } ?? s.argus.projekte.first
                let k = Calendar.current.dateComponents([.year, .month, .day], from: tag)
                let iso = z.isoDatum(jahr: Int32(k.year ?? 2026), monat: Int32(k.month ?? 1), tag: Int32(k.day ?? 1))
                let fehlt = z.argusFehlt(p: gewaehlt, datum: iso, von: Int32(von), bis: Int32(bis))
                Picker("Projekt", selection: Binding(get: { gewaehlt?.name ?? "" }, set: { projekt = $0 })) {
                    ForEach(s.argus.projekte, id: \.name) { p in Text(p.name).tag(p.name) }
                }
                DatePicker("Tag", selection: $tag, displayedComponents: .date)
                Picker("Von", selection: $von) {
                    ForEach(z.argusStunden.map { $0.intValue }, id: \.self) { h in Text("\(h) Uhr").tag(h) }
                }
                Picker("Bis", selection: $bis) {
                    ForEach(z.argusStunden.map { $0.intValue }, id: \.self) { h in Text("\(h + 1) Uhr").tag(h) }
                }
                Picker("Zellen", selection: $top) {
                    ForEach(z.argusAnzahlen.map { $0.intValue }, id: \.self) { n in Text("\(n) auffälligste").tag(n) }
                }
                Button("Importieren", systemImage: "square.and.arrow.down") {
                    guard let p = gewaehlt else { return }
                    aktion { api in try await z.argusImportieren(api: api, p: p, datum: iso, von: Int32(von), bis: Int32(bis), top: Int32(top)) }
                }
                .disabled(fehlt != nil)
                if let fehlt { Text(fehlt).font(.footnote).foregroundStyle(.red) }
            }
        } header: {
            Text("Argus Predict")
        } footer: {
            Text("Wird als Paket abgelegt; prüfen und dann in den Einsatz übernehmen.")
        }
    }

    private func neuLaden() async {
        guard let api = modell.api else { fehler = true; return }
        let neu = try? await z.laden(api: api)
        if let neu { s = neu; fehler = false } else { fehler = true }
    }

    private func aktion(_ block: @escaping (Api) async throws -> Verwaltungsantwort) {
        guard let api = modell.api else { return }
        Task {
            hinweis = (try? await block(api))?.text ?? "Fehlgeschlagen."
            await neuLaden()
        }
    }
}
