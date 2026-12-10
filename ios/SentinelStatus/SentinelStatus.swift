import ActivityKit
import SwiftUI
import WidgetKit

// Widget-Erweiterung: nur die Live-Aktivität „Sentinel teilt deinen Standort“ für Dynamic Island und Sperrbildschirm.

@main
struct SentinelStatusBundle: WidgetBundle {
    var body: some Widget {
        SharingLiveActivity()
    }
}

struct SharingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SharingAttributes.self) { context in
            // Sperrbildschirm und Mitteilungen: Kopf mit Instanz, darunter Funkkanal, A und Online-Zahl,
            // rechts „Sitzung verlassen“.
            // Der Knopf steht neben beiden Zeilen und ist dadurch vertikal mittig.
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        SentinelLogo(size: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(headline(context.state))
                                .font(.headline)
                                .lineLimit(1)
                            Text(context.state.detail)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    OperationLine(state: context.state)
                }
                Spacer(minLength: 0)
                LeaveButton()
            }
            .padding(16)
            .activityBackgroundTint(Color.black.opacity(0.55))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    SentinelLogo(size: 18)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(headline(context.state))
                            .font(.headline)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text(context.state.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(alignment: .center) {
                        OperationLine(state: context.state)
                        Spacer(minLength: 8)
                        LeaveButton()
                    }
                }
            } compactLeading: {
                // Zugeklappt: links das SENTINEL-Schild in Rot, rechts „SENTINEL“ (bei Pause ein durchgestrichener Standort).
                SentinelLogo(size: 14)
                    .padding(.leading, 2)
            } compactTrailing: {
                if context.state.isPaused {
                    Image(systemName: "location.slash.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.orange)
                        .padding(.trailing, 2)
                } else {
                    Text("SENTINEL")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(.red)
                        .padding(.trailing, 2)
                }
            } minimal: {
                // Losgelöste kleine Blase (wenn noch etwas anderes läuft): das SENTINEL-Schild in Rot.
                SentinelLogo(size: 14)
            }
            .keylineTint(.red)
        }
    }

    private func headline(_ state: SharingAttributes.ContentState) -> String {
        state.isPaused ? "Standort pausiert" : "SENTINEL teilt deinen Standort"
    }
}

/// Einsatzangaben in einer Zeile: Funkkanal, A-Position mit Fortbewegung, verbundene Kräfte.
private struct OperationLine: View {
    let state: SharingAttributes.ContentState

    var body: some View {
        HStack(spacing: 14) {
            Label(state.funkkanal ?? "–", systemImage: "antenna.radiowaves.left.and.right")
            if let a = state.aName {
                HStack(spacing: 4) {
                    Text("A").fontWeight(.heavy).foregroundStyle(.red)
                    Text(a).lineLimit(1)
                    if let symbol = state.aSymbol {
                        Image(systemName: symbol).foregroundStyle(.red)
                    }
                }
            }
            if let online = state.online {
                Label("\(online)", systemImage: "person.2.fill")
            }
        }
        .font(.caption.weight(.semibold).monospacedDigit())
        .foregroundStyle(.white.opacity(0.9))
        .labelStyle(CompactLabelStyle())
    }
}

private struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title
        }
    }
}

/// „Sitzung verlassen“: verlässt die geöffnete Instanz, ohne die App zu öffnen.
private struct LeaveButton: View {
    var body: some View {
        Button(intent: LeaveSessionIntent()) {
            Label("Verlassen", systemImage: "rectangle.portrait.and.arrow.right")
                .font(.caption.weight(.semibold))
        }
        .buttonStyle(.bordered)
        .tint(.red)
        .accessibilityLabel("Sitzung verlassen")
    }
}

/// SENTINEL-Logo (das Schild des App-Symbols) in Rot.
private struct SentinelLogo: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "shield.lefthalf.filled")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(.red)
            .accessibilityLabel("SENTINEL")
    }
}
