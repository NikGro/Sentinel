import MapKit
import SwiftUI

/// Fläche der Abdeckung, als Polygon für die Karte (einmal angelegt, solange sich die Fläche nicht ändert).
struct CoverageShape: Identifiable {
    let id: String
    let level: Int
    let polygon: MKPolygon

    init(_ piece: CoveragePiece) {
        id = piece.id
        level = piece.level
        let holes = piece.holes.map { ring in
            let coordinates = ring.map(\.coordinate)
            return MKPolygon(coordinates: coordinates, count: coordinates.count)
        }
        let outer = piece.outer.map(\.coordinate)
        polygon = MKPolygon(coordinates: outer, count: outer.count, interiorPolygons: holes)
    }
}

/// Standortspur nach Häufigkeit: eingesehener Bereich (30 m breit) als Flächen in vier Stufen, mit klaren Rändern.
/// Liegt über den Straßen, aber unter den Straßennamen, damit die Karte lesbar bleibt.
struct CoverageBandLayer: MapContent {
    let shapes: [CoverageShape]

    static let opacity = 0.5

    /// Farbe je Stufe: Blau einmal, Grün zweimal, Gelb dreimal, Rot viermal und öfter.
    static func color(level: Int) -> Color {
        let hues = [0.6, 0.36, 0.13, 0.0]
        return Color(hue: hues[min(max(level, 1), 4) - 1], saturation: 0.9, brightness: 0.95)
    }

    var body: some MapContent {
        ForEach(shapes) { shape in
            MapPolygon(shape.polygon)
                .foregroundStyle(Self.color(level: shape.level).opacity(Self.opacity))
                .mapOverlayLevel(level: .aboveRoads)
        }
    }
}
