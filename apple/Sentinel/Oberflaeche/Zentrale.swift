import SentinelKern
import SwiftUI

private func jetztMs() -> Int64 { Int64(Date.now.timeIntervalSince1970 * 1000) }

/// Verwaltungsseiten wie in der bisherigen App (Regeln und Texte im Kern): Geräte und Zugangscode, Ebenen und Pakete,
/// Argus Predict. Die Tracker stehen unter „GPS-Tracker“.
struct ZentraleAnsicht: View {
    enum Teil { case geraete, ebenen, argus }
    var teil: Teil = .geraete

    var body: some View {
        switch teil {
        case .geraete: GeraeteSeite()
        case .ebenen: EbenenSeite()
        case .argus: ArgusSeite()
        }
    }
}

/// Lädt den Verwaltungsstand und zeigt Fehler einheitlich als „Hinweis“.
@MainActor
@Observable
final class Verwaltungslader {
    private(set) var stand: Verwaltungsstand?
    var fehler: String?
    var beschaeftigt = false

    func laden(_ api: Api?) async {
        guard let api else { return }
        if let neu = try? await Zentrale.shared.laden(api: api) { stand = neu } else { fehler = "Verwaltung nicht erreichbar." }
    }

    /// Aktion ausführen, dann neu laden; Fehlertext als Hinweis.
    func ausfuehren(_ api: Api?, _ block: @escaping (Api) async throws -> Verwaltungsantwort) async {
        guard let api else { return }
        beschaeftigt = true
        defer { beschaeftigt = false }
        let antwort = try? await block(api)
        if antwort?.ok != true { fehler = antwort?.text ?? "Fehlgeschlagen." }
        if let neu = try? await Zentrale.shared.laden(api: api) { stand = neu }
    }
}

private struct HinweisFenster: ViewModifier {
    @Bindable var lader: Verwaltungslader

