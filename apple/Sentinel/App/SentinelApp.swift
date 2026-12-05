import LocalAuthentication
import SentinelKern
import SwiftUI

@main
struct SentinelApp: App {
    @State private var modell = AppModell()
    @Environment(\.scenePhase) private var szenenphase

    var body: some Scene {
        WindowGroup {
            Wurzel()
                .environment(modell)
                .environment(\.locale, Locale(identifier: "de_DE"))
                .onChange(of: szenenphase, initial: true) { _, phase in
                    // Standort für die Karte nur, solange die App sichtbar ist; im Dienst läuft er im Hintergrund weiter.
                    if phase == .active, modell.zugang != nil { modell.standort.starten() } else if phase == .background, !modell.stand.imDienst { modell.standort.stoppen() }
                    if phase == .active { modell.szenenwechsel(aktiv: true); modell.standort.vordergrund() } else if phase == .background { modell.szenenwechsel(aktiv: false) }
                }
        }
    }
}

/// Oberste Ansicht: Einrichtung, Verbindungsaufbau, Profil oder die eigentliche App.
struct Wurzel: View {
    @Environment(AppModell.self) private var modell
    @Environment(\.scenePhase) private var szenenphase

    var body: some View {
        Group {
            switch modell.phase {
            case .einrichtung: Einrichtung()
            case .verbinde: Verbinde()
            case .profil: ProfilAnlegen()
            case .bereit:
                if let hinweis = modell.stand.versionsHinweis(appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") {
                    VersionPasstNicht(hinweis: hinweis)
                } else {
                    Hauptansicht()
                }
            }
        }
        .overlay(alignment: .top) {
            if let m = modell.meldung {
                Banner(meldung: m)
                    .padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .id(m.kennung + m.titel)
                    .task(id: m.kennung + m.titel) {
                        // Wie bisher: Hinweis 3,5 s, Wichtiges 6 s, Alarm 12 s.
                        guard let dauer = Meldungen.shared.anzeigedauerMs(m: m) else { return }
                        try? await Task.sleep(for: .milliseconds(dauer.int64Value))
                        if !Task.isCancelled, modell.meldung === m { modell.meldungSchliessen() }
                    }
            }
        }
        .animation(.snappy, value: modell.meldung?.kennung)
        .overlay {
            if modell.gesperrt && modell.phase != .einrichtung { Sperrbildschirm() }
        }
        .overlay {
            // Sichtschutz im App-Umschalter: Schild statt Lage, sobald die App nicht im Vordergrund ist.
            if szenenphase != .active && modell.phase != .einrichtung { Sichtschutz() }
        }
    }
}

/// Sperrbildschirm: verdeckt alle Inhalte, bis mit Face ID bzw. Gerätecode entsperrt ist (wie Android).
struct Sperrbildschirm: View {
    @Environment(AppModell.self) private var modell
    @State private var pruefe = false

    var body: some View {
        Schild(gesperrt: true) { entsperren() }
            .accessibilityIdentifier("Sperre")
            .task { entsperren() }
    }

    private func entsperren() {
        guard !pruefe else { return }
        let kontext = LAContext()
        kontext.localizedCancelTitle = "Abbrechen"
        var fehler: NSError?
        guard kontext.canEvaluatePolicy(.deviceOwnerAuthentication, error: &fehler) else {
            // Ohne eingerichtete Gerätesperre lässt sich nicht prüfen; dann nicht aussperren.
            modell.gesperrt = false
            return
        }
        pruefe = true
        kontext.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "SENTINEL entsperren") { ok, _ in
            Task { @MainActor in
                pruefe = false
                if ok { modell.gesperrt = false }
            }
        }
    }
}

/// Sichtschutz wie bisher: Schild in der Akzentfarbe und „SENTINEL“ (App-Umschalter, Wechsel in den Hintergrund).
struct Sichtschutz: View {
    var body: some View { Schild(gesperrt: false) {} }
}

/// Schild wie bisher; gesperrt zusätzlich „Entsperren“ mit Face ID.
private struct Schild: View {
    let gesperrt: Bool
    let entsperren: () -> Void

    var body: some View {
        ZStack {
            Rectangle().fill(.background).ignoresSafeArea()
            VStack(spacing: 20) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)
                Text("SENTINEL")
                    .font(.title.weight(.bold))
                    .tracking(4)
                if gesperrt {
                    Button("Entsperren", systemImage: "faceid", action: entsperren)
                        .buttonStyle(.glassProminent)
                        .controlSize(.large)
                }
            }
        }
    }
}

/// App und Server passen nicht zusammen (Haupt- oder Nebenversion verschieden): gesperrt bis zur passenden Version.
struct VersionPasstNicht: View {
    @Environment(AppModell.self) private var modell
    let hinweis: String

    var body: some View {
        ContentUnavailableView {
            Label("Version passt nicht", systemImage: "exclamationmark.arrow.triangle.2.circlepath")
        } description: {
            Text(hinweis + "\n\nBis dahin ist die App gesperrt, damit keine Fehler durch unterschiedliche Stände entstehen.")
        } actions: {
            Button("Abmelden", role: .destructive) { modell.abmelden() }
                .buttonStyle(.bordered)
        }
        .accessibilityIdentifier("Version")
    }
}

/// Hinweis oben im Bild wie bisher: volle Farbe der Stufe (grün, gelb, rot) mit Symbol, bei Hinweisen aus einer
/// anderen Instanz „Öffnen“. Antippen oder nach oben Wischen schließt ihn.
private struct Banner: View {
    @Environment(AppModell.self) private var modell
    let meldung: Meldung

    private var gelb: Bool { meldung.dringlichkeit == .wichtig }
    private var farbe: Color {
        switch meldung.dringlichkeit {
        case .hinweis: .green
        case .wichtig: .yellow
        default: .red
        }
    }
    private var symbol: String {
        switch meldung.dringlichkeit {
        case .hinweis: "checkmark.circle.fill"
        case .wichtig: "exclamationmark.triangle.fill"
        default: "exclamationmark.octagon.fill"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.title2.weight(.bold))
            VStack(alignment: .leading, spacing: 2) {
                Text(meldung.titel).font(.headline)
                if !meldung.text.isEmpty {
                    Text(meldung.text).font(.subheadline).lineLimit(3)
                }
            }
            Spacer(minLength: 0)
            if let instanz = Meldungen.shared.instanz(m: meldung) {
                Button("Öffnen") {
                    _ = modell.lage.instanzWechseln(id: instanz)
                    modell.meldungSchliessen()
                }
                .buttonStyle(.borderedProminent)
                .tint(.white)
                .foregroundStyle(.black)
                .font(.subheadline.weight(.semibold))
            }
        }
        .foregroundStyle(gelb ? .black : .white)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(farbe, in: .rect(cornerRadius: 20))
        .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
        .padding(.horizontal, 22)
        .onTapGesture { modell.meldungSchliessen() }
        .gesture(DragGesture(minimumDistance: 10).onEnded { wert in
            if wert.translation.height < -10 { modell.meldungSchliessen() }
        })
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Schließen")
        .accessibilityIdentifier("Banner")
    }
}
