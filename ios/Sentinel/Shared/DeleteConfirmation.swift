import SwiftUI

/// Löschen gemeinsamer Daten immer mit derselben Rückfrage: „„Name“ für alle löschen?“, Abbrechen und Löschen (rot).
/// Gilt für Wischen, Menüs und den Knopf unten im Editor gleichermaßen (siehe docs/BEDIENKONZEPT.md).
struct DeleteConfirmation<Item>: ViewModifier {
    @Binding var item: Item?
    let name: (Item) -> String
    var message: String?
    let delete: (Item) -> Void

    func body(content: Content) -> some View {
        content.alert(
            item.map { "„\(name($0))“ für alle löschen?" } ?? "",
            isPresented: Binding(get: { item != nil }, set: { if !$0 { item = nil } })
        ) {
            Button("Abbrechen", role: .cancel) {}
            Button("Löschen", role: .destructive) {
                if let item { delete(item) }
            }
        } message: {
            Text(message ?? "Das lässt sich nicht rückgängig machen.")
        }
    }
}

extension View {
    func confirmsDeletion<Item>(_ item: Binding<Item?>, name: @escaping (Item) -> String, message: String? = nil, delete: @escaping (Item) -> Void) -> some View {
        modifier(DeleteConfirmation(item: item, name: name, message: message, delete: delete))
    }
}
