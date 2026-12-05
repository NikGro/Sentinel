import MapKit
import PhotosUI
import QuickLook
import SentinelKern
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Bilder vom eigenen Server, im Speicher zwischengehalten.
@MainActor
enum Bildspeicher {
    private static let speicher: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.totalCostLimit = 32 * 1024 * 1024
        return c
    }()

    static func laden(_ modell: AppModell, _ blobId: String) async -> UIImage? {
        if let b = speicher.object(forKey: blobId as NSString) { return b }
        guard let api = modell.api, let bytes = try? await api.datei(id: blobId) else { return nil }
        guard let bild = UIImage(data: Bruecke.shared.alsData(b: bytes)) else { return nil }
        speicher.setObject(bild, forKey: blobId as NSString, cost: Int(bild.size.width * bild.size.height * 4))
        return bild
    }

    /// Foto verkleinern (längste Kante wie auf Android) und als JPEG verpacken.
    static func verkleinern(_ daten: Data) -> Data? {
        guard let bild = UIImage(data: daten) else { return nil }
        let kante = CGFloat(Anhaenge.shared.FOTO_KANTE)
        let faktor = min(1, kante / max(bild.size.width, bild.size.height))
        let groesse = CGSize(width: (bild.size.width * faktor).rounded(), height: (bild.size.height * faktor).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let klein = UIGraphicsImageRenderer(size: groesse, format: format).image { _ in bild.draw(in: CGRect(origin: .zero, size: groesse)) }
        return klein.jpegData(compressionQuality: Anhaenge.shared.FOTO_QUALITAET)
    }
}

/// Bild vom Server; zeigt bis zum Laden einen Platzhalter.
struct ServerBild: View {
    @Environment(AppModell.self) private var modell
    let blobId: String
    var fuellen = true
    @State private var bild: UIImage?

    var body: some View {
        ZStack {
            Rectangle().fill(.fill.tertiary)
            if let bild {
                Image(uiImage: bild).resizable().aspectRatio(contentMode: fuellen ? .fill : .fit)
            } else {
                ProgressView()
            }
        }
        .clipped()
        .task(id: blobId) { bild = await Bildspeicher.laden(modell, blobId) }
    }
}

/// Fotos und Dateien eines Ziels (wie bisher): das Titelbild steht vorn und ist gekennzeichnet. Änderungen wirken
/// sofort (`aendern` erhält eine Änderung am jeweils aktuellen Stand).
struct AnhaengeAbschnitt: View {
    let ziel: Ziel
    let aendern: (@escaping (Ziel) -> Ziel) -> Void
    /// Nur ansehen (Zielansicht): ohne Hinzufügen und Entfernen.
    var nurAnsehen = false

    var body: some View {
        let A = Anhaenge.shared
        AnhangListe(
            anhaenge: A.geordnet(liste: ziel.anhaenge, titelfoto: A.titelfoto(z: ziel)), titelfoto: A.titelfoto(z: ziel), nurAnsehen: nurAnsehen,
            hinzufuegen: { a in aendern { A.hinzufuegen(z: $0, a: a) } },
            ersetzen: { id, a in aendern { A.ersetzen(z: $0, blobId: id, a: a) } },
            entfernen: { id in aendern { A.entfernen(z: $0, blobId: id) } },
            alsTitelfoto: { id in aendern { A.alsTitelfoto(z: $0, blobId: id) } }
        )
    }
}

/// Abschnitt „Fotos und Dateien (n)“ wie bisher, überall gleich: Raster aus Kacheln (Fotos und Dateien), dazu die
/// gestrichelte Kachel „Hinzufügen“ (Foto aufnehmen, Fotos aus Mediathek, Datei). Antippen bietet Ansehen,
/// Titelbild, Ersetzen und Entfernen; ohne Bearbeiten öffnet es direkt. Fotos im Vollbild, Dateien in der Vorschau.
struct AnhangListe: View {
    @Environment(AppModell.self) private var modell
    let anhaenge: [Anhang]
    var titelfoto: String? = nil
    var nurAnsehen = false
    let hinzufuegen: (Anhang) -> Void
    var ersetzen: ((String, Anhang) -> Void)? = nil
    let entfernen: (String) -> Void
    var alsTitelfoto: ((String) -> Void)? = nil

