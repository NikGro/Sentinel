import SentinelKern
import SwiftUI
import PhotosUI

/// Mehr-Tab im Dienst wie in der früheren App: Weg ins Hauptmenü, Einsatz (Funkkanal, Ebenen und Pakete), Version.
struct Mehr: View {
    @Environment(AppModell.self) private var modell
    let hauptmenue: () -> Void
    @State private var lage = false

    var body: some View {
        let stand = modell.stand
        NavigationStack {
            List {
                Section {
                    Button(action: hauptmenue) {
                        HStack {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Hauptmenü").foregroundStyle(Color.primary)
                                    Text("Im Dienst · Geöffnet: \(stand.aktuelleInstanz?.data.name ?? "")").font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: { Image(systemName: "square.stack.3d.up.fill").foregroundStyle(Color.accentColor) }
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                    }
                    .tint(.primary)
                    .accessibilityLabel("Hauptmenü, Im Dienst, Geöffnet: \(stand.aktuelleInstanz?.data.name ?? "")")
                } footer: {
                    Text("Ihr Standort wird mit den eigenen Kräften geteilt, auch im Hintergrund, und nur an den eigenen Sentinel-Server übertragen.")
                }
                Section("Einsatz") {
                    Button { lage = true } label: {
                        Zeile(titel: "Funkkanal und Einsatzinformationen", symbol: "antenna.radiowaves.left.and.right")
                    }
                    .tint(.primary)
                    NavigationLink { ZentraleAnsicht(teil: .ebenen) } label: {
                        Label("Ebenen und Pakete", systemImage: "square.3.layers.3d")
                    }
                }
                Section("Über") {
                    LabeledContent("Version", value: Bundle.main.versionMitBuild)
                }
            }
            .navigationTitle("Mehr")
            .tabkopf(Tabkopf(titel: "Mehr"))
            .sheet(isPresented: $lage) { LageEditor() }
        }
    }
}

/// Listenzeile mit Symbol und Pfeil, für Knöpfe, die ein Fenster öffnen.
private struct Zeile: View {
    let titel: String
    let symbol: String

    var body: some View {
        HStack {
            Label { Text(titel).foregroundStyle(Color.primary) } icon: { Image(systemName: symbol).foregroundStyle(Color.accentColor) }
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
    }
}

/// Rundes Bild einer Kraft: Foto oder der Spitzname auf farbigem Grund.
struct Kraftbild: View {
    let spitzname: String
    var foto: String?
    var groesse: CGFloat = 44
    /// Wie bisher: grün, wenn im Dienst und verbunden, sonst grau (eigenes Profil in der Akzentfarbe).
    var farbe: Color = .accentColor

