import ContactsUI
import SentinelKern
import SwiftUI
import PhotosUI

/// Mehr-Tab im Dienst wie in der früheren App: Weg ins Hauptmenü, Einsatz (Funkkanal, Ebenen und Pakete), Version.
struct Mehr: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.openURL) private var oeffnen
    let hauptmenue: () -> Void

    var body: some View {
        let stand = modell.stand
        let bereich = Sonderbereich.shared.leiste(stand: stand, b: modell.bereich) ?? "Geöffnet: \(stand.aktuelleInstanz?.data.name ?? "KSOD")"
        NavigationStack {
            List {
                Section {
                    Button(action: hauptmenue) {
                        HStack(spacing: 12) {
                            Image(systemName: "square.stack.3d.up.fill").foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Hauptmenü")
                                Text("Im Dienst · \(bereich)").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Zeilenpfeil()
                        }
                        .contentShape(.rect)
                    }
                    .tint(.primary)
                    .accessibilityLabel("Hauptmenü, Im Dienst, \(bereich)")
                    if modell.standort.verweigert {
                        Button("Standortzugriff in den Einstellungen erlauben", systemImage: "exclamationmark.triangle.fill") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { oeffnen(url) }
                        }
                        .foregroundStyle(.orange)
                    }
                } footer: {
                    Text("Ihr Standort wird mit den eigenen Kräften geteilt, auch im Hintergrund, und nur an den eigenen Sentinel-Server übertragen.")
                }
                Section("Einsatz") {
                    NavigationLink { EinsatzSeite() } label: {
                        Label("Funkkanal und Einsatzinformationen", systemImage: "antenna.radiowaves.left.and.right")
                    }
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
        }
    }
}

/// Mehr › Funkkanal und Einsatzinformationen wie bisher: Kanal (antippen öffnet die Eingabe), Einsatzinformationen
/// mit „Für alle übernehmen“.
private struct EinsatzSeite: View {
    @Environment(AppModell.self) private var modell
    @State private var hinweise = ""
    @State private var kanal = false

