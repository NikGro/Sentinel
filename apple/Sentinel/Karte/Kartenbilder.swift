import SentinelKern
import UIKit

/// Erzeugt die Bilder, die der gemeinsame Kartenstil anfordert (`grund-#RRGGBB`, `schild-#RRGGBB`, `sym-<schlüssel>`,
/// `zeichen-a`, `ich-*`), mit SF Symbols. Maße wie in der bisherigen App: Symbol 28 pt mit Hof, Zeichen 13 pt.
enum Kartenbilder {
    static func bild(_ name: String) -> UIImage? {
        if name.hasPrefix("grund-") { return grund(farbe(String(name.dropFirst(6)))) }
        if name.hasPrefix("schild-") { return schild(farbe(String(name.dropFirst(7)))) }
        if name.hasPrefix("etikett-") { return etikett(farbe(String(name.dropFirst(8)))) }
        if name.hasPrefix("ort-") {
            // Orte der Grundkarte: „ort-<symbol>-#RRGGBB“, farbiger Kreis mit weißem Zeichen (wie die bisherige Karte).
            let teile = name.dropFirst(4).components(separatedBy: "-#")
            guard let symbol = Symbol.entries.first(where: { $0.schluessel == teile[0] }) else { return nil }
            return ort(symbol.sf, farbe(teile.count > 1 ? teile[1] : "8E8E93"))
        }
        if let t = Fahrzeugbild.shared.zerlegen(name: name) { return fahrzeug(t) }
        if name == "sym-a" { return grossesA() }
        if name.hasPrefix("sym-") {
            guard let symbol = Symbol.entries.first(where: { $0.bildname == name }) else { return nil }
            return zeichen(symbol.sf, groesse: 13, gewicht: .bold)
        }
        switch name {
        case "zeichen-a": return buchstabeA()
        case "ich-punkt": return ichPunkt()
        case "ich-pfeil": return ichPfeil()
        case "ich-fahrzeug": return ichFahrzeug()
        default: return nil
        }
    }

    private static func farbe(_ hex: String) -> UIColor {
        var wert: UInt64 = 0
        let text = hex.replacingOccurrences(of: "#", with: "")
        guard text.count == 6, Scanner(string: text).scanHexInt64(&wert) else { return UIColor(red: 1, green: 0.62, blue: 0.04, alpha: 1) }
        return UIColor(red: CGFloat((wert >> 16) & 0xFF) / 255, green: CGFloat((wert >> 8) & 0xFF) / 255, blue: CGFloat(wert & 0xFF) / 255, alpha: 1)
    }

