import SwiftUI

// Auswahlmodus in Listen wie in Apples Mail: oben eine Kopfzeile mit „Alle auswählen“, Anzahl und Beenden/„…“,
// unten eine schwebende Glasleiste mit den häufigen Aktionen als Symbolknöpfe. Siehe docs/BEDIENKONZEPT.md.

/// Kopfzeile im Auswahlmodus: links „Alle auswählen“ bzw. „Keine auswählen“ als Glaskapsel, in der Mitte die Anzahl
/// mit Unterzeile, rechts eine Glasgruppe mit „x“ (beenden) und „…“ (weitere Aktionen).
struct SelectionHeader<More: View>: View {
    let count: Int
    /// Wo ausgewählt wird, z. B. „Alle Ziele“ oder der Name der Gruppe.
    let subtitle: String
    let allSelected: Bool
    let toggleAll: () -> Void
    let end: () -> Void
    @ViewBuilder var more: () -> More

    var body: some View {
        HStack(spacing: Theme.barSpacing) {
            Button(allSelected ? "Keine auswählen" : "Alle auswählen", action: toggleAll)
                .font(.body.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .frame(height: Theme.roundButton)
                .glassEffect(.regular.interactive(), in: .capsule)
            Spacer(minLength: 4)
            VStack(spacing: 1) {
                Text("\(count) ausgewählt")
                    .font(.headline)
                    .monospacedDigit()
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 4)
            // „x“ und „…“ in einer gemeinsamen Glaskapsel.
            HStack(spacing: 0) {
                Button(action: end) {
                    Image(systemName: "xmark")
                        .font(GlassCircleButton.Size.regular.font)
                        .glassCircleFrame()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Auswahl beenden")
                if More.self != EmptyView.self {
                    Menu(content: more) {
                        Image(systemName: "ellipsis")
                            .font(GlassCircleButton.Size.regular.font)
                            .glassCircleFrame()
                    }
                    .tint(.primary)
                    .accessibilityLabel("Weitere Aktionen")
                }
            }
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(alignment: .top) {
            Color(.systemGroupedBackground)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
    }
}

/// Schwebende Glasleiste unten im Auswahlmodus mit den häufigen Aktionen als Symbolknöpfe (z. B. Gruppe, Karte,
/// Löschen). Seltenes gehört in das „…“ der Kopfzeile.
struct SelectionActionBar<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(spacing: 0) {
            ForEach(subviews: content()) { action in
                action
                    .labelStyle(.iconOnly)
                    .font(.system(size: 19, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .contentShape(.rect)
            }
        }
        .padding(.horizontal, 8)
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.horizontal, 40)
        .padding(.bottom, 8)
    }
}