    var body: some View {
        let e = modell.stand.einsatz
        Form {
            Section("Funkkanal") {
                Button { kanal = true } label: {
                    LabeledContent("Kanal", value: e.funkkanal ?? "nicht gesetzt")
                }
                .tint(.primary)
            }
            Section {
                TextField("Auftrag, Treffpunkt, Eigensicherung …", text: $hinweise, axis: .vertical)
                    .lineLimit(4...12)
                    .leerbar($hinweise)
                Button("Für alle übernehmen") {
                    _ = modell.lage.lageSetzen(titel: String(e.titel.prefix(80)), hinweise: String(hinweise.prefix(4000)))
                }
                .disabled(hinweise == e.hinweise)
            } header: {
                Text("Einsatzinformationen")
            } footer: {
                Text("Der Name der Lage ist der Name der Instanz; umbenennen unter Instanzen.")
            }
        }
        .navigationTitle("Einsatz")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { hinweise = e.hinweise }
        .sheet(isPresented: $kanal) {
            FunkkanalEditor(aktuell: e.funkkanal).presentationDetents([.height(260)])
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

/// Eigenes Profil wie bisher: Pflichtangaben, optional Profilbild und Handynummer (auch aus den Kontakten),
/// darunter „Dieses Gerät abmelden“.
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
    @State private var kontakte = false
    @State private var abmelden = false

    var body: some View {
        let fehlt = Verwaltung.shared.profilFehlt(spitzname: spitzname)
        NavigationStack {
            Form {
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
                Section {
                    Button("Dieses Gerät abmelden", role: .destructive) { abmelden = true }
                }
            }
            .navigationTitle("Profil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        _ = modell.lage.setzen(art: .fahnder, id: id, daten: Verwaltung.shared.profilMitFoto(f: Verwaltung.shared.profil(f: f, name: name, spitzname: spitzname, dienststelle: dienststelle, telefon: Kontaktwahl.nummer(telefon)), blobId: foto))
                        schliessen()
                    }
                    .disabled(fehlt != nil)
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
            .onAppear { name = f.name; spitzname = f.spitzname; dienststelle = f.dienststelle; telefon = f.telefon; foto = f.fotoBlob }
        }
    }
}

/// Rufnummer aus den Kontakten wählen (wie bisher).
struct Kontaktwahl: UIViewControllerRepresentable {
    let gewaehlt: (String) -> Void

    /// Rufnummer in die Form bringen, die der Server annimmt (Ziffern, Leerzeichen, +, Klammern, Schräg- und Bindestrich).
    static func nummer(_ eingabe: String) -> String {
        let erlaubt = CharacterSet(charactersIn: "+0123456789 ()/-")
        let sauber = String(eingabe.unicodeScalars.filter { erlaubt.contains($0) })
        return String(sauber.trimmingCharacters(in: .whitespaces).prefix(24))
    }

    func makeCoordinator() -> Koordinator { Koordinator(gewaehlt: gewaehlt) }

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let c = CNContactPickerViewController()
        c.delegate = context.coordinator
        c.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        c.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
        c.predicateForSelectionOfContact = NSPredicate(format: "phoneNumbers.@count == 1")
        return c
    }

    func updateUIViewController(_ controller: CNContactPickerViewController, context: Context) {}

    final class Koordinator: NSObject, CNContactPickerDelegate {
        let gewaehlt: (String) -> Void
        init(gewaehlt: @escaping (String) -> Void) { self.gewaehlt = gewaehlt }
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            if let n = contact.phoneNumbers.first?.value.stringValue { gewaehlt(n) }
        }
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) {
            if let n = (contactProperty.value as? CNPhoneNumber)?.stringValue { gewaehlt(n) }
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
                if !stand.imDienst {
                    Section {
                        Label("Außer Dienst", systemImage: "moon.zzz.fill").foregroundStyle(.secondary)
                    } footer: {
                        Text("Eine Instanz öffnen oder beitreten, um in den Dienst zu gehen. Lage, Ziele, Kräfte und Chat gibt es nur innerhalb einer Instanz.")
                    }
                }
                Section {
                    ForEach(stand.eigeneInstanzen, id: \.id) { i in
                        // Antippen öffnet, nach links wischen verlässt (geht überall, auch bei der Standardinstanz; wer
                        // keine Instanz mehr hat, ist außer Dienst). Gelöscht wird erst nach dem Verlassen, darunter.
                        let offen = i.id == stand.instanz && stand.imDienst && !modell.dauerhaftOffen
                        Button {
                            if !offen { _ = modell.lage.instanzWechseln(id: i.id) }
                            schliessen()
                        } label: {
                            Instanzzeile(i: i, offen: offen)
                        }
                        .tint(Color.primary)
                        .accessibilityIdentifier("instanz-oeffnen")
                        .swipeActions(edge: .trailing) {
                            Button("Verlassen", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { _ = modell.lage.instanzVerlassen(id: i.id) }
                        }
                        .contextMenu { instanzMenue(stand, i) }
                    }
                    Button("Neue Instanz", systemImage: "plus.circle.fill") {
                        neu = NamenAuswahl(id: "neu", titel: "Neue Instanz", paket: false, name: "", beschreibung: "")
                    }
                } header: {
                    Text("Meine Instanzen")
                } footer: {
                    Text("Antippen öffnet, nach links wischen verlässt. Jede Instanz hat ihre eigene Lage, eigene Ziele, Chats, A-Position und Notrufe. Geöffnet ist immer genau eine. Aus den anderen kommen A-Position und Notruf als Hinweis. Löschen lässt sich eine Instanz nach dem Verlassen unter „Weitere Instanzen“.")
                }
                if !stand.andereInstanzen.isEmpty {
                    Section {
                        ForEach(stand.andereInstanzen, id: \.id) { i in
                            // Antippen tritt bei, nach links wischen löscht.
                            Button { _ = modell.lage.instanzBeitreten(id: i.id) } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(i.data.name)
                                        Text(Verwaltung.shared.mitglieder(i: i)).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Zeilenpfeil()
                                }
                                .contentShape(.rect)
                            }
                            .tint(Color.primary)
                            .accessibilityHint("Tritt der Instanz bei")
                            .swipeActions(edge: .trailing) {
                                if Verwaltung.shared.darfLoeschen(i: i) {
                                    Button("Löschen", systemImage: "trash", role: .destructive) { loeschen = i }
                                }
                            }
                            .contextMenu {
                                if Verwaltung.shared.darfLoeschen(i: i) {
                                    Button("Löschen", systemImage: "trash", role: .destructive) { loeschen = i }
                                }
                            }
                        }
                    } header: {
                        Text("Weitere Instanzen")
                    } footer: {
                        Text("Antippen tritt bei, nach links wischen löscht.")
                    }
                }
                Section {
                    Button {
                        modell.dauerhaftOffen = true
                        schliessen()
                    } label: {
                        Sonderzeile(titel: "Dauerhafte Orte bearbeiten", text: "Gilt in allen Instanzen. Nur Werkzeuge für Markierungen.", symbol: "pin.fill", offen: modell.dauerhaftOffen)
                    }
                    .tint(Color.primary)
                    NavigationLink {
                        PaketListe(schliessen: schliessen)
                    } label: {
                        Sonderzeile(titel: "Paket vorbereiten", text: "Pakete anlegen und bearbeiten, dann in einen Einsatz übernehmen.", symbol: "shippingbox.fill", offen: stand.istPaketbereich)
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
            .alert("„\(loeschen?.data.name ?? "")“ löschen?", isPresented: Binding(get: { loeschen != nil }, set: { if !$0 { loeschen = nil } })) {
                Button("Abbrechen", role: .cancel) {}
                Button("Löschen", role: .destructive) {
                    if let l = loeschen { _ = modell.lage.instanzLoeschen(id: l.id) }
                }
            } message: {
                Text("Lage, Ziele, Chats und Bestreifung dieser Instanz werden für alle Mitglieder gelöscht. Das lässt sich nicht rückgängig machen.")
            }
        }
    }

