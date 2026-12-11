import Observation
import SwiftUI
import UIKit
import UserNotifications

/// Hinweise in drei Stufen: grün (Information), gelb (wichtig), rot (kritisch).
/// Jede Stufe vibriert anders, rot kräftig und mehrfach. Ist die App im Hintergrund, kommt der Hinweis als
/// iOS-Mitteilung; rote Hinweise durchbrechen dabei auch den Fokus-Modus, soweit iOS das erlaubt.
@MainActor
@Observable
final class AlertCenter {
    enum Level: Int, Comparable {
        case info, warning, critical

        static func < (lhs: Level, rhs: Level) -> Bool { lhs.rawValue < rhs.rawValue }

        var color: Color {
            switch self {
            case .info: .green
            case .warning: .yellow
            case .critical: .red
            }
        }

        var symbol: String {
            switch self {
            case .info: "checkmark.circle.fill"
            case .warning: "exclamationmark.triangle.fill"
            case .critical: "exclamationmark.octagon.fill"
            }
        }
    }

    struct Alert: Identifiable, Equatable {
        let id = UUID()
        let level: Level
        let title: String
        let message: String
        /// Hinweis aus einer anderen Instanz: Antippen öffnet sie.
        var instanceId: String?
    }

    private(set) var current: Alert?
    /// Solange ein Chatraum offen ist, keine Hinweise zu neuen Nachrichten.
    var chatIsVisible = false

    @ObservationIgnored private var queue: [Alert] = []
    @ObservationIgnored private var dismissTask: Task<Void, Never>?
    private let delegate = NotificationDelegate()
    /// Öffnet eine Instanz (aus dem Banner oder der iOS-Mitteilung).
    @ObservationIgnored var openInstance: (String) -> Void = { _ in } {
        didSet { delegate.onOpen = { [weak self] id in Task { @MainActor in self?.openInstance(id) } } }
    }

    init() {
        UNUserNotificationCenter.current().delegate = delegate
        let open = UNNotificationAction(identifier: NotificationDelegate.openAction, title: "Instanz öffnen", options: [.foreground])
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: NotificationDelegate.instanceCategory, actions: [open], intentIdentifiers: []),
        ])
    }

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func post(_ level: Level, _ title: String, _ message: String = "", instance: String? = nil) {
        let alert = Alert(level: level, title: title, message: message, instanceId: instance)
        vibrate(level)
        if UIApplication.shared.applicationState != .active { notify(alert) }
        // Kritisches verdrängt Weniger-Wichtiges sofort.
        if let current, current.level > level {
            queue.append(alert)
            return
        }
        show(alert)
    }

    func dismiss() {
        dismissTask?.cancel()
        withAnimation(.snappy) { current = nil }
        if !queue.isEmpty {
            let next = queue.removeFirst()
            Task {
                try? await Task.sleep(for: .milliseconds(250))
                show(next)
            }
        }
    }

    private func show(_ alert: Alert) {
        dismissTask?.cancel()
        withAnimation(.snappy) { current = alert }
        let seconds: Double = switch alert.level {
        case .info: 3.5
        case .warning: 6
        case .critical: 12
        }
        dismissTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled, current?.id == alert.id { dismiss() }
        }
    }

    private func vibrate(_ level: Level) {
        switch level {
        case .info:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .critical:
            // Prägnant: dreimal kräftig, dann das Fehlersignal.
            let heavy = UIImpactFeedbackGenerator(style: .heavy)
            heavy.prepare()
            Task {
                for _ in 0..<3 {
                    heavy.impactOccurred(intensity: 1)
                    try? await Task.sleep(for: .milliseconds(180))
                }
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
        }
    }

    /// Notruf: zusätzlich zwei Erinnerungen nach 30 und 60 Sekunden als „Dringend“, auch wenn die App inzwischen
    /// ruht (iOS stellt sie selbst zu). Mit dem Ende des Notrufs fallen sie weg (`cancelSOSReminders`).
    /// Ein kritischer Hinweis, der auch den Stummschalter durchbricht, braucht eine Berechtigung von Apple.
    func scheduleSOSReminders(for memberId: String, title: String, message: String) {
        for (index, delay) in [30.0, 60.0].enumerated() {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = message
            content.sound = .defaultCritical
            content.interruptionLevel = .timeSensitive
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "sos-\(memberId)-\(index)", content: content, trigger: trigger))
        }
    }

    func cancelSOSReminders(for memberId: String) {
        let ids = (0..<2).map { "sos-\(memberId)-\($0)" }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    /// Wer die App öffnet, sieht den Notruf ohnehin: ausstehende Erinnerungen entfallen.
    func cancelAllSOSReminders() {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            center.removePendingNotificationRequests(withIdentifiers: requests.map(\.identifier).filter { $0.hasPrefix("sos-") })
        }
    }

    private func notify(_ alert: Alert) {
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.message
        content.sound = alert.level == .critical ? .defaultCritical : .default
        content.interruptionLevel = alert.level == .critical ? .timeSensitive : (alert.level == .warning ? .active : .passive)
        if let instance = alert.instanceId {
            content.userInfo = ["instanz": instance]
            content.categoryIdentifier = NotificationDelegate.instanceCategory
        }
        let request = UNNotificationRequest(identifier: alert.id.uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

/// Antippen einer Mitteilung aus einer anderen Instanz öffnet diese.
private final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let instanceCategory = "instanz"
    static let openAction = "instanz.oeffnen"
    var onOpen: (String) -> Void = { _ in }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        if let id = response.notification.request.content.userInfo["instanz"] as? String,
           response.actionIdentifier == Self.openAction || response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            onOpen(id)
        }
        completionHandler()
    }

    /// Im Vordergrund zeigt die App selbst einen Hinweis; keine doppelte iOS-Mitteilung.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([])
    }
}

/// Hinweis oben im Bild, in der Farbe seiner Stufe. Antippen oder nach oben wischen schließt ihn.
struct AlertBanner: View {
    let alert: AlertCenter.Alert
    let dismiss: () -> Void
    var open: (String) -> Void = { _ in }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: alert.level.symbol)
                .font(.title2.weight(.bold))
                .foregroundStyle(alert.level == .warning ? .black : .white)
            VStack(alignment: .leading, spacing: 2) {
                Text(alert.title)
                    .font(.headline)
                if !alert.message.isEmpty {
                    Text(alert.message)
                        .font(.subheadline)
                        .lineLimit(3)
                }
            }
            .foregroundStyle(alert.level == .warning ? .black : .white)
            Spacer(minLength: 0)
            if let instance = alert.instanceId {
                Button("Öffnen") {
                    open(instance)
                    dismiss()
                }
                // bedienkonzept: ausnahme (weißer Knopf auf farbigem Hinweisbanner)
                .buttonStyle(.borderedProminent)
                .tint(.white)
                .foregroundStyle(.black)
                .font(.subheadline.weight(.semibold))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alert.level.color, in: .rect(cornerRadius: 20))
        .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
        .padding(.horizontal, Theme.barInset)
        .onTapGesture(perform: dismiss)
        .gesture(DragGesture(minimumDistance: 10).onEnded { value in
            if value.translation.height < -10 { dismiss() }
        })
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Schließen")
    }
}