    @State private var blatt: Blatt?
    @State private var danach: Danach?
    @State private var ersetzt: String?
    @State private var mediathek = false
    @State private var kamera = false
    @State private var dateien = false
    @State private var auswahl: [PhotosPickerItem] = []
    @State private var laufend = 0
    @State private var fehler: String?
    @State private var foto: OffenesFoto?
    @State private var vorschau: URL?

    private enum Blatt: Identifiable {
        case quellen
        case aktionen(Anhang)
        var id: String {
            switch self {
            case .quellen: "quellen"
            case .aktionen(let a): a.blobId
            }
        }
    }

    struct OffenesFoto: Identifiable { let id: String; let titel: String }

    private enum Danach { case kamera, mediathek, dateien, ansehen(Anhang), ersetzen(String) }

    var body: some View {
        let A = Anhaenge.shared
        Section {
            if !anhaenge.isEmpty || !nurAnsehen {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                    ForEach(anhaenge, id: \.blobId) { a in kachel(a) }
                    if !nurAnsehen, A.kannHinzufuegen(liste: anhaenge) {
                        Button {
                            ersetzt = nil
                            blatt = .quellen
                        } label: {
                            Fotoplatzhalter(text: laufend > 0 ? nil : "Hinzufügen")
                                .overlay { if laufend > 0 { ProgressView() } }
                                .frame(height: 84)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .disabled(laufend > 0)
                        .accessibilityLabel("Foto oder Datei hinzufügen")
                    }
                }
                .padding(.vertical, 4)
                .sheet(item: $blatt, onDismiss: weiter) { inhalt($0) }
                .fullScreenCover(item: $foto) { f in Fotoansicht(blobId: f.id, titel: f.titel) }
                .photosPicker(isPresented: $mediathek, selection: $auswahl, maxSelectionCount: ersetzt == nil ? Int(A.MEDIATHEK_AUF_EINMAL) : 1, matching: .images)
                .onChange(of: auswahl) { _, neu in
                    guard !neu.isEmpty else { return }
                    Task {
                        for item in neu {
                            if let d = try? await item.loadTransferable(type: Data.self), let klein = Bildspeicher.verkleinern(d) {
                                await laden(klein, mime: "image/jpeg", name: "Foto.jpg")
                            }
                        }
                        auswahl = []
                    }
                }
                .fullScreenCover(isPresented: $kamera) {
                    Kameraaufnahme { bild in
                        kamera = false
                        if let bild, let d = bild.jpegData(compressionQuality: 1), let klein = Bildspeicher.verkleinern(d) {
                            Task { await laden(klein, mime: "image/jpeg", name: "Foto.jpg") }
                        }
                    }
                    .ignoresSafeArea()
                }
                .fileImporter(isPresented: $dateien, allowedContentTypes: [.item], allowsMultipleSelection: true) { r in
                    if case .success(let urls) = r { Task { for u in urls { await datei(u) } } }
                }
                .quickLookPreview($vorschau)
            }
            if let fehler {
                Label(fehler, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
        } header: {
            Text(A.ueberschrift(anzahl: Int32(anhaenge.count), titel: A.TITEL))
        } footer: {
            if !nurAnsehen, alsTitelfoto != nil, anhaenge.contains(where: { A.istBild(a: $0) }) {
                Text(A.TITELBILD_HINWEIS)
            }
        }
    }

    @ViewBuilder private func kachel(_ a: Anhang) -> some View {
        let A = Anhaenge.shared
        let titel = alsTitelfoto != nil && titelfoto == a.blobId && A.istBild(a: a)
        Button {
            if nurAnsehen { ansehen(a) } else { blatt = .aktionen(a) }
        } label: {
            ZStack(alignment: .bottomLeading) {
                if A.istBild(a: a) {
                    // Das Bild füllt die Kachel, bestimmt aber nicht ihre Größe.
                    Color.secondary.opacity(0.15)
                        .overlay { ServerBild(blobId: a.blobId) }
                        .clipped()
                } else {
                    VStack(spacing: 4) {
                        Image(systemName: A.istAudio(a: a) ? "waveform" : "doc.fill").font(.title2)
                        Text(A.beschriftung(a: a))
                            .font(.caption2)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.secondary.opacity(0.15))
                }
                if titel {
                    Text("Titelbild")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.ultraThinMaterial, in: .capsule)
                        .padding(5)
                }
            }
            .frame(height: 84)
            .frame(maxWidth: .infinity)
            .clipShape(.rect(cornerRadius: 12))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(titel ? "Titelbild" : A.beschriftung(a: a))
        .accessibilityHint(nurAnsehen ? "Ansehen" : "Ansehen, ersetzen oder entfernen")
    }

    @ViewBuilder private func inhalt(_ b: Blatt) -> some View {
        switch b {
        case .quellen:
            Auswahlblatt(titel: ersetzt == nil ? "Hinzufügen" : "Foto ersetzen", aktionen: quellen) { x in
                danach = x.id == "kamera" ? .kamera : x.id == "mediathek" ? .mediathek : .dateien
            }
        case .aktionen(let a):
            Auswahlblatt(titel: Anhaenge.shared.beschriftung(a: a), aktionen: aktionen(a)) { x in
                switch x.id {
                case "ansehen": danach = .ansehen(a)
                case "titel": alsTitelfoto?(a.blobId)
                case "ersetzen": danach = .ersetzen(a.blobId)
                case "entfernen": entfernen(a.blobId)
                default: break
                }
            }
        }
    }

    private var quellen: [Auswahlaktion] {
        var q: [Auswahlaktion] = []
        if UIImagePickerController.isSourceTypeAvailable(.camera) { q.append(Auswahlaktion(id: "kamera", titel: "Foto aufnehmen", symbol: "camera")) }
        q.append(Auswahlaktion(id: "mediathek", titel: ersetzt == nil ? "Fotos aus Mediathek" : "Foto aus Mediathek", symbol: "photo.on.rectangle"))
        if ersetzt == nil { q.append(Auswahlaktion(id: "datei", titel: "Datei", symbol: "doc")) }
        return q
    }

    private func aktionen(_ a: Anhang) -> [Auswahlaktion] {
        var x = [Auswahlaktion(id: "ansehen", titel: "Ansehen", symbol: "eye")]
        if Anhaenge.shared.istBild(a: a) {
            if alsTitelfoto != nil, titelfoto != a.blobId { x.append(Auswahlaktion(id: "titel", titel: "Als Titelbild verwenden", symbol: "star")) }
            x.append(Auswahlaktion(id: "ersetzen", titel: "Ersetzen", symbol: "arrow.triangle.2.circlepath"))
        }
        x.append(Auswahlaktion(id: "entfernen", titel: "Entfernen", symbol: "trash", rolle: .destructive))
        return x
    }

    /// Erst nach dem Schließen des Auswahlblatts: die gewählte Ansicht öffnen (nie zwei gleichzeitig).
    private func weiter() {
        guard let d = danach else { return }
        danach = nil
        switch d {
        case .kamera: kamera = true
        case .mediathek: mediathek = true
        case .dateien: dateien = true
        case .ansehen(let a): ansehen(a)
        case .ersetzen(let id):
            ersetzt = id
            blatt = .quellen
        }
    }

    private func ansehen(_ a: Anhang) {
        if Anhaenge.shared.istBild(a: a) { foto = OffenesFoto(id: a.blobId, titel: a.name.isEmpty ? "Foto" : a.name) } else { Task { await oeffnen(a) } }
    }

    private func datei(_ url: URL) async {
        let zugriff = url.startAccessingSecurityScopedResource()
        defer { if zugriff { url.stopAccessingSecurityScopedResource() } }
        guard let d = try? Data(contentsOf: url) else {
            fehler = Anhaenge.shared.UNLESBAR
            return
        }
        let typ = UTType(filenameExtension: url.pathExtension)
        if typ?.conforms(to: .image) == true, let klein = Bildspeicher.verkleinern(d) {
            await laden(klein, mime: "image/jpeg", name: url.lastPathComponent)
        } else {
            await laden(d, mime: typ?.preferredMIMEType ?? "application/octet-stream", name: url.lastPathComponent)
        }
    }

    private func laden(_ daten: Data, mime: String, name: String) async {
        guard let api = modell.api else { return }
        guard Int64(daten.count) <= Anhaenge.shared.MAX_BYTES else {
            fehler = Anhaenge.shared.ZU_GROSS
            return
        }
        laufend += 1
        defer { laufend -= 1 }
        do {
            let d = try await api.hochladen(daten: Bruecke.shared.ausData(d: daten), mime: mime)
            let neu = Anhaenge.shared.aus(d: d, name: name)
            if let alt = ersetzt, let ersetzen {
                ersetzen(alt, neu)
                ersetzt = nil
            } else {
                hinzufuegen(neu)
            }
            fehler = nil
        } catch {
            fehler = error.localizedDescription
        }
    }

    private func oeffnen(_ a: Anhang) async {
        guard let api = modell.api, let bytes = try? await api.datei(id: a.blobId) else { return }
        let name = a.name.isEmpty ? a.blobId : a.name.replacingOccurrences(of: "/", with: "_")
        let url = FileManager.default.temporaryDirectory.appending(path: "\(a.blobId.prefix(8))-\(name)")
        do {
            try Bruecke.shared.alsData(b: bytes).write(to: url, options: [.atomic, .completeFileProtection])
            vorschau = url
        } catch {
            vorschau = nil
        }
    }
}

/// Fotoansicht im Vollbild wie bisher: Bedienelemente bleiben sichtbar, Zoomen mit zwei Fingern oder Doppeltipp,
/// „Schließen“ und Teilen oben.
struct Fotoansicht: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    let blobId: String
    var titel = "Foto"
    @State private var bild: UIImage?
    @State private var massstab: CGFloat = 1
    @State private var letzterMassstab: CGFloat = 1
    @State private var versatz: CGSize = .zero
    @State private var letzterVersatz: CGSize = .zero

    var body: some View {
        NavigationStack {
            GeometryReader { g in
                ZStack {
                    Color(.systemBackground)
                    if let bild {
                        Image(uiImage: bild)
                            .resizable()
                            .scaledToFit()
                            .frame(width: g.size.width, height: g.size.height)
                            .scaleEffect(massstab)
                            .offset(versatz)
                            .gesture(
                                MagnifyGesture()
                                    .onChanged { massstab = min(max(letzterMassstab * $0.magnification, 1), 6) }
                                    .onEnded { _ in
                                        letzterMassstab = massstab
                                        if massstab <= 1 { zuruecksetzen() }
                                    }
                                    .simultaneously(with: DragGesture()
                                        .onChanged { v in
                                            guard massstab > 1 else { return }
                                            versatz = CGSize(width: letzterVersatz.width + v.translation.width, height: letzterVersatz.height + v.translation.height)
                                        }
                                        .onEnded { _ in letzterVersatz = versatz })
                            )
                            .onTapGesture(count: 2) {
                                withAnimation(.snappy) {
                                    if massstab > 1 { zuruecksetzen() } else {
                                        massstab = 2.5
                                        letzterMassstab = 2.5
                                    }
                                }
                            }
                    } else {
                        ProgressView()
                    }
                }
            }
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle(titel)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen", systemImage: "xmark") { schliessen() }
                }
                if let bild {
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(item: Image(uiImage: bild), preview: SharePreview(titel, image: Image(uiImage: bild)))
                    }
                }
            }
        }
        .task { bild = await Bildspeicher.laden(modell, blobId) }
    }

    private func zuruecksetzen() {
        massstab = 1
        letzterMassstab = 1
        versatz = .zero
        letzterVersatz = .zero
    }
}