    /// Wie bisher: Umbenennen (nicht bei der Standardinstanz) und Verlassen; Löschen erst unter „Weitere Instanzen“.
    @ViewBuilder
    private func instanzMenue(_ stand: LageStand, _ i: Versioniert<Instanz>) -> some View {
        if Verwaltung.shared.darfLoeschen(i: i) {
            Button("Umbenennen", systemImage: "pencil") {
                umbenennen = NamenAuswahl(id: i.id, titel: "Instanz bearbeiten", paket: i.data.istPaket, name: i.data.name, beschreibung: i.data.beschreibung)
            }
        }
        Button("Verlassen", systemImage: "rectangle.portrait.and.arrow.right") { _ = modell.lage.instanzVerlassen(id: i.id) }
    }
}

/// Zeile einer eigenen Instanz wie bisher: Symbol (Karte für die Standardinstanz, sonst Fadenkreuz), Name, darunter
/// „Geöffnet“ in Grün oder die Beschreibung, rechts der Pfeil.
private struct Instanzzeile: View {
    let i: Versioniert<Instanz>
    let offen: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: i.id == Instanz.companion.HAUPT ? "map.fill" : "scope")
                .foregroundStyle(.tint)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(i.data.name).font(.body.weight(offen ? .semibold : .regular))
                if offen {
                    Text("Geöffnet").font(.caption.weight(.semibold)).foregroundStyle(.green)
                } else if !i.data.beschreibung.isEmpty {
                    Text(i.data.beschreibung).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 6)
            Zeilenpfeil()
        }
        .lineLimit(1)
        .contentShape(.rect)
        .accessibilityHint("Öffnet die Instanz")
    }
}

/// Pfeil am rechten Rand einer Zeile, die beim Antippen weiterführt (wie in den Einstellungen).
struct Zeilenpfeil: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }
}

/// Zeile eines Sonderbereichs im Hauptmenü.
private struct Sonderzeile: View {
    let titel: String
    let text: String
    let symbol: String
    var offen = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(.purple).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(titel).font(.body.weight(.semibold))
                Text(text).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if offen { Text("Geöffnet").font(.caption.weight(.semibold)).foregroundStyle(.purple) }
        }
    }
}

/// Pakete wie bisher: je Paket Name und Beschreibung, darunter die Kapseln „Bearbeiten“ und „In „X“ übernehmen“
/// (mit Rückfrage); Wischen löscht oder benennt um.
private struct PaketListe: View {
    @Environment(AppModell.self) private var modell
    let schliessen: () -> Void
    @State private var neu = false
    @State private var umbenennen: Versioniert<Instanz>?
    @State private var loeschen: Versioniert<Instanz>?
    @State private var uebernehmen: Versioniert<Instanz>?

    /// Einsatz, in den übernommen wird: der geöffnete, oder beim Bearbeiten eines Pakets der vorherige.
    private func zielInstanz(_ stand: LageStand) -> Versioniert<Instanz>? {
        stand.istPaketbereich ? stand.instanzen[Sonderbereich.shared.zurueck(stand: stand, vorher: modell.vorherigeInstanz)] : stand.aktuelleInstanz
    }