    /// Wie in der bisherigen App: abgerundetes Quadrat (28 pt) in der Gruppenfarbe mit weißem Rand und Schatten,
    /// dahinter ein heller Hof (40 pt) in derselben Farbe. Bildgröße bleibt 44 pt, damit Textversatz und Tippfläche passen.
    private static func grund(_ f: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 44, height: 44)).image { k in
            f.withAlphaComponent(0.18).setFill()
            UIBezierPath(roundedRect: CGRect(x: 2, y: 2, width: 40, height: 40), cornerRadius: 9).fill()
            let r = CGRect(x: 8, y: 8, width: 28, height: 28)
            k.cgContext.setShadow(offset: CGSize(width: 0, height: 1), blur: 3, color: UIColor.black.withAlphaComponent(0.3).cgColor)
            f.setFill()
            UIBezierPath(roundedRect: r, cornerRadius: 7).fill()
            k.cgContext.setShadow(offset: .zero, blur: 0, color: nil)
            UIColor.white.setStroke()
            let rand = UIBezierPath(roundedRect: r, cornerRadius: 7)
            rand.lineWidth = 2.5
            rand.stroke()
        }
    }

    private static func ort(_ sf: String, _ f: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 22, height: 22)).image { k in
            let r = CGRect(x: 1, y: 1, width: 20, height: 20)
            k.cgContext.setShadow(offset: CGSize(width: 0, height: 0.5), blur: 1, color: UIColor.black.withAlphaComponent(0.25).cgColor)
            f.setFill()
            UIBezierPath(ovalIn: r).fill()
            k.cgContext.setShadow(offset: .zero, blur: 0, color: nil)
            UIColor.white.setStroke()
            let rand = UIBezierPath(ovalIn: r.insetBy(dx: 0.5, dy: 0.5))
            rand.lineWidth = 1
            rand.stroke()
            if let z = zeichen(sf, groesse: 10, gewicht: .bold) {
                z.draw(at: CGPoint(x: 11 - z.size.width / 2, y: 11 - z.size.height / 2))
            }
        }
    }

    /// Linienschild, in der Mitte dehnbar (wächst mit dem Text der Linie).
    /// ÖPNV-Fahrzeug wie in der bisherigen App. Lagekarte: Kapsel 24 pt in der Linienfarbe mit Fahrzeugsymbol (12 pt)
    /// und Nummer (13 pt, heavy), weißer Rand 2 pt (gestrichelt bei im Takt geschätzten Fahrzeugen), Schatten.
    /// ÖPNV-Karte: Liniennummer im HVV-Stil (S-Bahn rund, sonst fast eckig), wie dort 1,25-fach vergrößert.
    private static func fahrzeug(_ t: Fahrzeugteile) -> UIImage {
        let f = farbe(t.farbe)
        let rand: CGFloat = 5
        if t.stil == .schild {
            let groesse: CGFloat = 9 * 1.25
            let text = NSAttributedString(string: t.nummer, attributes: [
                .font: UIFont.systemFont(ofSize: groesse, weight: .heavy),
                .foregroundColor: t.hell ? UIColor.black : UIColor.white,
            ])
            let ts = text.size()
            let w = max(ts.width + 2 * 4 * 1.25, 18 * 1.25), h = max(ts.height, 14 * 1.25)
            return UIGraphicsImageRenderer(size: CGSize(width: w + 2 * rand, height: h + 2 * rand)).image { k in
                let r = CGRect(x: rand, y: rand, width: w, height: h)
                let form = UIBezierPath(roundedRect: r, cornerRadius: (t.rund ? 7 : 1.5) * 1.25)
                k.cgContext.setShadow(offset: .zero, blur: 3, color: UIColor.black.withAlphaComponent(0.35).cgColor)
                f.setFill()
                form.fill()
                k.cgContext.setShadow(offset: .zero, blur: 0, color: nil)
                text.draw(at: CGPoint(x: r.midX - ts.width / 2, y: r.midY - ts.height / 2))
            }
        }
        let text = NSAttributedString(string: t.nummer, attributes: [
            .font: UIFont.systemFont(ofSize: 13, weight: .heavy),
            .foregroundColor: UIColor.white,
        ])
        let ts = text.size()
        let symbol = UIImage(systemName: t.sf, withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .bold))?
            .withTintColor(.white, renderingMode: .alwaysOriginal)
        let ss = symbol?.size ?? .zero
        let w = 7 + ss.width + (t.nummer.isEmpty ? 0 : 3 + ts.width) + 7
        let h: CGFloat = 24
        return UIGraphicsImageRenderer(size: CGSize(width: w + 2 * rand, height: h + 2 * rand)).image { k in
            let r = CGRect(x: rand, y: rand, width: w, height: h)
            k.cgContext.setShadow(offset: CGSize(width: 0, height: 1), blur: 3, color: UIColor.black.withAlphaComponent(0.35).cgColor)
            f.setFill()
            UIBezierPath(roundedRect: r, cornerRadius: h / 2).fill()
            k.cgContext.setShadow(offset: .zero, blur: 0, color: nil)
            symbol?.draw(at: CGPoint(x: r.minX + 7, y: r.midY - ss.height / 2))
            text.draw(at: CGPoint(x: r.minX + 7 + ss.width + 3, y: r.midY - ts.height / 2))
            let kante = UIBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), cornerRadius: h / 2 - 1)
            kante.lineWidth = 2
            if t.stil == .takt { kante.setLineDash([3, 2], count: 2, phase: 0) }
            UIColor.white.setStroke()
            kante.stroke()
        }
    }

    private static func schild(_ f: UIColor) -> UIImage {
        let bild = UIGraphicsImageRenderer(size: CGSize(width: 30, height: 22)).image { _ in
            let r = CGRect(x: 1, y: 1, width: 28, height: 20)
            UIColor.white.setFill()
            UIBezierPath(roundedRect: r, cornerRadius: 5).fill()
            f.setFill()
            UIBezierPath(roundedRect: r.insetBy(dx: 1.5, dy: 1.5), cornerRadius: 4).fill()
        }
        return bild.resizableImage(withCapInsets: UIEdgeInsets(top: 6, left: 6, bottom: 6, right: 6), resizingMode: .stretch)
    }

    /// Kapsel hinter Namen auf der Karte (wie `.thinMaterial` der bisherigen App): leicht durchscheinend, feiner Rand,
    /// in der Mitte dehnbar.
    private static func etikett(_ f: UIColor) -> UIImage {
        let bild = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 18)).image { _ in
            let r = CGRect(x: 0.5, y: 0.5, width: 23, height: 17)
            f.withAlphaComponent(0.88).setFill()
            UIBezierPath(roundedRect: r, cornerRadius: 8.5).fill()
            UIColor.black.withAlphaComponent(0.12).setStroke()
            let rand = UIBezierPath(roundedRect: r, cornerRadius: 8.5)
            rand.lineWidth = 0.5
            rand.stroke()
        }
        return bild.resizableImage(withCapInsets: UIEdgeInsets(top: 8, left: 9, bottom: 8, right: 9), resizingMode: .stretch)
    }

    static func zeichen(_ sf: String, groesse: CGFloat, gewicht: UIImage.SymbolWeight = .semibold, farbe: UIColor = .white) -> UIImage? {
        let konfig = UIImage.SymbolConfiguration(pointSize: groesse, weight: gewicht)
        return UIImage(systemName: sf, withConfiguration: konfig)?.withTintColor(farbe, renderingMode: .alwaysOriginal)
    }

    /// Großes „A“ auf dem roten Quadrat der A-Position (wie bisher, gerundete schwere Schrift).
    private static func grossesA() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 22, height: 22)).image { _ in
            let basis = UIFont.systemFont(ofSize: 19, weight: .heavy)
            let schrift = basis.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 19) } ?? basis
            let text = NSAttributedString(string: "A", attributes: [.font: schrift, .foregroundColor: UIColor.white])
            let g = text.size()
            text.draw(at: CGPoint(x: 11 - g.width / 2, y: 11 - g.height / 2))
        }
    }

    private static func buchstabeA() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 18, height: 18)).image { _ in
            let r = CGRect(x: 1, y: 1, width: 16, height: 16)
            UIColor.systemRed.setFill()
            UIBezierPath(ovalIn: r).fill()
            UIColor.white.setStroke()
            let rand = UIBezierPath(ovalIn: r)
            rand.lineWidth = 1.5
            rand.stroke()
            let text = NSAttributedString(string: "A", attributes: [.font: UIFont.systemFont(ofSize: 11, weight: .heavy), .foregroundColor: UIColor.white])
            let g = text.size()
            text.draw(at: CGPoint(x: 9 - g.width / 2, y: 9 - g.height / 2))
        }
    }

    /// Eigener Standort wie bisher: blauer Kreis (32 pt) mit weißem Rand und Schatten, darin das Symbol der
    /// Fortbewegung, darunter Name und Straße in einer kleinen Kapsel. Die Kreismitte liegt in der Bildmitte.
    static func ichPunkt(symbol: String = "figure.walk", name: String = "", strasse: String = "") -> UIImage {
        let kreis: CGFloat = 32
        let stil = NSMutableParagraphStyle()
        stil.alignment = .center
        let zeilen = [name, strasse].filter { !$0.isEmpty }.joined(separator: "\n")
        let text = NSAttributedString(string: zeilen, attributes: [.font: UIFont.systemFont(ofSize: 11, weight: .bold),
                                                                  .foregroundColor: UIColor.label, .paragraphStyle: stil])
        let g = zeilen.isEmpty ? .zero : text.boundingRect(with: CGSize(width: 200, height: 100), options: .usesLineFragmentOrigin, context: nil).size
        let kapsel = CGSize(width: ceil(g.width) + 12, height: ceil(g.height) + 4)
        let unten = zeilen.isEmpty ? 3 : kapsel.height + 2
        let breite = max(kreis + 6, kapsel.width + 2)
        let hoehe = (kreis / 2 + unten) * 2
        return UIGraphicsImageRenderer(size: CGSize(width: breite, height: hoehe)).image { k in
            let mitte = CGPoint(x: breite / 2, y: hoehe / 2)
            let r = CGRect(x: mitte.x - kreis / 2, y: mitte.y - kreis / 2, width: kreis, height: kreis)
            k.cgContext.setShadow(offset: CGSize(width: 0, height: 1), blur: 3, color: UIColor.black.withAlphaComponent(0.3).cgColor)
            UIColor.systemBlue.setFill()
            UIBezierPath(ovalIn: r).fill()
            k.cgContext.setShadow(offset: .zero, blur: 0, color: nil)
            UIColor.white.setStroke()
            let rand = UIBezierPath(ovalIn: r.insetBy(dx: 1.5, dy: 1.5))
            rand.lineWidth = 3
            rand.stroke()
            if let z = zeichen(symbol, groesse: 14, gewicht: .bold) {
                z.draw(at: CGPoint(x: mitte.x - z.size.width / 2, y: mitte.y - z.size.height / 2))
            }
            if !zeilen.isEmpty {
                let kr = CGRect(x: mitte.x - kapsel.width / 2, y: r.maxY + 2, width: kapsel.width, height: kapsel.height)
                UIColor.systemBackground.withAlphaComponent(0.85).setFill()
                UIBezierPath(roundedRect: kr, cornerRadius: min(9, kapsel.height / 2)).fill()
                text.draw(with: kr.insetBy(dx: 6, dy: 2), options: .usesLineFragmentOrigin, context: nil)
            }
        }
    }

    private static func ichPfeil() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 48, height: 48)).image { k in
            let p = UIBezierPath()
            p.move(to: CGPoint(x: 24, y: 4))
            p.addLine(to: CGPoint(x: 40, y: 42))
            p.addLine(to: CGPoint(x: 24, y: 32))
            p.addLine(to: CGPoint(x: 8, y: 42))
            p.close()
            k.cgContext.setShadow(offset: CGSize(width: 0, height: 1), blur: 3, color: UIColor.black.withAlphaComponent(0.35).cgColor)
            UIColor.systemBlue.setFill()
            p.fill()
            k.cgContext.setShadow(offset: .zero, blur: 0, color: nil)
            UIColor.white.setStroke()
            p.lineWidth = 2.5
            p.lineJoinStyle = .round
            p.stroke()
        }
    }

    private static func ichFahrzeug() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 36, height: 36)).image { _ in
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(x: 1, y: 1, width: 34, height: 34)).fill()
            UIColor.systemBlue.setFill()
            UIBezierPath(ovalIn: CGRect(x: 3, y: 3, width: 30, height: 30)).fill()
            zeichen("car.fill", groesse: 15)?.draw(in: CGRect(x: 8, y: 9, width: 20, height: 18))
        }
    }
}
