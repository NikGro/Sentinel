import SentinelKern
import SwiftUI

/// Mitternacht heute in Millisekunden (für den Zeitraum „Heute“).
func mitternachtMs() -> Int64 { Int64(Calendar.current.startOfDay(for: .now).timeIntervalSince1970 * 1000) }

/// Angetippte Stelle einer Spur im Standortverlauf.
struct Verlaufspunkt: Equatable {
    let titel: String
    let stelle: Spurstelle
}

/// „Standortverlauf“ wie bisher als Fenster von unten (Karte bleibt bedienbar): Kopf mit Uhr-Symbol, „1 Spur · Letzte
/// 6 Stunden“, blauem Plus „Auf die Karte legen“ und Schließen; darunter angetippter Punkt, gewählte Spuren als
/// Kapseln mit Plus-Menü, Von und Bis mit Schnellwahl und die Legende der Quellen.
struct VerlaufFenster: View {
    let fenster: Verlaufsfenster
    /// Zählt bei jeder Änderung hoch (das Fenster selbst ist nicht beobachtbar).
    let stand: Int
    let punkt: Verlaufspunkt?
    @Binding var sucht: Bool
    let suchergebnis: (Suchergebnis) -> Void
    let geaendert: () -> Void
    let punktSchliessen: () -> Void
    let aufKarteLegen: () -> Void
    let schliessen: () -> Void

    @Environment(AppModell.self) private var modell

    var body: some View {
        let _ = stand
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let punkt { VerlaufPunktKarte(punkt: punkt, schliessen: punktSchliessen) }
                spurenZeile
                zeitraumZeilen
                if let h = fenster.hinweis {
                    Text(h).font(.footnote).foregroundStyle(.secondary)
                } else if !fenster.quellen.isEmpty {
                    legende
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
        }
        .contentMargins(.top, 6, for: .scrollContent)
        .safeAreaInset(edge: .top, spacing: 0) {
            Kurzkopf(symbol: "clock.arrow.circlepath", farbe: .accentColor, titel: Verlaufsfenster.companion.TITEL, untertitel: fenster.untertitel,
                     hinfuehren: nil, bearbeiten: nil, schliessen: schliessen,
                     plus: aufKarteLegen, plusTitel: "Auf die Karte legen", plusAktiv: !fenster.leer)
        }
        .sheet(isPresented: $sucht) {
            Suche(waehlen: suchergebnis).presentationDetents([.fraction(0.94)])
        }
    }

