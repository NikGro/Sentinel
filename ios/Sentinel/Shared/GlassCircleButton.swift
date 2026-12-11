import SwiftUI

/// Der eine runde Glasknopf der App (Karte, Kopfzeilen, Chat-Eingabe, Kurzübersicht, Pillen-Plus). Drei Größen:
/// `.regular` (44 Punkte, Einheitsgröße wie SOS, Kompass und Suchleiste), `.card` (Kopf von Karten und
/// Kurzübersicht, ebenfalls 44 Punkte wie das Symbol links daneben) und `.small` (32 Punkte, neben Pillen).
/// `prominent`: blau gefüllt für die Hauptaktion. Siehe docs/BEDIENKONZEPT.md.
struct GlassCircleButton: View {
    enum Size {
        case regular, small
        /// Kopf der Kurzübersicht und der Karten: Einheitsgröße (44 Punkte) wie das runde Symbol links im Kopf.
        case card

        var side: CGFloat {
            switch self {
            case .regular: Theme.roundButton
            case .card: Theme.roundButton
            case .small: 32
            }
        }
        var font: Font {
            switch self {
            case .regular: .system(size: 17, weight: .semibold)
            case .card: .system(size: 17, weight: .bold)
            case .small: .subheadline.weight(.bold)
            }
        }
    }

    let title: String
    let symbol: String
    var tint: Color = .primary
    var prominent = false
    var size: Size = .regular
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(size.font)
                .foregroundStyle(prominent ? Color.white : tint)
                .glassCircleFrame(size)
        }
        .buttonStyle(.plain)
        .glassCircle(prominent: prominent)
        .accessibilityLabel(title)
    }
}

/// Karte: derselbe Knopf unter dem bisherigen Namen.
typealias MapRoundButton = GlassCircleButton

extension View {
    /// Fläche des runden Glasknopfs (für eigene Inhalte, z. B. das A-Symbol oder ein Menü-Etikett).
    func glassCircleFrame(_ size: GlassCircleButton.Size = .regular) -> some View {
        frame(width: size.side, height: size.side).contentShape(.circle)
    }

    /// Glas des runden Knopfs.
    func glassCircle(prominent: Bool = false) -> some View {
        glassEffect(prominent ? .regular.tint(Theme.accent).interactive() : .regular.interactive(), in: .circle)
    }
}
