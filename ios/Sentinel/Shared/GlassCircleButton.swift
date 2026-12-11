import SwiftUI

/// Der eine runde Glasknopf der App (Karte, Kopfzeilen, Chat-Eingabe, Kurzübersicht, Pillen-Plus). Zwei Größen:
/// `.regular` (44 Punkte, überall, wo der Knopf für sich steht) und `.small` (32 Punkte, neben Pillen und in Karten).
/// `prominent`: blau gefüllt für die Hauptaktion. Siehe docs/BEDIENKONZEPT.md.
struct GlassCircleButton: View {
    enum Size {
        case regular, small

        var side: CGFloat { self == .regular ? Theme.roundButton : 32 }
        var font: Font { self == .regular ? .system(size: 17, weight: .semibold) : .subheadline.weight(.bold) }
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