    var body: some View {
        Group {
            if let foto {
                ServerBild(blobId: foto)
            } else {
                Text(spitzname)
                    .font(.system(size: groesse * 0.32, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .padding(.horizontal, groesse * 0.12)
                    .foregroundStyle(farbe)
                    .frame(width: groesse, height: groesse)
                    .background(farbe.opacity(0.25))
            }
        }
        .frame(width: groesse, height: groesse)
        .clipShape(.circle)
    }
}

/// Mehr im Hauptmenü: eigenes Profil, Verwaltung, Sicherheit, Verbindung.
private struct HauptmenueMehr: View {
    @Environment(AppModell.self) private var modell
    @State private var profil = false
    @State private var abmelden = false

    var body: some View {
        let stand = modell.stand
        @Bindable var m = modell
        NavigationStack {
            List {
                if let ich = stand.ich {
                    Section {
                        Button { profil = true } label: {
                            HStack(spacing: 12) {
                                Kraftbild(spitzname: ich.data.spitzname, foto: ich.data.fotoBlob, groesse: 52)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ich.data.spitzname).font(.title3.weight(.semibold)).foregroundStyle(Color.primary)
                                    Text([ich.data.name, ich.data.dienststelle].filter { !$0.isEmpty }.joined(separator: ", ")).font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                        }
                        .tint(Color.primary)
                    } footer: {
                        Text("Profil bearbeiten: Spitzname, Name, Dienststelle und Foto.")
                    }
                }
                Section("Verwaltung") {
                    NavigationLink { ZentraleAnsicht(teil: .geraete) } label: { Label("Geräte und Zugangscode", systemImage: "iphone") }
                    NavigationLink { TrackerListe() } label: { Label("GPS-Tracker", systemImage: "dot.radiowaves.left.and.right") }
                    NavigationLink { ZentraleAnsicht(teil: .argus) } label: { Label("Argus Predict", systemImage: "chart.bar.xaxis") }
                }
                Section {
                    Toggle(isOn: $m.sperreAn) { Label("App-Sperre", systemImage: "faceid") }
                    if modell.sperreAn {
                        Picker("Sperren", selection: $m.sperreFrist) {
                            ForEach(AppSperre.shared.fristen, id: \.sekunden) { f in Text(f.titel).tag(Int(f.sekunden)) }
                        }
                    }
                } header: {
                    Text("Sicherheit")
                } footer: {
                    Text("Beim Verlassen wird die App gesperrt und erst nach Face ID, Touch ID oder Gerätecode wieder freigegeben. Im App-Umschalter sind nie Einsatzdaten zu sehen.")
                }
                Section("Verbindung") {
                    LabeledContent("Server", value: modell.zugang.flatMap { URL(string: $0.server)?.host() } ?? "–")
                    LabeledContent("Zustand", value: modell.verbindungszustand == .verbunden ? "Verbunden" : (modell.verbindungszustand == .verbinde ? "Verbindet" : "Getrennt"))
                }
                Section("Über") {
                    LabeledContent("Version", value: Bundle.main.versionMitBuild)
                    Button("Gerät abmelden", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { abmelden = true }
                }
            }
            .navigationTitle("Mehr")
            .tabkopf(Tabkopf(titel: "Mehr"))
            .sheet(isPresented: $profil) { if let ich = stand.ich { ProfilEditor(id: ich.id, f: ich.data) } }
            .confirmationDialog("Abmelden?", isPresented: $abmelden, titleVisibility: .visible) {
                Button("Abmelden", role: .destructive) { modell.abmelden() }
            } message: {
                Text("Die Anmeldung und alle Einsatzdaten werden von diesem Gerät entfernt.")
            }
        }
    }
}

private struct ProfilEditor: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let id: String
    let f: Fahnder
    @State private var name = ""
    @State private var spitzname = ""
    @State private var dienststelle = ""
    @State private var telefon = ""
    @State private var foto: String?
    @State private var fotoAuswahl: PhotosPickerItem?
    @State private var laedt = false

    var body: some View {
        let fehlt = Verwaltung.shared.profilFehlt(spitzname: spitzname)
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 10) {
                        Kraftbild(spitzname: spitzname.isEmpty ? "?" : spitzname, foto: foto, groesse: 96)
                            .overlay { if laedt { ProgressView() } }
                        HStack(spacing: 16) {
                            PhotosPicker(selection: $fotoAuswahl, matching: .images) {
                                Text(foto == nil ? "Foto hinzufügen" : "Foto ändern")
                            }
                            if foto != nil {
                                Button("Entfernen", role: .destructive) { foto = nil }
                            }
                        }
                        .buttonStyle(.borderless)
                        .font(.subheadline.weight(.semibold))
                        .disabled(laedt)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
                Section {
                    TextField("Spitzname", text: $spitzname)
                    TextField("Name", text: $name)
                    TextField("Dienststelle", text: $dienststelle)
                    TextField("Telefon", text: $telefon).keyboardType(.phonePad)
                } footer: {
                    if let fehlt { Text(fehlt) }
                }
            }
            .navigationTitle("Mein Profil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        _ = modell.lage.setzen(art: .fahnder, id: id, daten: Verwaltung.shared.profilMitFoto(f: Verwaltung.shared.profil(f: f, name: name, spitzname: spitzname, dienststelle: dienststelle, telefon: telefon), blobId: foto))
                        schliessen()
                    }
                    .disabled(fehlt != nil)
                }
            }
            .onAppear { name = f.name; spitzname = f.spitzname; dienststelle = f.dienststelle; telefon = f.telefon; foto = f.fotoBlob }
            .onChange(of: fotoAuswahl) { _, neu in
                guard let neu else { return }
                Task { await hochladen(neu) }
            }
        }
    }