/// Straßenansicht am Ort wie bisher: Apples Umsehen (Look Around), wo es Aufnahmen gibt; sonst ein Straßenbild über
/// den eigenen Server (Panoramax, Mapillary), Antippen zeigt es groß. Ohne beides „Keine Straßenansicht verfügbar“.
struct StrassenbildVorschau: View {
    @Environment(AppModell.self) private var modell
    let ort: GeoPunkt
    @State private var szene: MKLookAroundScene?
    @State private var info: Strassenbild?
    @State private var geladen = false
    @State private var gross = false

    private var schluessel: String { String(format: "%.4f,%.4f", ort.lat, ort.lon) }

    var body: some View {
        Group {
            if let szene {
                LookAroundPreview(initialScene: szene)
                    .frame(height: 180)
                    .clipShape(.rect(cornerRadius: 12))
            } else if let b = info, let url = URL(string: b.vorschau) {
                VStack(alignment: .leading, spacing: 4) {
                    AsyncImage(url: url) { bild in
                        bild.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Rectangle().fill(.fill.tertiary)
                    }
                    .frame(height: 140)
                    .frame(maxWidth: .infinity)
                    .clipShape(.rect(cornerRadius: 12))
                    .onTapGesture { gross = true }
                    Text(Strassenbilder.shared.beschriftung(b: b)).font(.caption).foregroundStyle(.secondary)
                }
                .fullScreenCover(isPresented: $gross) {
                    ZStack(alignment: .bottom) {
                        Color.black.ignoresSafeArea()
                        AsyncImage(url: URL(string: b.bild)) { bild in
                            bild.resizable().aspectRatio(contentMode: .fit)
                        } placeholder: { ProgressView().tint(.white) }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        HStack {
                            Text(Strassenbilder.shared.beschriftung(b: b)).font(.caption).foregroundStyle(.white)
                            Spacer()
                            if let link = URL(string: b.link) { Link("Quelle öffnen", destination: link).font(.caption.weight(.semibold)) }
                        }
                        .padding()
                    }
                    .onTapGesture { gross = false }
                }
            } else if geladen {
                Label("Keine Straßenansicht verfügbar", systemImage: "binoculars")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .task(id: schluessel) {
            geladen = false
            info = nil
            szene = try? await MKLookAroundSceneRequest(coordinate: CLLocationCoordinate2D(latitude: ort.lat, longitude: ort.lon)).scene
            if szene == nil, let api = modell.api { info = try? await api.strassenbild(p: ort) }
            geladen = true
        }
    }
}

/// Gestrichelte Kachel mit Kamera (wie bisher), z. B. „Hinzufügen“ bei Fotos.
struct Fotoplatzhalter: View {
    var text: String?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.12))
            RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            VStack(spacing: 4) {
                Image(systemName: "camera.fill").font(.title3)
                if let text { Text(text).font(.caption2.weight(.semibold)) }
            }
            .foregroundStyle(.secondary)
        }
    }
}