    private var spurenZeile: some View {
        VStack(alignment: .leading, spacing: 8) {
            if fenster.laedt { ProgressView().controlSize(.small) }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(fenster.verlaeufe.enumerated()), id: \.offset) { i, v in
                        HStack(spacing: 4) {
                            Text(v.titel).lineLimit(1)
                            Button {
                                fenster.entfernen(index: Int32(i))
                                geaendert()
                            } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(v.titel) ausblenden")
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .glassEffect(.regular, in: .capsule)
                    }
                    // Spuren kommen über das Plus dazu, direkt neben den gewählten.
                    plusMenue
                    if fenster.verlaeufe.isEmpty {
                        Text("Spuren mit + hinzufügen").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var plusMenue: some View {
        let gruppen = Verlauf.companion.auswahl(stand: modell.stand)
        return Menu {
            ForEach(gruppen.indices, id: \.self) { i in
                Section((gruppen[i].first as String?) ?? "") {
                    let eintraege = (gruppen[i].second as? [Verlauf]) ?? []
                    ForEach(eintraege.indices, id: \.self) { j in
                        Button(eintraege[j].titel) {
                            if fenster.hinzufuegen(v: eintraege[j]) { geaendert() }
                        }
                    }
                }
            }
        } label: {
            Kartensymbol(symbol: "plus")
        }
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("Weitere Spur anzeigen")
    }

    /// Von und Bis immer sichtbar; die Vorgaben füllen nur beide Felder, eigene Eingaben machen einen festen Zeitraum.
    private var zeitraumZeilen: some View {
        let von = Date(timeIntervalSince1970: Double(fenster.zeitraum.vonMs) / 1000)
        let bis = Date(timeIntervalSince1970: Double(fenster.zeitraum.bisMs) / 1000)
        return VStack(spacing: 4) {
            HStack {
                Text("Von").foregroundStyle(.secondary)
                Spacer(minLength: 8)
                datumUndZeit("Von", Binding(get: { von }, set: { neu in
                    // Nur echte Eingaben (volle Minuten), sonst wird eine Vorgabe sofort zum eigenen Zeitraum.
                    guard abs(neu.timeIntervalSince(von)) >= 30 else { return }
                    fenster.eigenerZeitraum(vonMs: Int64(neu.timeIntervalSince1970 * 1000), bisMs: fenster.zeitraum.bisMs)
                    geaendert()
                }))
                Menu {
                    ForEach(Verlauf.companion.zeitraeume(jetztMs: Int64(Date.now.timeIntervalSince1970 * 1000), mitternachtMs: mitternachtMs()), id: \.titel) { z in
                        Button(z.titel) {
                            fenster.vorgabe(z: z)
                            geaendert()
                        }
                    }
                } label: {
                    Kartensymbol(symbol: "clock.arrow.circlepath")
                }
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Schnellwahl Zeitraum")
            }
            HStack {
                Text("Bis").foregroundStyle(.secondary)
                Spacer(minLength: 8)
                datumUndZeit("Bis", Binding(get: { bis }, set: { neu in
                    guard abs(neu.timeIntervalSince(bis)) >= 30 else { return }
                    fenster.eigenerZeitraum(vonMs: fenster.zeitraum.vonMs, bisMs: Int64(min(neu, .now).timeIntervalSince1970 * 1000))
                    geaendert()
                }))
                // Platzhalter in Breite des Schnellwahl-Knopfs, damit beide Felder bündig stehen.
                Color.clear.frame(width: 36, height: 1)
            }
        }
        .font(.subheadline)
    }

    /// Datum und Uhrzeit als zwei getrennte Felder (das Datumsfeld schließt nach der Wahl eines Tags).
    private func datumUndZeit(_ titel: String, _ wert: Binding<Date>) -> some View {
        HStack(spacing: 4) {
            DatePicker(titel, selection: wert, in: ...Date.now, displayedComponents: .date)
            DatePicker(titel, selection: wert, in: ...Date.now, displayedComponents: .hourAndMinute)
        }
        .labelsHidden()
    }

    private var legende: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(fenster.quellen, id: \.schluessel) { q in
                    HStack(spacing: 4) {
                        Capsule().fill(Color(hex: q.farbe)).frame(width: 14, height: 4)
                        Text(q.titel)
                    }
                }
                HStack(spacing: 4) {
                    // Gestrichelte Linie wie auf der Karte.
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: 2))
                        p.addLine(to: CGPoint(x: 14, y: 2))
                    }
                    .stroke(.gray, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [1, 4]))
                    .frame(width: 14, height: 4)
                    Text("Keine Daten")
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }
}

/// Runder Symbolknopf in Kartengröße (36 Punkte) wie bisher.
struct Kartensymbol: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.primary)
            .frame(width: 36, height: 36)
            .contentShape(.circle)
    }
}

/// Werte am angetippten Spurpunkt: Titel der Spur, Schließen, darunter Zeit, Tempo, Quelle, Standzeit.
struct VerlaufPunktKarte: View {
    let punkt: Verlaufspunkt
    let schliessen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: punkt.stelle.quelle.symbol).foregroundStyle(Color(hex: punkt.stelle.quelle.farbe))
                Text(punkt.titel).font(.headline).lineLimit(1)
                Spacer()
                Button(action: schliessen) { Kartensymbol(symbol: "xmark") }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .accessibilityLabel("Punkt schließen")
            }
            // Wie bisher: Zeit, Geschwindigkeit, Quelle und ggf. Standzeit als Zeilen.
            ForEach(punkt.stelle.zeilen, id: \.titel) { z in
                HStack(alignment: .firstTextBaseline) {
                    Text(z.titel).foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Text(z.wert).multilineTextAlignment(.trailing)
                }
                .font(.subheadline)
            }
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}
