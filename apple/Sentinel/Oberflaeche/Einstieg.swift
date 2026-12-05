import SentinelKern
import SwiftUI

/// Erste Einrichtung wie bisher: Server (vorbelegt) und Zugangscode, darunter „Verbinden“. Das Profil folgt nach
/// erfolgreicher Anmeldung.
struct Einrichtung: View {
    @Environment(AppModell.self) private var modell
    @State private var server = Einrichtung.standardServer
    @State private var code = ""
    @State private var fehler: String?
    @State private var laeuft = false
    @FocusState private var fokus: Feld?

    static let standardServer = "https://sentinel.ng-lab.de"

    private enum Feld { case server, code }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 12) {
                        Image(systemName: "shield.lefthalf.filled")
                            .font(.system(size: 56))
                            .foregroundStyle(.tint)
                        Text("SENTINEL")
                            .font(.largeTitle.weight(.bold))
                            .tracking(4)
                        Text("Gemeinsame Lagekarte für Observation und Fahndung")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .listRowBackground(Color.clear)
                }
                Section {
                    TextField("Serveradresse", text: $server)
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($fokus, equals: .server)
                        .submitLabel(.next)
                        .onSubmit { fokus = .code }
                        .accessibilityIdentifier("Serveradresse")
                    TextField("Zugangscode", text: $code)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                        .focused($fokus, equals: .code)
                        .submitLabel(.go)
                        .onSubmit(verbinden)
                        .accessibilityIdentifier("Zugangscode")
                } header: {
                    Text("Anmeldung")
                } footer: {
                    Text("Den Zugangscode gibt es in Sentinel Web. Die Verbindung ist immer verschlüsselt.")
                }
                if let fehler {
                    Section {
                        Label(fehler, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    }
                }
                Section {
                    Button(action: verbinden) {
                        HStack {
                            Spacer()
                            if laeuft { ProgressView() } else { Text("Verbinden").fontWeight(.semibold) }
                            Spacer()
                        }
                    }
                    .disabled(laeuft || code.trimmingCharacters(in: .whitespaces).count < 4)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func verbinden() {
        guard !laeuft else { return }
        laeuft = true
        fehler = nil
        Task {
            do { try await modell.anmelden(server: server, code: code) } catch { fehler = error.localizedDescription }
            laeuft = false
        }
    }
}

/// Verbindungsaufbau wie bisher: Server darunter, Abmelden mit Rückfrage (z. B. falscher Server).
struct Verbinde: View {
    @Environment(AppModell.self) private var modell
    @State private var abmelden = false

    var body: some View {
        VStack(spacing: 20) {
            ProgressView().controlSize(.large)
            Text("Verbinde mit dem Server …").font(.headline)
            if let host = modell.zugang.flatMap({ URL(string: $0.server)?.host() }) {
                Text(host).font(.subheadline).foregroundStyle(.secondary)
            }
            Button("Abmelden", role: .destructive) { abmelden = true }
                .padding(.top, 24)
        }
        .padding()
        .alert("Dieses Gerät vom Server abmelden?", isPresented: $abmelden) {
            Button("Abbrechen", role: .cancel) {}
            Button("Abmelden", role: .destructive) { modell.abmelden() }
        } message: {
            Text("Für eine erneute Anmeldung wird der Zugangscode benötigt.")
        }
    }
}

/// Eigenes Profil anlegen wie bisher: zuerst „Schon ein Profil?“ (übernehmen), dann Pflichtangaben und Optionales
/// (Profilbild, Handynummer auch aus den Kontakten); „Fertig“ legt an, „Abmelden“ fragt nach.
struct ProfilAnlegen: View {
    @Environment(AppModell.self) private var modell
    @State private var name = ""
    @State private var spitzname = ""
    @State private var dienststelle = ""
    @State private var telefon = ""
    @State private var foto: String?
    @State private var kontakte = false
    @State private var abmelden = false
    @State private var fehler: String?

    var body: some View {
        let uebernehmbar = Kraefteansicht.shared.uebernehmbar(stand: modell.stand)
        NavigationStack {
            Form {
                if !uebernehmbar.isEmpty {
                    Section {
                        ForEach(uebernehmbar, id: \.id) { f in
                            Button {
                                Task {
                                    do { try await modell.api?.profilUebernehmen(id: f.id); fehler = nil } catch { fehler = error.localizedDescription }
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    Kraftbild(spitzname: f.data.spitzname, foto: f.data.fotoBlob, groesse: 36)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(f.data.spitzname).font(.headline)
                                        Text(Kraefteansicht.shared.nameZeile(f: f.data)).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text("Übernehmen").foregroundStyle(.tint)
                                }
                            }
                            .tint(.primary)
                        }
                        if let fehler {
                            Label(fehler, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                        }
                    } header: {
                        Text("Schon ein Profil?")
                    } footer: {
                        Text("Wer sich abgemeldet hat, übernimmt hier sein bisheriges Profil, statt ein zweites anzulegen.")
                    }
                }
                Section {
                    TextField("Name", text: $name).textContentType(.name).leerbar($name)
                    TextField("Spitzname", text: $spitzname).autocorrectionDisabled().leerbar($spitzname)
                    TextField("Dienststelle", text: $dienststelle).leerbar($dienststelle)
                } header: {
                    Text("Pflichtangaben")
                } footer: {
                    Text("Der Spitzname erscheint auf der Karte, solange Sie zu Fuß unterwegs sind. Im Fahrzeug steht dort dessen Funkrufname.")
                }
                Section {
                    Fotofeld(titel: "Profilbild", blobId: $foto)
                    HStack {
                        TextField("Handynummer", text: $telefon)
                            .textContentType(.telephoneNumber)
                            .keyboardType(.phonePad)
                            .leerbar($telefon)
                        Button("Aus Kontakten", systemImage: "person.crop.circle.badge.plus") { kontakte = true }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Nummer aus Kontakten übernehmen")
                    }
                } header: {
                    Text("Optional")
                } footer: {
                    Text("Tipp: Über das Kontakte-Symbol die eigene Karte wählen, dann wird die Nummer übernommen. Die Tastatur schlägt die eigene Nummer ebenfalls vor.")
                }
            }
            .navigationTitle("Profil anlegen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") {
                        guard let id = modell.zugang?.geraetId else { return }
                        let leer = Fahnder(name: "", spitzname: "", dienststelle: "", telefon: "", fotoBlob: nil, aktiv: true,
                                           fortbewegung: .fuss, fahrzeugId: nil, oepnv: nil, instanz: Instanz.companion.HAUPT, fahrzeugSeit: nil, aufzeichnung: true)
                        let profil = Verwaltung.shared.profilMitFoto(f: Verwaltung.shared.profil(f: leer, name: name, spitzname: spitzname, dienststelle: dienststelle, telefon: Kontaktwahl.nummer(telefon)), blobId: foto)
                        _ = modell.lage.setzen(art: .fahnder, id: id, daten: profil)
                    }
                    .disabled(!Verwaltung.shared.profilVollstaendig(name: name, spitzname: spitzname, dienststelle: dienststelle))
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abmelden") { abmelden = true }
                }
            }
            .sheet(isPresented: $kontakte) {
                Kontaktwahl { telefon = Kontaktwahl.nummer($0) }.ignoresSafeArea()
            }
            .alert("Dieses Gerät vom Server abmelden?", isPresented: $abmelden) {
                Button("Abbrechen", role: .cancel) {}
                Button("Abmelden", role: .destructive) { modell.abmelden() }
            } message: {
                Text("Alle Einsatzdaten werden von diesem Gerät entfernt. Für eine erneute Anmeldung wird der Zugangscode benötigt.")
            }
        }
    }
}