extension Bildspeicher {
    /// Foto verkleinern und auf den eigenen Server laden; liefert die Blob-ID.
    static func hochladen(_ modell: AppModell, _ daten: Data) async throws -> String {
        guard let api = modell.api else { throw Ladefehler.keinServer }
        guard let klein = verkleinern(daten) else { throw Ladefehler.unlesbar }
        return try await api.hochladen(daten: Bruecke.shared.ausData(d: klein), mime: "image/jpeg").id
    }

    enum Ladefehler: LocalizedError {
        case keinServer, unlesbar
        var errorDescription: String? { self == .keinServer ? "Keine Verbindung zum Server." : "Bild konnte nicht geladen werden." }
    }
}

/// Formularzeile für ein einzelnes Foto (wie bisher): Vorschau, Titel und Hinweis; Antippen bietet Aufnehmen,
/// Auswählen, Ersetzen oder Entfernen in einem Auswahlblatt an.
struct Fotofeld: View {
    @Environment(AppModell.self) private var modell
    let titel: String
    @Binding var blobId: String?
    @State private var auswahl: PhotosPickerItem?
    @State private var optionen = false
    /// Was nach dem Schließen des Auswahlblatts geöffnet wird: "kamera" oder "mediathek".
    @State private var danach: String?
    @State private var mediathek = false
    @State private var kamera = false
    @State private var laedt = false
    @State private var fehler: String?

