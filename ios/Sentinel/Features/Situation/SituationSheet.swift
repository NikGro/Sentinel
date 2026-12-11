import SwiftUI

/// Lageübersicht: Einsatzinformationen, Funkkanal, A-Position und Erreichbarkeit der Kräfte.
struct SituationSheet: View {
    @Environment(LageStore.self) private var lage
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var showsChannelEditor = false
    @State private var showsNotesEditor = false

    var body: some View {
        NavigationStack {
            List {
                Section("Einsatz") {
                    LabeledContent {
                        Text(lage.currentInstance?.data.name ?? "–")
                    } label: {
                        Label("Lage", systemImage: "map")
                    }
                    Button { showsChannelEditor = true } label: {
                        LabeledContent {
                            Text(lage.operation.funkkanal ?? "nicht gesetzt")
                                .monospacedDigit()
                        } label: {
                            Label("Funkkanal", systemImage: "antenna.radiowaves.left.and.right")
                        }
                    }
                    .tint(.primary)
                    if !lage.operation.hinweise.isEmpty {
                        Text(lage.operation.hinweise)
                            .font(.callout)
                    }
                }

                Section("A-Position") {
                    if let holder = lage.aHolder, let a = lage.operation.a {
                        LabeledContent(lage.label(of: holder.data)) {
                            Text("seit \(Format.time(Date(timeIntervalSince1970: a.seit / 1000)))")
                        }
                        if holder.data.fortbewegung == .oepnv, let line = holder.data.oepnv {
                            Label("\(line.linie) Richtung \(line.richtung)", systemImage: "tram.fill")
                            ForEach(Array(lage.operation.ueberschlagen.naechste.enumerated()), id: \.offset) { index, stop in
                                HStack {
                                    Text("\(index + 1).")
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                    Text(stop.name)
                                    Spacer()
                                    let assigned = lage.operation.ueberschlagen.zuweisungen.filter { $0.value == stop }.compactMap { lage.members[$0.key]?.data.spitzname }
                                    if !assigned.isEmpty {
                                        Text(assigned.joined(separator: ", "))
                                            .font(.caption)
                                            .foregroundStyle(.green)
                                    }
                                }
                            }
                        }
                    } else {
                        Text("Niemand hält die A-Position.")
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Kräfte") {
                    // bedienkonzept: ausnahme (Anzeige der Kräfte, keine Auswahl)
                    ForEach(lage.sortedMembers) { member in
                        HStack(spacing: 12) {
                            Avatar(blobId: member.data.fotoBlob, fallbackText: member.data.spitzname, size: 36, tint: lage.isOnline(member.id) && member.data.aktiv ? .green : .gray)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(member.data.spitzname)
                                    .font(.body.weight(.semibold))
                                Text(member.data.aktiv ? lage.mobilityDescription(of: member.data) : "Ruhemodus")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let url = PhoneNumber.callURL(member.data.telefon), member.id != lage.selfId {
                                Button("Anrufen", systemImage: "phone.fill") { openURL(url) }
                                    .labelStyle(.iconOnly)
                                    .buttonStyle(.bordered)
                                    .buttonBorderShape(.circle)
                                    .tint(.green)
                                    .accessibilityLabel("\(member.data.spitzname) anrufen")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Lageübersicht")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Wie die übrigen Ansichten: links schließen, rechts bearbeiten (Titel und Hinweise).
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen", systemImage: "xmark", role: .close) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Bearbeiten", systemImage: "pencil") { showsNotesEditor = true }
                }
            }
            .sheet(isPresented: $showsChannelEditor) {
                ChannelEditor(current: lage.operation.funkkanal)
                    .presentationDetents([.height(260)])
            }
            .sheet(isPresented: $showsNotesEditor) {
                SituationNotesEditor(title: lage.operation.titel, notes: lage.operation.hinweise)
            }
        }
    }
}

/// Funkkanal setzen: 1 bis 5 Ziffern.
struct ChannelEditor: View {
    let current: String?

    @Environment(LageStore.self) private var lage
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Kanal", text: $text)
                        .keyboardType(.numberPad)
                        .font(.title2.monospacedDigit())
                        .focused($focused)
                        .onChange(of: text) { _, value in
                            text = String(value.filter(\.isNumber).prefix(5))
                        }
                } footer: {
                    Text("1 bis 5 Ziffern. Gilt für alle und wird in jeder Ansicht angezeigt.")
                }
            }
            .navigationTitle("Funkkanal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", systemImage: "xmark", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Setzen", systemImage: "checkmark", role: .confirm) {
                        lage.setChannel(text.isEmpty ? nil : text)
                        dismiss()
                    }
                    .disabled(!text.isEmpty && !RadioChannel.isValid(text))
                }
            }
            .onAppear {
                text = current ?? ""
                focused = true
            }
        }
    }
}

private struct SituationNotesEditor: View {
    @State var title: String
    @State var notes: String

    @Environment(LageStore.self) private var lage
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Einsatzhinweise") {
                    TextField("Auftrag, Treffpunkt, Eigensicherung …", text: $notes, axis: .vertical)
                        .lineLimit(5...14)
                        .clearable($notes)
                }
            }
            .navigationTitle("Einsatzinformationen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", systemImage: "xmark", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern", systemImage: "checkmark", role: .confirm) {
                        lage.setSituation(title: String(title.prefix(80)), notes: String(notes.prefix(4000)))
                        dismiss()
                    }
                }
            }
        }
    }
}
