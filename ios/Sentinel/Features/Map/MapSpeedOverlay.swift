import CoreLocation
import SwiftUI

/// Tempo und Tempolimit unten links auf der Karte. Eigene Ansicht, weil sie bei jedem GPS-Punkt neu gezeichnet wird:
/// So hängt nur dieses kleine Stück am Standort, nicht der ganze Kartenbildschirm (Performance, verlorene Tipps).
struct MapSpeedOverlay: View {
    /// Angeheftet am eigenen Standort (Tempo zeigen).
    let followsMe: Bool
    let bottomPadding: CGFloat

    @Environment(AppModel.self) private var model
    @Environment(LocationService.self) private var location
    @Environment(RouteFollower.self) private var route
    /// Tempolimit der Straße am eigenen Standort (OpenStreetMap), auch ohne Navigation.
    @State private var roadSpeedLimit: Int?

    var body: some View {
        HStack(spacing: Theme.barSpacing) {
            if followsMe || route.isActive, let speed = location.current?.speed, speed >= 0 {
                SpeedBadge(metersPerSecond: speed)
            }
            if let limit = route.speedLimit ?? roadSpeedLimit {
                SpeedLimitSign(kmh: limit)
            }
        }
        .padding(.leading, Theme.barInset)
        .padding(.bottom, bottomPadding)
        .task(id: speedLimitCell) {
            // Je etwa 100 m neu nachfragen; der Server speichert zwischen.
            guard !route.isActive, let point = location.current.map({ GeoPoint($0.coordinate) }), let client = model.client else { return }
            if let limit = try? await client.speedLimit(at: point) { roadSpeedLimit = limit } else if !Task.isCancelled { roadSpeedLimit = nil }
        }
    }

    /// Rasterzelle (~100 m) des eigenen Standorts; ein Wechsel fragt das Tempolimit neu ab.
    private var speedLimitCell: String {
        guard let c = location.current?.coordinate else { return "" }
        return "\((c.latitude * 1000).rounded()),\((c.longitude * 600).rounded())"
    }
}

/// Hängt eigene GPS-Punkte sofort an die eigene, dauerhaft gelegte Standortspur (wächst fortlaufend hinter einem, nicht
/// erst beim nächsten Laden). Unsichtbar; eigene Ansicht aus demselben Grund wie `MapSpeedOverlay`.
struct OwnTrailFeeder: View {
    let storedTracks: StoredTracks
    /// Liegt eine eigene, mitlaufende Spur auf der Karte?
    let hasOwnTrack: Bool

    @Environment(LageStore.self) private var lage
    @Environment(LocationService.self) private var location

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: location.current?.timestamp) {
                guard hasOwnTrack, let me = lage.me, let current = location.current else { return }
                storedTracks.liveSubjectKey = SpurSubject(art: .member, id: me.id).key
                storedTracks.appendLive(current)
            }
    }
}
