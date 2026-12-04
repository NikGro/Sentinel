import SentinelKern
import SwiftUI

/// Mitternacht heute in Millisekunden (für den Zeitraum „Heute“).
func mitternachtMs() -> Int64 { Int64(Calendar.current.startOfDay(for: .now).timeIntervalSince1970 * 1000) }

/// Leiste unten im Verlauf: Titel mit Schließen (in der Leiste, nicht oben), Zeitraum, Zusammenfassung, Zeitregler
/// und „Auf der Karte behalten“. Gleich aufgebaut wie auf Android.
struct VerlaufLeiste: View {
    let v: Verlauf
    let stand: Int
    @Binding var anteil: Double
    let zeitraumWaehlen: (Zeitraum) -> Void
    let behalten: () -> Void
    let schliessen: () -> Void
    var stelle: String?
    @State private var frei = false
    @State private var von = Calendar.current.startOfDay(for: .now)
    @State private var bis = Date.now

    var body: some View {
        let _ = stand
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Verlauf \(v.titel)").font(.headline).lineLimit(1)
                    Text(v.zusammenfassung()).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: schliessen) {
                    Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 32, height: 32)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Verlauf schließen")
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Verlauf.companion.zeitraeume(jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000), mitternachtMs: mitternachtMs()), id: \.titel) { z in
                        Button(z.titel) { zeitraumWaehlen(z) }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .tint(v.zeitraum?.titel == z.titel ? .accentColor : .secondary)
                    }
                    let vorgaben = Verlauf.companion.zeitraeume(jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000), mitternachtMs: mitternachtMs()).map(\.titel)
                    let eigener = v.zeitraum.flatMap { vorgaben.contains($0.titel) ? nil : $0.titel }
                    Button(eigener ?? "Von – bis …") { frei = true }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .tint(eigener != nil ? .accentColor : .secondary)
                }
            }
            if let t = v.zeitBei(anteil: anteil) {
                HStack(spacing: 10) {
                    Text(Date(timeIntervalSince1970: Double(t.int64Value) / 1000).formatted(date: .omitted, time: .shortened))
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                    Slider(value: $anteil, in: 0...1)
                }
                Text(stelle ?? v.werteBei(zeitMs: t.int64Value) ?? "").font(.caption).foregroundStyle(.secondary)
            }
            if !(v.spur?.punkte.isEmpty ?? true) {
                Button("Auf der Karte behalten", action: behalten).buttonStyle(.glass)
            }
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .accessibilityIdentifier("Verlaufleiste")
        .sheet(isPresented: $frei) {
            NavigationStack {
                Form {
                    DatePicker("Von", selection: $von, in: ...Date.now)
                    DatePicker("Bis", selection: $bis, in: ...Date.now)
                }
                .navigationTitle("Zeitraum")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { frei = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Laden") {
                            frei = false
                            zeitraumWaehlen(Verlauf.companion.freierZeitraum(vonMs: Int64(von.timeIntervalSince1970 * 1000), bisMs: Int64(bis.timeIntervalSince1970 * 1000)))
                        }
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }
}

/// „Standortverlauf“ aus dem Plus-Menü: Kraft, Fahrzeug oder Ziel wählen, dessen Verlauf dann unten erscheint.
struct VerlaufWaehlen: View {
    let waehlen: (Verlauf) -> Void
    @Environment(AppModell.self) private var modell
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        let gruppen = Verlauf.companion.auswahl(stand: modell.stand)
        NavigationStack {
            List {
                ForEach(gruppen.indices, id: \.self) { i in
                    Section((gruppen[i].first as String?) ?? "") {
                        let eintraege = (gruppen[i].second as? [Verlauf]) ?? []
                        ForEach(eintraege.indices, id: \.self) { j in
                            let v = eintraege[j]
                            Button { waehlen(v) } label: {
                                Label(v.titel, systemImage: symbol(v.objekt.art))
                            }
                            .foregroundStyle(Color.primary)
                        }
                    }
                }
            }
            .navigationTitle("Standortverlauf")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } } }
        }
    }

    private func symbol(_ art: Objektart) -> String {
        switch art {
        case .kraft: "figure.walk"
        case .fahrzeug: "car.fill"
        default: "person.fill"
        }
    }
}