    private func hochladen(_ item: PhotosPickerItem) async {
        laedt = true
        defer { laedt = false; fotoAuswahl = nil }
        guard let api = modell.api,
              let roh = try? await item.loadTransferable(type: Data.self),
              let klein = Bildspeicher.verkleinern(roh),
              let d = try? await api.hochladen(daten: Bruecke.shared.ausData(d: klein), mime: "image/jpeg") else { return }
        foto = d.id
    }
}

private struct LageEditor: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    @State private var kanal = ""
    @State private var titel = ""
    @State private var hinweise = ""

    var body: some View {
        let e = modell.stand.einsatz
        NavigationStack {
            Form {
                TextField("Funkkanal", text: $kanal)
                TextField("Lage", text: $titel)
                Section("Hinweise") { TextField("Hinweise", text: $hinweise, axis: .vertical).lineLimit(3...10) }
            }
            .navigationTitle("Funkkanal und Lage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        let k = kanal.trimmingCharacters(in: .whitespaces)
                        if k != (e.funkkanal ?? "") { _ = modell.lage.funkkanalSetzen(kanal: k.isEmpty ? nil : k) }
                        if titel != e.titel || hinweise != e.hinweise { _ = modell.lage.lageSetzen(titel: titel.trimmingCharacters(in: .whitespaces), hinweise: hinweise) }
                        schliessen()
                    }
                }
            }
            .onAppear { kanal = e.funkkanal ?? ""; titel = e.titel; hinweise = e.hinweise }
        }
    }
}

/// Hauptmenü außerhalb bzw. oberhalb der Instanzen, wie in der früheren App mit den Tabs Instanzen und Mehr.
struct Hauptmenue: View {
    let schliessen: () -> Void

    var body: some View {
        TabView {
            Tab("Instanzen", systemImage: "square.stack.3d.up.fill") { Instanzen(schliessen: schliessen) }
            Tab("Mehr", systemImage: "ellipsis") { HauptmenueMehr() }
        }
    }
}

/// Instanzen öffnen, beitreten, anlegen, umbenennen, löschen; Sonderbereiche (dauerhafte Orte, Pakete).
private struct Instanzen: View {
    @Environment(AppModell.self) private var modell
    let schliessen: () -> Void
    @State private var neu: NamenAuswahl?
    @State private var umbenennen: NamenAuswahl?
    @State private var loeschen: Versioniert<Instanz>?

    struct NamenAuswahl: Identifiable {
        let id: String
        let titel: String
        let paket: Bool
        let name: String
        let beschreibung: String
    }

