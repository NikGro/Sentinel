import MapKit
import PhotosUI
import SentinelKern
import SwiftUI
import UIKit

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

/// Fotos und Dateien eines Ziels: Vorschaubilder, Antippen zeigt das Bild groß, das Menü bietet Titelfoto und
/// Entfernen. Änderungen wirken sofort (`aendern` erhält eine Änderung am jeweils aktuellen Stand).
struct AnhaengeAbschnitt: View {
    let ziel: Ziel
    let aendern: (@escaping (Ziel) -> Ziel) -> Void
    /// Nur ansehen (Zielansicht): ohne Hinzufügen und Entfernen.
    var nurAnsehen = false

    var body: some View {
        AnhangListe(
            anhaenge: ziel.anhaenge, titelfoto: Anhaenge.shared.titelfoto(z: ziel), nurAnsehen: nurAnsehen,
            hinzufuegen: { a in aendern { Anhaenge.shared.hinzufuegen(z: $0, a: a) } },
            entfernen: { id in aendern { Anhaenge.shared.entfernen(z: $0, blobId: id) } },
            alsTitelfoto: { id in aendern { Anhaenge.shared.alsTitelfoto(z: $0, blobId: id) } }
        )
    }
}

/// Fotos und Dateien als reine Liste (Ziele und Markierungen): Raster mit gestrichelter Kachel „Hinzufügen“,
/// Dateien darunter. Ohne `alsTitelfoto` gibt es kein Titelfoto.
struct AnhangListe: View {
    @Environment(AppModell.self) private var modell
    let anhaenge: [Anhang]
    var titelfoto: String? = nil
    var nurAnsehen = false
    let hinzufuegen: (Anhang) -> Void
    let entfernen: (String) -> Void
    var alsTitelfoto: ((String) -> Void)? = nil
    @State private var auswahl: PhotosPickerItem?
    @State private var laedt = false
    @State private var fehler: String?
    @State private var gross: GrossesBild?

    struct GrossesBild: Identifiable { let id: String }

    var body: some View {
        let bilder = Anhaenge.shared.bilderIn(liste: anhaenge)
        if !bilder.isEmpty || !nurAnsehen {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                ForEach(bilder, id: \.blobId) { a in
                    ServerBild(blobId: a.blobId)
                        .frame(height: 88)
                        .clipShape(.rect(cornerRadius: 12))
                        .overlay(alignment: .topTrailing) {
                            if titelfoto == a.blobId { Image(systemName: "star.fill").foregroundStyle(.yellow).padding(5).shadow(radius: 2) }
                        }
                        .onTapGesture { gross = GrossesBild(id: a.blobId) }
                        .contextMenu(menuItems: { if !nurAnsehen {
                            if let alsTitelfoto { Button("Als Titelfoto", systemImage: "star") { alsTitelfoto(a.blobId) } }
                            Button("Entfernen", systemImage: "trash", role: .destructive) { entfernen(a.blobId) }
                        } })
                }
                if !nurAnsehen {
                    PhotosPicker(selection: $auswahl, matching: .images) {
                        Fotoplatzhalter(text: laedt ? nil : "Hinzufügen")
                            .overlay { if laedt { ProgressView() } }
                            .frame(height: 84)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .disabled(laedt)
                    .accessibilityLabel("Foto hinzufügen")
                }
            }
            .padding(.vertical, 4)
            .onChange(of: auswahl) { _, neu in
                guard let neu else { return }
                Task { await hochladen(neu) }
            }
            .fullScreenCover(item: $gross) { g in
                ZStack {
                    Color.black.ignoresSafeArea()
                    ServerBild(blobId: g.id, fuellen: false)
                }
                .onTapGesture { gross = nil }
            }
        }
        ForEach(Anhaenge.shared.dateienIn(liste: anhaenge), id: \.blobId) { a in
            HStack {
                Label(a.name.isEmpty ? "Datei" : a.name, systemImage: "doc")
                Spacer()
                Text(Anhaenge.shared.groesseText(bytes: a.groesse)).foregroundStyle(.secondary)
            }
            .swipeActions { if !nurAnsehen { Button("Entfernen", role: .destructive) { entfernen(a.blobId) } } }
        }
        if let fehler { Text(fehler).foregroundStyle(.red) }
    }

    private func hochladen(_ item: PhotosPickerItem) async {
        laedt = true
        fehler = nil
        defer { laedt = false; auswahl = nil }
        guard let api = modell.api else { return }
        do {
            guard let roh = try await item.loadTransferable(type: Data.self), let klein = Bildspeicher.verkleinern(roh) else {
                fehler = "Foto konnte nicht gelesen werden."
                return
            }
            let d = try await api.hochladen(daten: Bruecke.shared.ausData(d: klein), mime: "image/jpeg")
            hinzufuegen(Anhaenge.shared.aus(d: d, name: "Foto.jpg"))
        } catch {
            fehler = "Hochladen fehlgeschlagen."
        }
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
