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
    @Environment(AppModell.self) private var modell
    let ziel: Ziel
    let aendern: (@escaping (Ziel) -> Ziel) -> Void
    /// Nur ansehen (Zielansicht): ohne Hinzufügen und Entfernen.
    var nurAnsehen = false
    @State private var auswahl: PhotosPickerItem?
    @State private var laedt = false
    @State private var fehler: String?
    @State private var gross: GrossesBild?

    struct GrossesBild: Identifiable { let id: String }

    var body: some View {
        let bilder = Anhaenge.shared.bilder(z: ziel)
        let titel = Anhaenge.shared.titelfoto(z: ziel)
        // Wie bisher: Vorschaubilder und die gestrichelte Kachel „Hinzufügen“ im selben Raster.
        if !bilder.isEmpty || !nurAnsehen {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                ForEach(bilder, id: \.blobId) { a in
                    ServerBild(blobId: a.blobId)
                        .frame(height: 88)
                        .clipShape(.rect(cornerRadius: 12))
                        .overlay(alignment: .topTrailing) {
                            if titel == a.blobId { Image(systemName: "star.fill").foregroundStyle(.yellow).padding(5).shadow(radius: 2) }
                        }
                        .onTapGesture { gross = GrossesBild(id: a.blobId) }
                        .contextMenu(menuItems: { if !nurAnsehen {
                            Button("Als Titelfoto", systemImage: "star") { aendern { Anhaenge.shared.alsTitelfoto(z: $0, blobId: a.blobId) } }
                            Button("Entfernen", systemImage: "trash", role: .destructive) { aendern { Anhaenge.shared.entfernen(z: $0, blobId: a.blobId) } }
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
        ForEach(Anhaenge.shared.dateien(z: ziel), id: \.blobId) { a in
            HStack {
                Label(a.name.isEmpty ? "Datei" : a.name, systemImage: "doc")
                Spacer()
                Text(Anhaenge.shared.groesseText(bytes: a.groesse)).foregroundStyle(.secondary)
            }
            .swipeActions { if !nurAnsehen { Button("Entfernen", role: .destructive) { aendern { Anhaenge.shared.entfernen(z: $0, blobId: a.blobId) } } } }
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
            let a = Anhaenge.shared.aus(d: d, name: "Foto.jpg")
            aendern { Anhaenge.shared.hinzufuegen(z: $0, a: a) }
        } catch {
            fehler = "Hochladen fehlgeschlagen."
        }
    }
}

/// Straßenbild am Ort (Panoramax, Mapillary über den eigenen Server): Vorschau, Antippen zeigt es groß mit Quelle und
/// Urheber. Ohne Bild in der Nähe erscheint nichts (gleich wie Android).
struct StrassenbildVorschau: View {
    @Environment(AppModell.self) private var modell
    let ort: GeoPunkt
    @State private var info: Strassenbild?
    @State private var gross = false

    private var schluessel: String { String(format: "%.4f,%.4f", ort.lat, ort.lon) }

    var body: some View {
        Group {
            if let b = info, let url = URL(string: b.vorschau) {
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
            }
        }
        .task(id: schluessel) {
            guard let api = modell.api else { return }
            info = try? await api.strassenbild(p: ort)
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