    var body: some View {
        let stand = modell.stand
        NavigationStack {
            List {
                Section {
                    ForEach(stand.eigeneInstanzen, id: \.id) { i in
                        let offen = i.id == stand.instanz && stand.imDienst
                        Button {
                            if !offen { _ = modell.lage.instanzWechseln(id: i.id) }
                            schliessen()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "map.fill").foregroundStyle(Color.primary).frame(width: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(i.data.name).font(.headline).foregroundStyle(Color.primary)
                                    let b = Verwaltung.shared.beschreibung(stand: stand, i: i)
                                    if offen { Text("Geöffnet").font(.caption.weight(.semibold)).foregroundStyle(.green) }
                                    else if !b.isEmpty { Text(b).font(.caption).foregroundStyle(.secondary) }
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                        }
                        .tint(Color.primary)
                        .accessibilityIdentifier("instanz-oeffnen")
                        .contextMenu { instanzMenue(stand, i) }
                        .swipeActions {
                            if Verwaltung.shared.darfVerlassen(i: i) { Button("Verlassen") { _ = modell.lage.instanzVerlassen(id: i.id) }.tint(.orange) }
                        }
                    }
                    Button("Neue Instanz", systemImage: "plus.circle.fill") {
                        neu = NamenAuswahl(id: "neu", titel: "Neue Instanz", paket: false, name: "", beschreibung: "")
                    }
                } header: {
                    Text("Meine Instanzen")
                } footer: {
                    Text("Antippen öffnet, nach links wischen verlässt. Jede Instanz hat ihre eigene Lage, eigene Ziele, A-Position und Notrufe. Geöffnet ist immer genau eine. Löschen lässt sich eine Instanz nach dem Verlassen unter „Weitere Instanzen“.")
                }
                if !stand.andereInstanzen.isEmpty {
                    Section("Weitere Instanzen") {
                        ForEach(stand.andereInstanzen, id: \.id) { i in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(i.data.name)
                                    let b = Verwaltung.shared.beschreibung(stand: stand, i: i)
                                    if !b.isEmpty { Text(b).font(.caption).foregroundStyle(.secondary) }
                                }
                                Spacer()
                                Button("Beitreten") { _ = modell.lage.instanzBeitreten(id: i.id) }
                                    .buttonStyle(.bordered).buttonBorderShape(.capsule)
                            }
                        }
                    }
                }
                Section {
                    Button {
                        modell.dauerhaftOffen = true
                        schliessen()
                    } label: {
                        Sonderzeile(titel: "Dauerhafte Orte bearbeiten", text: "Gilt in allen Instanzen. Nur Werkzeuge für Markierungen.", symbol: "pin.fill")
                    }
                    .tint(Color.primary)
                    NavigationLink {
                        PaketListe(schliessen: schliessen)
                    } label: {
                        Sonderzeile(titel: "Paket vorbereiten", text: "Pakete anlegen und bearbeiten, dann in einen Einsatz übernehmen.", symbol: "shippingbox.fill")
                    }
                } header: {
                    Label("Sonderbereiche", systemImage: "wrench.and.screwdriver")
                }
                .listRowBackground(Color.purple.opacity(0.12))
            }
            .navigationTitle("Hauptmenü")
            .tabkopf(Tabkopf(titel: "Hauptmenü"))

            .sheet(item: $neu) { a in
                NamenEditor(titel: a.titel, name0: "", beschreibung0: "") { name, beschreibung in
                    _ = modell.lage.instanzErstellen(name: name, beschreibung: beschreibung, paket: a.paket)
                }
            }
            .sheet(item: $umbenennen) { a in
                NamenEditor(titel: a.titel, name0: a.name, beschreibung0: a.beschreibung) { name, beschreibung in
                    _ = modell.lage.instanzBearbeiten(id: a.id, name: name, beschreibung: beschreibung)
                }
            }
            .confirmationDialog("„\(loeschen?.data.name ?? "")“ löschen?", isPresented: Binding(get: { loeschen != nil }, set: { if !$0 { loeschen = nil } }), titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    if let l = loeschen { _ = modell.lage.instanzLoeschen(id: l.id) }
                    loeschen = nil
                }
            } message: {
                Text("Alle Inhalte darin werden für alle entfernt.")
            }
        }
    }

    @ViewBuilder
    private func instanzMenue(_ stand: LageStand, _ i: Versioniert<Instanz>) -> some View {
        if Verwaltung.shared.darfBearbeiten(stand: stand, i: i) {
            Button("Umbenennen", systemImage: "pencil") {
                umbenennen = NamenAuswahl(id: i.id, titel: "Umbenennen", paket: i.data.istPaket, name: i.data.name, beschreibung: i.data.beschreibung)
            }
            Button("Löschen", systemImage: "trash", role: .destructive) { loeschen = i }
        }
        if !i.data.istPaket, Verwaltung.shared.darfVerlassen(i: i) {
            Button("Verlassen", systemImage: "rectangle.portrait.and.arrow.right") { _ = modell.lage.instanzVerlassen(id: i.id) }
        }
    }
}

