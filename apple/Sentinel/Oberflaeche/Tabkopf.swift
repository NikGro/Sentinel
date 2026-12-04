import SwiftUI

/// Kopf der Tabs wie in der bisherigen App: großer Titel links, die Aktionen (z. B. Plus) rechts auf derselben Höhe als
/// runde Glasknöpfe, darunter auf Wunsch das Suchfeld. Hintergrund deckend, unten ein weicher Verlauf.
struct Tabkopf<Aktionen: View>: View {
    let titel: String
    var suche: Binding<String>?
    var hinweis = "Suchen"
    @ViewBuilder var aktionen: () -> Aktionen

    private static var verlauf: CGFloat { 28 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Text(titel)
                    .font(.largeTitle.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                if Aktionen.self != EmptyView.self {
                    aktionen()
                        .labelStyle(.iconOnly)
                        .font(.system(size: 17, weight: .semibold))
                        .buttonStyle(.plain)
                        .frame(width: 44, height: 44)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
            }
            .frame(minHeight: 44)
            .padding(.top, 12)
            .padding(.bottom, 8)
            if let suche {
                Suchfeld(text: suche, hinweis: hinweis)
                    .padding(.bottom, 8)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
        .background(alignment: .top) {
            VStack(spacing: 0) {
                Color(.systemGroupedBackground)
                LinearGradient(colors: [Color(.systemGroupedBackground), Color(.systemGroupedBackground).opacity(0)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: Self.verlauf)
            }
            .padding(.bottom, -Self.verlauf)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        }
    }
}

extension Tabkopf where Aktionen == EmptyView {
    init(titel: String, suche: Binding<String>? = nil, hinweis: String = "Suchen") {
        self.init(titel: titel, suche: suche, hinweis: hinweis) { EmptyView() }
    }
}

/// Suchfeld der Tabs wie bisher: Lupe, Text, X zum Leeren, grau hinterlegt.
struct Suchfeld: View {
    @Binding var text: String
    var hinweis = "Suchen"

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(hinweis, text: $text)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Suche leeren")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 12))
    }
}

extension View {
    /// Tabkopf statt Navigationsleiste: Leiste ausblenden, Kopf oben einsetzen, erster Eintrag unterhalb des Verlaufs.
    func tabkopf<A: View>(_ kopf: Tabkopf<A>) -> some View {
        self
            .contentMargins(.top, 20, for: .scrollContent)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) { kopf }
    }
}