    var body: some View {
        let stand = modell.stand
        let ziel = zielInstanz(stand)
        let sonder = Color(hex: Farben.shared.SONDERBEREICH)
        List {
            Section {
                if stand.pakete.isEmpty {
                    Text("Noch keine Pakete.").foregroundStyle(.secondary)
                }
                ForEach(stand.pakete, id: \.id) { p in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "shippingbox.fill").foregroundStyle(sonder)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.data.name).font(.headline)
                                if !p.data.beschreibung.isEmpty {
                                    Text(p.data.beschreibung).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if p.id == stand.instanz {
                                Text("In Bearbeitung").font(.caption.weight(.semibold)).foregroundStyle(sonder)
                            }
                        }
                        HStack {
                            Button("Bearbeiten", systemImage: "pencil.and.outline") {
                                if !stand.istPaketbereich { modell.vorherigeInstanz = stand.instanz }
                                _ = modell.lage.instanzWechseln(id: p.id)
                                schliessen()
                            }
                            Spacer()
                            if let ziel {
                                Button("In „\(ziel.data.name)“ übernehmen", systemImage: "square.and.arrow.down") { uebernehmen = p }
                            }
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .font(.subheadline)
                    }
                    .swipeActions(edge: .trailing) {
                        if Verwaltung.shared.darfBearbeiten(stand: stand, i: p) {
                            Button("Löschen", systemImage: "trash", role: .destructive) { loeschen = p }
                            Button("Umbenennen", systemImage: "pencil") { umbenennen = p }
                        }
                    }
                }
                Button("Neues Paket", systemImage: "plus.circle.fill") { neu = true }
            } footer: {
                Text("Pakete liegen in einer Bibliothek auf dem Server und stehen in allen Instanzen zur Verfügung. Beim Bearbeiten sind nur die Werkzeuge zum Anlegen sichtbar.")
            }
        }
        .navigationTitle("Pakete")
        .sheet(isPresented: $neu) {
            NamenEditor(titel: "Neues Paket", name0: "", beschreibung0: "") { name, beschreibung in
                if !stand.istPaketbereich { modell.vorherigeInstanz = stand.instanz }
                _ = modell.lage.instanzErstellen(name: name, beschreibung: beschreibung, paket: true)
                schliessen()
            }
        }
        .sheet(isPresented: Binding(get: { umbenennen != nil }, set: { if !$0 { umbenennen = nil } })) {
            if let p = umbenennen {
                NamenEditor(titel: "Paket bearbeiten", name0: p.data.name, beschreibung0: p.data.beschreibung) { name, beschreibung in
                    _ = modell.lage.instanzBearbeiten(id: p.id, name: name, beschreibung: beschreibung)
                }
            }
        }
        .alert("„\(uebernehmen?.data.name ?? "")“ übernehmen?", isPresented: Binding(get: { uebernehmen != nil }, set: { if !$0 { uebernehmen = nil } })) {
            Button("Abbrechen", role: .cancel) {}
            Button("Übernehmen") {
                guard let p = uebernehmen, let ziel else { return }
                // Aus einem geöffneten Paket heraus zuerst zurück in den Einsatz, dann übernehmen (gleiche Verbindung,
                // also in dieser Reihenfolge).
                if stand.istPaketbereich { _ = modell.lage.instanzWechseln(id: ziel.id) }
                _ = modell.lage.paketUebernehmen(paketId: p.id)
            }
        } message: {
            Text("Alle Objekte des Pakets werden in „\(ziel?.data.name ?? "")“ kopiert und sind danach eigenständige Objekte dieser Instanz. Das lässt sich nicht rückgängig machen.")
        }
        .alert("Paket „\(loeschen?.data.name ?? "")“ löschen?", isPresented: Binding(get: { loeschen != nil }, set: { if !$0 { loeschen = nil } })) {
            Button("Abbrechen", role: .cancel) {}
            Button("Löschen", role: .destructive) {
                if let l = loeschen { _ = modell.lage.instanzLoeschen(id: l.id) }
            }
        } message: {
            Text("Bereits übernommene Objekte bleiben in ihren Instanzen erhalten.")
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
                    .leerbar($name)
                TextField("Beschreibung (optional)", text: $beschreibung, axis: .vertical)
                    .lineLimit(2...5)
                    .leerbar($beschreibung)
            }
            .navigationTitle(titel)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        sichern(String(name.trimmingCharacters(in: .whitespaces).prefix(60)), String(beschreibung.prefix(500)))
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