/// Zeile eines Sonderbereichs im Hauptmenü.
private struct Sonderzeile: View {
    let titel: String
    let text: String
    let symbol: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(.purple).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(titel).font(.headline).foregroundStyle(Color.primary)
                Text(text).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// Pakete: vorbereiten (öffnet das Paket auf der Karte), in den Einsatz übernehmen, umbenennen, löschen.
private struct PaketListe: View {
    @Environment(AppModell.self) private var modell
    let schliessen: () -> Void
    @State private var neu = false
    @State private var umbenennen: Versioniert<Instanz>?
    @State private var loeschen: Versioniert<Instanz>?

    var body: some View {
        let stand = modell.stand
        List {
                Section("Pakete") {
                    ForEach(stand.pakete, id: \.id) { p in
                        Menu {
                            Button("Vorbereiten", systemImage: "pencil.and.outline") {
                                if !stand.istPaketbereich { modell.vorherigeInstanz = stand.instanz }
                                _ = modell.lage.instanzWechseln(id: p.id)
                                schliessen()
                            }
                            if let ziel = stand.aktuelleInstanz, !ziel.data.istPaket {
                                Button("In „\(ziel.data.name)“ übernehmen", systemImage: "square.and.arrow.down") { _ = modell.lage.paketUebernehmen(paketId: p.id) }
                            }
                            if Verwaltung.shared.darfBearbeiten(stand: stand, i: p) {
                                Button("Umbenennen", systemImage: "pencil") { umbenennen = p }
                                Button("Löschen", systemImage: "trash", role: .destructive) { loeschen = p }
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.data.name).foregroundStyle(Color.primary)
                                if !p.data.beschreibung.isEmpty { Text(p.data.beschreibung).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }
                    Button("Neues Paket", systemImage: "plus.circle.fill") {
                        neu = true
                    }
                }
        }
        .navigationTitle("Pakete")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $neu) {
            NamenEditor(titel: "Neues Paket", name0: "", beschreibung0: "") { name, beschreibung in
                _ = modell.lage.instanzErstellen(name: name, beschreibung: beschreibung, paket: true)
            }
        }
        .sheet(isPresented: Binding(get: { umbenennen != nil }, set: { if !$0 { umbenennen = nil } })) {
            if let p = umbenennen {
                NamenEditor(titel: "Umbenennen", name0: p.data.name, beschreibung0: p.data.beschreibung) { name, beschreibung in
                    _ = modell.lage.instanzBearbeiten(id: p.id, name: name, beschreibung: beschreibung)
                }
            }
        }
        .confirmationDialog("„\(loeschen?.data.name ?? "")“ löschen?", isPresented: Binding(get: { loeschen != nil }, set: { if !$0 { loeschen = nil } }), titleVisibility: .visible) {
            Button("Löschen", role: .destructive) {
                if let l = loeschen { _ = modell.lage.instanzLoeschen(id: l.id) }
                loeschen = nil
            }
        }
    }
}

private struct NamenEditor: View {
    @Environment(\.dismiss) private var schliessen
    let titel: String
    let name0: String
    let beschreibung0: String
    let sichern: (String, String) -> Void
    @State private var name = ""
    @State private var beschreibung = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                TextField("Beschreibung (optional)", text: $beschreibung, axis: .vertical)
            }
            .navigationTitle(titel)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        sichern(name.trimmingCharacters(in: .whitespaces), beschreibung.trimmingCharacters(in: .whitespaces))
                        schliessen()
                    }
                    .disabled(Verwaltung.shared.nameFehlt(name: name) != nil)
                }
            }
            .onAppear { name = name0; beschreibung = beschreibung0 }
        }
        .presentationDetents([.medium])
    }
}

extension Bundle {
    /// Version wie bisher mit Build-Nummer, z. B. „0.51.1 (12)“.
    var versionMitBuild: String {
        let v = object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }
}