    func body(content: Content) -> some View {
        content.alert("Hinweis", isPresented: Binding(get: { lader.fehler != nil }, set: { if !$0 { lader.fehler = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(lader.fehler ?? "")
        }
    }
}

// MARK: Geräte und Zugangscode

private struct GeraeteSeite: View {
    @Environment(AppModell.self) private var modell
    @State private var lader = Verwaltungslader()
    @State private var zeigen = false
    @State private var sperren: Geraetezeile?

    var body: some View {
        let z = Zentrale.shared
        Form {
            if let s = lader.stand {
                Section {
                    HStack {
                        Text(zeigen ? s.zugangscode : z.ZUGANGSCODE_VERDECKT)
                            .font(.title3.monospaced())
                            .textSelection(.enabled)
                        Spacer()
                        Button(zeigen ? "Verbergen" : "Anzeigen") { zeigen.toggle() }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                    }
                    Button("Neuen Zugangscode erzeugen", role: .destructive) {
                        Task { await lader.ausfuehren(modell.api) { api in try await z.zugangscodeErneuern(api: api) } }
                    }
                } header: {
                    Text("Zugangscode")
                } footer: {
                    Text(z.ZUGANGSCODE_HINWEIS)
                }

                Section {
                    ForEach(z.angemeldete(stand: modell.stand, s: s, jetztMs: jetztMs()), id: \.id) { g in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(g.titel).font(.headline)
                                Text(g.untertitel).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if g.eigenes {
                                Text("Dieses Gerät").font(.caption).foregroundStyle(.secondary)
                            } else {
                                Button("Sperren", role: .destructive) { sperren = g }
                                    .buttonStyle(.bordered)
                                    .buttonBorderShape(.capsule)
                            }
                        }
                    }
                } header: {
                    Text("Angemeldete Geräte")
                } footer: {
                    Text(z.GERAETE_HINWEIS)
                }

                Section("App-Verteilung") {
                    Text(s.sidestoreQuelle)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                    if let r = s.freigabe {
                        LabeledContent("Aktuelle Version", value: z.versionText(r: r))
                    }
                    if let o = s.oepnv {
                        LabeledContent("ÖPNV-Linien", value: z.oepnvText(o: o))
                    }
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Geräte")
        .navigationBarTitleDisplayMode(.inline)
        .task { await lader.laden(modell.api) }
        .refreshable { await lader.laden(modell.api) }
        .modifier(HinweisFenster(lader: lader))
        .alert("Gerät „\(sperren?.name ?? "")“ sperren?", isPresented: Binding(get: { sperren != nil }, set: { if !$0 { sperren = nil } })) {
            Button("Abbrechen", role: .cancel) {}
            Button("Sperren", role: .destructive) {
                if let id = sperren?.id { Task { await lader.ausfuehren(modell.api) { api in try await z.sperren(api: api, id: id) } } }
            }
        }
    }
}

// MARK: Ebenen und Pakete

private struct EbenenSeite: View {
    @Environment(AppModell.self) private var modell
    @State private var importieren: Versioniert<Instanz>?
    @State private var leeren: Ebenenverwaltung?

    var body: some View {
        let z = Zentrale.shared
        let stand = modell.stand
        let imPaket = stand.istPaketbereich
        Form {
            Section {
                ForEach(z.ebenenWieBisher(stand: stand), id: \.id) { e in
                    HStack {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.name)
                                Text(e.untertitel).font(.caption).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: e.symbol)
                        }
                        Spacer()
                        if e.leerbar {
                            Menu {
                                Button("Ebene leeren", systemImage: "trash", role: .destructive) { leeren = e }
                            } label: {
                                Image(systemName: "ellipsis.circle").font(.title3)
                            }
                            .accessibilityLabel("Weitere Aktionen für \(e.name)")
                        }
                        if e.ladbar {
                            Button(e.live ? "Zurückziehen" : "Laden") {
                                if let v = stand.ebenen[e.id] { _ = modell.lage.setzen(art: .ebene, id: e.id, daten: z.umgeschaltet(e: v)) }
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                        }
                    }
                    .swipeActions {
                        if e.ladbar {
                            Button("Löschen", systemImage: "trash", role: .destructive) { _ = modell.lage.loeschen(art: .ebene, id: e.id) }
                        }
                        if e.leerbar {
                            Button("Leeren", systemImage: "eraser") { leeren = e }
                                .tint(.orange)
                        }
                    }
                }
            } header: {
                Text("Ebenen")
            } footer: {
                Text(z.EBENEN_HINWEIS)
            }

            // Pakete entstehen über das Hauptmenü; hier nur die Übernahme in den laufenden Einsatz.
            Section {
                if stand.pakete.isEmpty {
                    Text(z.PAKETE_LEER).foregroundStyle(.secondary)
                }
                ForEach(stand.pakete, id: \.id) { p in
                    Button {
                        importieren = p
                    } label: {
                        HStack {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.data.name)
                                    if !p.data.beschreibung.isEmpty {
                                        Text(p.data.beschreibung)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                            } icon: {
                                Image(systemName: "shippingbox.fill")
                            }
                            Spacer()
                            Image(systemName: "square.and.arrow.down").foregroundStyle(.tint)
                        }
                    }
                    .tint(.primary)
                    .disabled(imPaket)
                }
            } header: {
                Text("Paket aus der Bibliothek importieren")
            } footer: {
                Text(z.paketeHinweis(stand: stand, imPaket: imPaket))
            }
        }
        .navigationTitle("Ebenen und Pakete")
        .navigationBarTitleDisplayMode(.inline)
        .alert("„\(importieren?.data.name ?? "")“ importieren?", isPresented: Binding(get: { importieren != nil }, set: { if !$0 { importieren = nil } })) {
            Button("Abbrechen", role: .cancel) {}
            Button("Importieren") {
                if let id = importieren?.id { _ = modell.lage.paketUebernehmen(paketId: id) }
            }
        } message: {
            Text(z.importText(stand: stand))
        }
        .alert("„\(leeren?.name ?? "")“ leeren?", isPresented: Binding(get: { leeren != nil }, set: { if !$0 { leeren = nil } })) {
            Button("Abbrechen", role: .cancel) {}
            Button("Alle \(leeren?.anzahl ?? 0) Objekte löschen", role: .destructive) {
                if let id = leeren?.id { _ = z.leeren(lage: modell.lage, stand: modell.stand, ebeneId: id) }
            }
        } message: {
            Text(z.LEEREN_HINWEIS)
        }
    }
}

// MARK: Argus Predict

/// Prognose aus Argus Predict als Paket anlegen; von dort gezielt in einen Einsatz übernehmen.
private struct ArgusSeite: View {
    @Environment(AppModell.self) private var modell
    @State private var lader = Verwaltungslader()
    @State private var projekt = ""
    @State private var tag = Date.now
    @State private var von = Calendar.current.component(.hour, from: .now)
    @State private var bis = 23
    @State private var top = 40
    @State private var fertig: Int?

    var body: some View {
        let z = Zentrale.shared
        Form {
            Section {
                if let argus = lader.stand?.argus, argus.verfuegbar, !argus.projekte.isEmpty {
                    Picker("Projekt", selection: $projekt) {
                        ForEach(argus.projekte, id: \.name) { Text($0.name).tag($0.name) }
                    }
                    DatePicker("Tag", selection: $tag, displayedComponents: .date)
                    Stepper("Von \(von) Uhr", value: $von, in: 0...23)
                    Stepper("Bis \(bis) Uhr", value: $bis, in: von...23)
                    Stepper("\(top) Zellen", value: $top, in: 5...150, step: 5)
                    Button("Als Paket anlegen", systemImage: "shippingbox") {
                        let k = Calendar.current.dateComponents([.year, .month, .day], from: tag)
                        let datum = z.isoDatum(jahr: Int32(k.year ?? 2026), monat: Int32(k.month ?? 1), tag: Int32(k.day ?? 1))
                        let p = projekt, v = Int32(von), b = Int32(bis), t = Int32(top)
                        guard let api = modell.api else { return }
                        Task {
                            lader.beschaeftigt = true
                            do {
                                fertig = Int(try await z.argusPaket(api: api, projekt: p, datum: datum, von: v, bis: b, top: t))
                            } catch {
                                lader.fehler = error.localizedDescription
                            }
                            lader.beschaeftigt = false
                        }
                    }
                    .disabled(projekt.isEmpty || lader.beschaeftigt)
                } else {
                    Text(lader.stand == nil ? "Lade …" : z.ARGUS_FEHLT)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text(z.ARGUS_HINWEIS)
            }
        }
        .navigationTitle("Argus Predict")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Paket angelegt", isPresented: Binding(get: { fertig != nil }, set: { if !$0 { fertig = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(z.argusErgebnis(zellen: Int32(fertig ?? 0)))
        }
        .task {
            await lader.laden(modell.api)
            if projekt.isEmpty { projekt = lader.stand?.argus.projekte.first?.name ?? "" }
        }
        .modifier(HinweisFenster(lader: lader))
    }
}