    var body: some View {
        Button { optionen = true } label: {
            HStack(spacing: 14) {
                Group {
                    if let blobId { ServerBild(blobId: blobId) } else { Fotoplatzhalter() }
                }
                .frame(width: 64, height: 64)
                .clipShape(.rect(cornerRadius: 12))
                .overlay { if laedt { ProgressView() } }
                VStack(alignment: .leading, spacing: 4) {
                    Text(titel).foregroundStyle(Color.primary)
                    Text(blobId == nil ? "Tippen, um ein Foto hinzuzufügen" : "Tippen zum Ersetzen oder Entfernen")
                        .font(.caption).foregroundStyle(Color.secondary)
                    if let fehler { Text(fehler).font(.caption).foregroundStyle(Color.red) }
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(laedt)
        .accessibilityLabel(titel)
        .accessibilityHint(blobId == nil ? "Foto hinzufügen" : "Foto ersetzen oder entfernen")
        .sheet(isPresented: $optionen, onDismiss: {
            if danach == "kamera" { kamera = true } else if danach == "mediathek" { mediathek = true }
            danach = nil
        }) {
            Auswahlblatt(titel: titel, aktionen: aktionen) { a in
                if a.id == "entfernen" { blobId = nil } else { danach = a.id }
            }
        }
        .photosPicker(isPresented: $mediathek, selection: $auswahl, matching: .images)
        .onChange(of: auswahl) { _, neu in
            guard let neu else { return }
            Task {
                if let daten = try? await neu.loadTransferable(type: Data.self) { await laden(daten) } else { fehler = "Bild konnte nicht geladen werden." }
                auswahl = nil
            }
        }
        .fullScreenCover(isPresented: $kamera) {
            Kameraaufnahme { bild in
                kamera = false
                if let daten = bild?.jpegData(compressionQuality: 0.9) { Task { await laden(daten) } }
            }
            .ignoresSafeArea()
        }
    }

    private var aktionen: [Auswahlaktion] {
        var a: [Auswahlaktion] = []
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            a.append(Auswahlaktion(id: "kamera", titel: blobId == nil ? "Foto aufnehmen" : "Neues Foto aufnehmen", symbol: "camera"))
        }
        a.append(Auswahlaktion(id: "mediathek", titel: blobId == nil ? "Aus Mediathek wählen" : "Durch Foto aus Mediathek ersetzen", symbol: "photo.on.rectangle"))
        if blobId != nil { a.append(Auswahlaktion(id: "entfernen", titel: "Foto entfernen", symbol: "trash", rolle: .destructive)) }
        return a
    }

    private func laden(_ daten: Data) async {
        laedt = true
        defer { laedt = false }
        do {
            blobId = try await Bildspeicher.hochladen(modell, daten)
            fehler = nil
        } catch {
            fehler = error.localizedDescription
        }
    }
}

struct Auswahlaktion: Identifiable {
    let id: String
    let titel: String
    let symbol: String
    var rolle: ButtonRole? = nil
}

/// Auswahlblatt statt Sprechblase (wie bisher), z. B. für Foto aufnehmen oder auswählen.
struct Auswahlblatt: View {
    let titel: String
    let aktionen: [Auswahlaktion]
    let waehlen: (Auswahlaktion) -> Void
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        NavigationStack {
            List {
                ForEach(aktionen) { a in
                    Button(role: a.rolle) {
                        waehlen(a)
                        schliessen()
                    } label: {
                        Label(a.titel, systemImage: a.symbol).font(.body.weight(.medium)).frame(minHeight: 36)
                    }
                    .tint(a.rolle == .destructive ? Color.red : Color.primary)
                }
            }
            .navigationTitle(titel)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Aufnahme über die Systemkamera.
struct Kameraaufnahme: UIViewControllerRepresentable {
    let fertig: (UIImage?) -> Void

    func makeCoordinator() -> Koordinator { Koordinator(fertig: fertig) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Koordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let fertig: (UIImage?) -> Void
        init(fertig: @escaping (UIImage?) -> Void) { self.fertig = fertig }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            fertig(info[.originalImage] as? UIImage)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { fertig(nil) }
    }
}

extension View {
    /// Löschknopf am Textfeld, solange es bearbeitet wird und Text enthält (wie bisher).
    func leerbar(_ text: Binding<String>) -> some View { modifier(LeerbaresFeld(text: text)) }
}

private struct LeerbaresFeld: ViewModifier {
    @Binding var text: String
    @FocusState private var fokus: Bool

    func body(content: Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            content.focused($fokus)
            if fokus, !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary).frame(width: 28, height: 22).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Feld leeren")
            }
        }
    }
}
