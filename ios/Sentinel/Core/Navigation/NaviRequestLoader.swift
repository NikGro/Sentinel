import CoreLocation
import Foundation
import MapKit
@preconcurrency import FerrostarCore

/// Netzwerkschicht des Navigationskerns (nur Ablauf; Auswertung in `OSRMRoute`, Apples Vorgabe in `TrafficGuide`). Sie
/// - meldet das Gerät beim eigenen Server an (Routen kommen von dort, nicht von Dritten),
/// - teilt dem Server mit, ob mit Sonderrechten gefahren wird (er wägt dann ab, ob sich der Regelbruch lohnt),
/// - legt ohne Sonderrechte Apples Weg mit aktueller Verkehrslage als Vorgabe fest: Valhalla kennt keine Staus,
///   Apple schon. Der Server rechnet dann genau diesen Weg und liefert die Abbiegehinweise dazu.
final class NaviRequestLoader: URLRequestLoading, @unchecked Sendable {
    private let token: String
    private let lock = NSLock()
    private var specialRights = false
    private var walking = false
    private var usedSpecialRights = false
    private var ratio: Double = 1
    private var parallel: ParallelHint?
    private var destinationStreet: String?
    private var avoided = false

    init(token: String) {
        self.token = token
    }

    func configure(specialRights: Bool, walking: Bool, parallel: ParallelHint? = nil, destinationStreet: String? = nil) {
        lock.withLock {
            self.specialRights = specialRights
            self.walking = walking
            self.parallel = parallel
            self.destinationStreet = destinationStreet
        }
    }

    /// Hat der Server die Straße des Ziels bei der zuletzt geladenen Route gemieden (Parallel-Modus)?
    var lastRouteAvoidedTargetStreet: Bool { lock.withLock { avoided } }

    /// Wurde die zuletzt geladene Route mit Sonderrechten gerechnet?
    var lastRouteUsedSpecialRights: Bool { lock.withLock { usedSpecialRights } }

    /// Verhältnis der Fahrzeit mit Verkehrslage (Apple) zur Fahrzeit ohne (Valhalla), für eine ehrliche Ankunftszeit.
    var trafficRatio: Double { lock.withLock { ratio } }

    func loadData(with urlRequest: URLRequest) async throws -> (Data, URLResponse) {
        let (specialRights, walking, parallel, street) = lock.withLock { (self.specialRights, self.walking, self.parallel, self.destinationStreet) }
        var request = urlRequest
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 20

        guard let body = request.httpBody, var json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else {
            return try await send(request)
        }
        var sentinel: [String: Any] = ["sonderrechte": specialRights]
        if let parallel {
            sentinel["parallel"] = ["lat": parallel.point.lat, "lon": parallel.point.lon, "kurs": parallel.heading, "meter": parallel.meters]
        }
        json["sentinel"] = sentinel
        if walking { json["costing"] = "pedestrian" }
        // Zieladresse: auf der Straße der Adresse ankommen, nicht auf einer Nachbarstraße, die in Luftlinie näher am
        // Gebäude liegt (Valhalla rastet den Zielort dann auf der Straße mit diesem Namen ein).
        if let street, var locations = json["locations"] as? [[String: Any]], !locations.isEmpty {
            locations[locations.count - 1]["street"] = street
            json["locations"] = locations
        }

        // Immer die direkt gerechnete Route; ohne Sonderrechte mit dem Auto zusätzlich Apples Weg mit Verkehrslage
        // (Staus) als Vorgabe. Beides läuft gleichzeitig.
        var plain = request
        plain.httpBody = try JSONSerialization.data(withJSONObject: json)
        async let direct = send(plain)
        var guide: TrafficGuide?
        // Mit Sonderrechten nicht: Apple fährt nie mit Sonderrechten, die Abweichung sagt dann nichts über Sperrungen;
        // die kennt der Server selbst (TomTom, Autobahn GmbH).
        if !specialRights, !walking, parallel == nil, let locations = json["locations"] as? [[String: Any]], locations.count >= 2 {
            guide = await TrafficGuide.make(from: locations[0], to: locations[locations.count - 1])
        }
        let (data, response) = try await direct
        // Durchfahrtspunkte entlang Apples Weg, zusätzlich dicht dort, wo Apple von der direkten Route abweicht: Eine
        // kurze Umleitung um eine Baustelle läge sonst zwischen zwei weit auseinanderliegenden Punkten und Valhalla
        // führe wieder mitten hindurch.
        let vias = guide?.vias(avoiding: OSRMRoute(data)?.coordinates ?? []) ?? []
        if let guide, !vias.isEmpty, var locations = json["locations"] as? [[String: Any]] {
            locations.insert(contentsOf: vias, at: 1)
            var guidedJSON = json
            guidedJSON["locations"] = locations
            var guided = request
            guided.httpBody = try JSONSerialization.data(withJSONObject: guidedJSON)
            if let result = try? await send(guided), let guidedRoute = OSRMRoute(result.0), let directRoute = OSRMRoute(data),
               guide.accepts(guidedRoute, comparedTo: directRoute, specialRights: specialRights) {
                record(result.1, data: result.0, guide: guide)
                return result
            }
        }
        record(response, data: data, guide: guide)
        return (data, response)
    }

    private func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await URLSession.shared.data(for: request)
    }

    private func record(_ response: URLResponse, data: Data, guide: TrafficGuide?) {
        let http = response as? HTTPURLResponse
        let special = http?.value(forHTTPHeaderField: "x-sentinel-sonderrechte") == "1"
        let avoidedStreet = http?.value(forHTTPHeaderField: "x-sentinel-parallel") == "1"
        var nextRatio = 1.0
        if let guide, let duration = OSRMRoute(data)?.duration, duration > 0 {
            // Nicht unter die Zeit ohne Verkehr gehen und Ausreißer begrenzen.
            nextRatio = min(max(guide.travelTime / duration, 1), 3)
        }
        lock.withLock {
            usedSpecialRights = special
            avoided = avoidedStreet
            ratio = nextRatio
        }
    }

}

/// Parallel-Modus: Position und Fahrtrichtung des Ziels; der Server meidet seine Straße auf `meters` voraus.
struct ParallelHint: Equatable, Sendable {
    var point: GeoPoint
    var heading: Double
    var meters: Double
}

enum AddressStreet {
    /// Straßenname aus einer Anschrift („Musterstraße 3, 22391 Hamburg“ → „Musterstraße“); `nil` ohne Hausnummer
    /// (dann ist es eher ein Ortsname oder eine Firma).
    static func street(of address: String) -> String? {
        let first = address.split(separator: ",").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
        guard let match = first.firstMatch(of: /^(.+?)\s+\d+\s*[a-zA-Z]?(\s*[-\/]\s*\d+\s*[a-zA-Z]?)?$/) else { return nil }
        let street = String(match.1).trimmingCharacters(in: .whitespaces)
        return street.count >= 3 ? street : nil
    }
}
