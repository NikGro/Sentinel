import CoreLocation
import Observation
import SwiftUI
import UIKit

/// Zusammenbau der App: hält alle Dienste und verbindet sie miteinander.
@MainActor
@Observable
final class AppModel {
    let settings = LocalSettings()
    let lage = LageStore()
    let location = LocationService()
    let locationContext = LocationContext()
    let photos = PhotoStore()
    let fahndung = FahndungStore()
    let route = RouteFollower()
    let search = SearchService()
    let audio = AudioRecorder()
    let lock = AppLock()
    let alerts = AlertCenter()

    private(set) var credentials: Credentials?
    /// HTTP-Zugriff mit der Anmeldung dieses Geräts; `nil`, solange nicht angemeldet.
    private(set) var client: APIClient?

    enum Phase {
        case onboarding
        case connecting
        case profile
        case main
    }

    var phase: Phase {
        guard credentials != nil else { return .onboarding }
        guard lage.hasSnapshot else { return .connecting }
        return lage.me == nil ? .profile : .main
    }

    init() {
        credentials = Credentials.load()
        location.onPosition = { [weak self] position in
            guard let self else { return }
            if let current = self.location.current { self.locationContext.update(with: current) }
            self.adviseMobility(position)
            // Im Ruhemodus und bei still pausiertem Standort verlässt die Position das Gerät nicht.
            guard self.lage.me?.data.aktiv != false, !self.locationPaused else { return }
            self.lage.sendPosition(position)
        }
        locationContext.crossingProvider = { [weak self] street, near in
            guard let client = self?.client, let result = try? await client.crossingStreets(street, near: near) else { return nil }
            return result.strassen.map { (name: $0.name, points: $0.punkte) }
        }
        leadPlanner.crossings = locationContext.crossingProvider
        locationContext.streetProvider = { [weak self] point, course in
            guard let client = self?.client else { return nil }
            return try? await client.street(at: point, course: course)
        }
        route.destinationStreet = { [weak self] target in
            guard let self else { return nil }
            switch target {
            case .target(let id):
                guard let data = self.lage.targets[id]?.data, data.art == .objekt else { return nil }
                return AddressStreet.street(of: data.anschrift)
            case .point(_, let title):
                return AddressStreet.street(of: title)
            case .object(let id):
                return self.lage.mapObjects[id].flatMap { AddressStreet.street(of: $0.data.titel) }
            default:
                return nil
            }
        }
        route.parallelHint = { [weak self] target in
            guard let self, case .parallel(let base) = target else { return nil }
            return self.leadPlanner.parallelHint(for: base, to: self.resolve(target)?.point)
        }
        location.activityState = { [weak self] in
            self?.liveStatus ?? .init(detail: "Live an das Einsatzteam")
        }
        SessionActions.leave = { [weak self] in self?.leaveCurrentSession() }
        followDuty()
        lage.onEvent = { [weak self] event in self?.handle(event) }
        alerts.openInstance = { [weak self] id in self?.openInstance(id) }
        lage.onMemberPosition = { [weak self] memberId, position in
            guard let self, self.settings.showsCoverage else { return }
            self.fahndung.appendLive(memberId: memberId, position: position)
        }
        #if DEBUG
        if DemoData.isRequested {
            credentials = DemoData.credentials
            lage.loadDemo(DemoData.snapshot(now: .now))
            // Echter Standortdienst auch im Rundgang (Kamera-Nachführung, Straßenschild): startet wie sonst über
            // `updateSharing`, sobald die erste Ansicht steht, nicht schon hier beim App-Start.
            return
        }
        #endif
        if credentials != nil { activate() }
    }

    /// Meldet dieses Gerät mit dem Zugangscode am Server an.
    func enroll(server: String, code: String) async throws {
        guard let url = APIClient.normalizedServerURL(server) else { throw APIError.invalidServer }
        let enrollment = try await APIClient(baseURL: url, token: nil).enroll(code: code, deviceName: UIDevice.current.name)
        let credentials = Credentials(serverURL: url, deviceId: enrollment.deviceId, token: enrollment.token)
        credentials.save()
        self.credentials = credentials
        activate()
    }

    /// Entfernt Anmeldung und alle Einsatzdaten von diesem Gerät.
    func signOut() {
        // Beim Server abmelden (Gerät sperren, eigenes Profil entfernen); ohne Verbindung trotzdem lokal abmelden.
        if let client { Task { try? await client.signOutDevice() } }
        route.stop()
        location.stop()
        fahndung.stopReach()
        fahndung.clearCoverage()
        fahndung.client = nil
        route.disconnect()
        photos.reset()
        lage.disconnect()
        client = nil
        Credentials.clear()
        credentials = nil
    }

    private func activate() {
        guard let credentials else { return }
        let client = APIClient(baseURL: credentials.serverURL, token: credentials.token)
        self.client = client
        photos.client = client
        fahndung.client = client
        route.configure(serverURL: credentials.serverURL, token: credentials.token)
        alerts.requestPermission()
        lage.connect(credentials: credentials) { [weak self] in self?.signOut() }
        // Der Standort wird erst geteilt, wenn man im Dienst ist (siehe `updateSharing`).
    }

    /// Standort nur im Dienst teilen (in einer Instanz bzw. einem Sonderbereich); außer Dienst stoppen samt
    /// Live-Aktivität. Wird bei jeder Änderung des Dienststatus aufgerufen.
    func updateSharing(onDuty: Bool) {
        guard credentials != nil else { return }
        locationContext.setCompass(active: onDuty)
        if onDuty {
            location.start()
        } else {
            location.stop()
            // Außer Dienst endet auch die Pause: Beim nächsten Dienst wird wieder geteilt.
            settings.pausesLocation = false
        }
    }

    // MARK: Ein- und Aussteigen vorschlagen

    private var mobilityAdvisor = MobilityAdvisor()
    /// Offener Vorschlag „Eingestiegen?“ bzw. „Ausgestiegen?“; die Karte fragt nach.
    var mobilitySuggestion: MobilityAdvisor.Suggestion?

    private func adviseMobility(_ position: Position) {
        guard let me = lage.me?.data, me.aktiv else {
            mobilitySuggestion = nil
            return
        }
        let sample = MobilityAdvisor.Sample(date: position.date, point: GeoPoint(lat: position.lat, lon: position.lon), speed: position.spd)
        if let suggestion = mobilityAdvisor.add(sample, mobility: me.fortbewegung) {
            mobilitySuggestion = suggestion
            alerts.post(.info, suggestion == .board ? "Eingestiegen?" : "Ausgestiegen?",
                        suggestion == .board ? "Sie sind seit einigen Minuten schnell unterwegs." : "Sie sind seit einigen Minuten zu Fuß unterwegs.")
        } else if let open = mobilitySuggestion,
                  !mobilityAdvisor.stillHolds(open, mobility: me.fortbewegung, now: position.date) {
            // Anlass entfallen, bevor geantwortet wurde: Frage schließt von allein.
            mobilitySuggestion = nil
        }
    }

    // MARK: Standort pausieren

    /// Standort gerade still pausiert. Mit der A oder bei eigenem Notruf wird trotzdem geteilt: Dann folgen andere
    /// dem eigenen Standort, und eine veraltete Position wäre gefährlich.
    var locationPaused: Bool {
        settings.pausesLocation && !holdsA && !hasOwnSOS
    }

    var holdsA: Bool { lage.selfId != nil && lage.operation.a?.memberId == lage.selfId }
    var hasOwnSOS: Bool { lage.selfId != nil && lage.operation.sos?.memberId == lage.selfId }

    /// Inhalt der Live-Aktivität: Instanz, Funkkanal, A, verbundene Kräfte und ob der Standort pausiert ist.
    var liveStatus: SharingAttributes.ContentState {
        let online = lage.activeMembers.filter { lage.isOnline($0.id) }.count
        let holder = lage.aHolder
        return SharingAttributes.ContentState(
            detail: lage.currentInstance?.data.name ?? "Im Dienst",
            online: online,
            funkkanal: lage.operation.funkkanal,
            aName: holder.map { lage.label(of: $0.data) } ?? "frei",
            aSymbol: holder?.data.fortbewegung.symbolName,
            paused: locationPaused
        )
    }

    /// „Sitzung verlassen“ aus der Live-Aktivität: aus einem Sonderbereich zurück, sonst die geöffnete Instanz
    /// verlassen (der Server wechselt in eine verbleibende Instanz oder schaltet außer Dienst).
    func leaveCurrentSession() {
        if route.isActive { stopNavigation() }
        if editsPermanentLayer || lage.isPackageArea {
            leaveSpecialArea()
        } else {
            lage.leaveInstance(lage.instanz)
            showsHome = true
            // Sofort aufhören, nicht erst nach der Antwort des Servers.
            updateSharing(onDuty: false)
        }
    }

    // MARK: Lebenszyklus

    /// Im Dienst: in einer Instanz bzw. einem Sonderbereich (wie `RootView.insideInstance`).
    var isOnDuty: Bool {
        // Ohne eigenes Profil (Profil anlegen, Instanz verlassen und noch kein Stand) gilt man als außer Dienst.
        credentials != nil && ((lage.me?.data.aktiv ?? false) || editsPermanentLayer || lage.isPackageArea)
    }

    @ObservationIgnored private var sharedOnDuty: Bool?

    /// Teilt den Standort genau dann, wenn man im Dienst ist. Läuft im App-Modell statt in einer Ansicht: Ansichten
    /// werden im Hintergrund nicht aktualisiert, so lief der Standort nach „Verlassen“ in der Live-Aktivität weiter.
    private func followDuty() {
        let onDuty = withObservationTracking { isOnDuty } onChange: { [weak self] in
            Task { @MainActor in self?.followDuty() }
        }
        guard onDuty != sharedOnDuty else { return }
        sharedOnDuty = onDuty
        updateSharing(onDuty: onDuty)
    }

    func didEnterBackground() {
        if settings.appLockEnabled, credentials != nil { lock.lock() }
        locationContext.setCompass(active: false)
        // Außer Dienst darf im Hintergrund nichts mehr den Standort abfragen (sonst startet iOS die App nach dem
        // Hochwischen wieder): Abfrage, Hintergrund-Sitzung und Live-Aktivität sicher beenden.
        if lage.hasSnapshot, !isOnDuty { location.stop() }
    }

    func didBecomeActive() async {
        locationContext.setCompass(active: isOnDuty)
        alerts.cancelAllSOSReminders()
        await lock.unlock()
    }

    // MARK: Hinweise

    /// Hinweise und Vibration zu Änderungen der Lage; beim Notruf eines anderen sofort mit Sonderrechten hinführen.
    private func handle(_ event: LageEvent) {
        func name(_ id: String) -> String { lage.members[id]?.data.spitzname ?? "Unbekannt" }
        switch event {
        case .aTaken(let id, let mine):
            if mine {
                alerts.post(.info, "Sie haben die A")
            } else {
                alerts.post(.warning, "A übernommen", "\(name(id)) hat die A-Position.")
            }
        case .aReleased(let previous):
            if previous == lage.selfId {
                alerts.post(.info, "A abgegeben")
            } else {
                alerts.post(.warning, "A ist frei", "\(name(previous)) hat die A-Position abgegeben.")
            }
        case .sosStarted(let id, let mine):
            if mine {
                alerts.post(.critical, "Notruf ausgelöst", "Alle Kräfte werden mit Sonderrechten zu Ihnen geführt.")
            } else {
                alerts.post(.critical, "SOS: \(name(id))", "Navigation mit Sonderrechten wurde gestartet.")
                if UIApplication.shared.applicationState != .active {
                    alerts.scheduleSOSReminders(for: id, title: "SOS: \(name(id))", message: "Notruf läuft noch.")
                }
                navigate(to: .member(id))
                route.specialRights = true
            }
        case .sosEnded(let id):
            alerts.cancelSOSReminders(for: id)
            alerts.post(.info, "Notruf beendet", id == lage.selfId ? "Ihr Notruf ist beendet." : "Notruf von \(name(id)) ist beendet.")
        case .message(let message):
            guard Features.chat, !alerts.chatIsVisible else { return }
            let room = lage.rooms[message.data.roomId]?.data.name
            let text = message.data.text.isEmpty ? (message.data.anhang.map { $0.art == .audio ? "Sprachnachricht" : ($0.art == .bild ? "Foto" : "Datei") } ?? "") : message.data.text
            alerts.post(.info, "\(name(message.updatedBy))\(room.map { " in \($0)" } ?? "")", text)
        case .instanceNotice(let notice):
            if notice.art == "sos" {
                alerts.post(.critical, "SOS in \(notice.name)", "\(notice.spitzname) hat einen Notruf ausgelöst.", instance: notice.instanz)
            } else {
                alerts.post(.warning, "A in \(notice.name)", "\(notice.spitzname) hat die A-Position.", instance: notice.instanz)
            }
        case .geofence(let alarm):
            let area = alarm.titel.isEmpty ? "den Bereich" : "„\(alarm.titel)“"
            alerts.post(.critical, "Geofence: \(alarm.zielName)", "\(alarm.zielName) hat \(area) \(alarm.art == "betreten" ? "betreten" : "verlassen").")
        }
    }

    // MARK: Instanzen

    /// Bereich der App: normale Instanz oder Bearbeitung der dauerhaften Orte (reduzierte Werkzeuge).
    private(set) var editsPermanentLayer = false
    /// Wird hochgezählt, wenn die Karte in den Vordergrund soll (nach einem Wechsel der Instanz).
    private(set) var mapRequest = 0
    /// Einsatz, in den man nach dem Vorbereiten eines Pakets zurückkehrt.
    private(set) var returnInstance: String?

    /// Wechselt in eine Instanz; eine laufende Navigation gehört zur alten Lage und endet.
    /// Hauptmenü statt der Instanz zeigen (Instanzen wechseln, verlassen, Pakete). Außer Dienst ist es immer zu sehen.
    var showsHome = false

    func openInstance(_ id: String) {
        showsHome = false
        editsPermanentLayer = false
        settings.permanentLayerUnlocked = false
        mapRequest += 1
        // Außer Dienst auch die zuletzt geöffnete Instanz neu betreten (der Server schaltet dabei in den Dienst).
        guard id != lage.instanz || lage.me?.data.aktiv == false else { return }
        if lage.instances[id]?.data.isPackage == true, !lage.isPackageArea { returnInstance = lage.instanz }
        if route.isActive { stopNavigation() }
        lage.switchInstance(id)
    }

    func showMap() {
        showsHome = false
        mapRequest += 1
    }

    /// Ein Objekt auf der Karte zeigen (z. B. „Auf der Karte zeigen“ in der Zielansicht): Die Karte öffnet dessen
    /// Kurzübersicht und fliegt hin.
    var mapFocusRequest: MapSelection?

    func showOnMap(_ selection: MapSelection) {
        mapFocusRequest = selection
        showMap()
    }

    // MARK: Verlauf

    /// Spuren, die gerade auf der Karte gezeigt werden (Verlaufsmodus).
    var historySubjects: [SpurSubject] = [] {
        didSet { if !historySubjects.isEmpty { historyOpen = true } }
    }
    /// Verlaufsmodus offen, auch wenn noch keine Spur gewählt ist (Spuren kommen über das Plus dazu).
    var historyOpen = false

    func closeHistory() {
        historySubjects = []
        historyOpen = false
    }

    /// Spur auf der Karte zeigen und zur Karte wechseln.
    /// Zeitraum, den die Karte beim nächsten Öffnen des Verlaufs übernimmt (z. B. aus einem Standortverlauf-Objekt).
    var historyIntervalRequest: ClosedRange<Date>?

    /// Gespeicherten Standortverlauf im Verlaufsmodus öffnen: dieselben Spuren im selben Zeitraum.
    func openHistory(of object: MapObject) {
        guard let interval = object.historyInterval else { return }
        historySubjects = object.historySubjects
        historyIntervalRequest = interval
        if route.isActive { stopNavigation() }
        showsHome = false
        mapRequest += 1
    }

    func showHistory(_ subject: SpurSubject) {
        if !historySubjects.contains(subject) { historySubjects.append(subject) }
        if route.isActive { stopNavigation() }
        mapRequest += 1
    }

    /// Anzeigename einer Spur.
    func title(of subject: SpurSubject) -> String {
        switch subject.art {
        case .member: lage.members[subject.id].map { lage.label(of: $0.data) } ?? "Fahnder"
        case .target: lage.targets[subject.id]?.data.displayName ?? "Ziel"
        case .vehicle: lage.vehicles[subject.id]?.data.funkrufname ?? "Fahrzeug"
        case .tracker: lage.trackers[subject.id]?.data.name ?? "Tracker"
        }
    }

    /// Ein neues Paket öffnet der Server gleich; danach geht es in den bisherigen Einsatz zurück.
    func prepareNewPackage() {
        editPermanentLayer(false)
        if !lage.isPackageArea { returnInstance = lage.instanz }
        if route.isActive { stopNavigation() }
    }

    /// Verlässt den Sonderbereich (dauerhafte Orte oder Paket) zurück ins Hauptmenü, wo man ihn geöffnet hat. Beim
    /// Paket wird im Hintergrund wieder die vorherige Instanz aktiv, damit man nicht im Paket „im Dienst“ bleibt.
    func leaveSpecialArea() {
        if editsPermanentLayer {
            editPermanentLayer(false)
        } else if lage.isPackageArea {
            let back = returnInstance.flatMap { lage.instances[$0] }.map(\.id) ?? Instance.mainId
            returnInstance = nil
            openInstance(back)
        }
        showsHome = true
    }

    func editPermanentLayer(_ on: Bool) {
        if on { showsHome = false }
        if on, route.isActive { stopNavigation() }
        // Dauerhafte Orte werden aus einem Einsatz heraus bearbeitet, nicht aus einem Paket.
        if on, lage.isPackageArea { openInstance(returnInstance ?? Instance.mainId) }
        editsPermanentLayer = on
        settings.permanentLayerUnlocked = on
        if on { mapRequest += 1 }
    }

    // MARK: Navigation

    var myPoint: GeoPoint? { location.current.map { GeoPoint($0.coordinate) } }

    /// Fahrten von Fahndern im ÖPNV (nach Fahrt-ID), für „Halte voraus“; nur geladen, wenn man zu ihnen navigiert.
    private(set) var memberTrips: [String: TripDetail] = [:]

    /// Beim überschlagenden Anfahren: das eigentliche Ziel im ÖPNV (Ziel, Fahnder, A oder Fahrzeug), für die Auswahl
    /// im Navi-Fenster und den Kurs auf dem Server. `nil` heißt: über die A.
    /// Vorlauf-Navigation: Fahrtrichtung und Straße des Ziels, nächste Kreuzung davor.
    @ObservationIgnored let leadPlanner = LeadPlanner()

    /// Vorlauf ist sinnvoll bei Zielen mit Live-Standort, die nicht im ÖPNV sitzen (dort gibt es „Halte voraus“).
    func supportsLead(_ target: NavigationTarget) -> Bool {
        guard transitCourse(of: target) == nil else { return false }
        switch target {
        case .target(let id): return lage.targets[id].map { lage.isLive($0) } ?? false
        case .vehicle, .member, .aPosition: return true
        default: return false
        }
    }

    var leapfrogBase: NavigationTarget?

    /// Startet die dynamische Routenführung zu einem (auch bewegten) Ziel.
    func navigate(to target: NavigationTarget) {
        loadTripIfNeeded(for: target.base)
        if target == .leapfrog, !lage.joinedLeapfrog { lage.joinLeapfrog(kurs: leapfrogBase.flatMap { LeapfrogCourse($0) }) }
        if case .leapfrog = route.target, target != .leapfrog {
            lage.leaveLeapfrog()
            leapfrogBase = nil
        }
        route.start(
            target,
            origin: { [weak self] in self?.myPoint },
            resolve: { [weak self] target in self?.resolve(target) }
        )
    }

    /// Die ÖPNV-Fahrt, in der ein Ziel gerade sitzt: das Fahrzeug selbst, eine Zielperson darin (auch über ein
    /// Zielfahrzeug) oder ein Fahnder, der ÖPNV als Fortbewegung gewählt hat.
    func transitCourse(of target: NavigationTarget) -> TransitCourse? {
        switch target {
        case .object(let id):
            return lage.mapObjects[id].flatMap { TransitCourse($0.data) }
        case .target(let id):
            var current = lage.targets[id]
            for _ in 0..<3 {
                guard let binding = current?.data.bindung, let next = binding.zielId else { return nil }
                switch binding.art {
                case .oepnv: return lage.mapObjects[next].flatMap { TransitCourse($0.data) }
                case .fahrzeug: current = lage.targets[next]
                case .fuss, .objekt: return nil
                }
            }
            return nil
        case .member(let id):
            guard let member = lage.members[id]?.data, member.fortbewegung == .oepnv, let trip = member.oepnv else { return nil }
            if let object = lage.mapObjects.values.first(where: { $0.data.fahrt?.id == trip.linienId }), let course = TransitCourse(object.data) {
                return course
            }
            return memberTrips[trip.linienId].flatMap { TransitCourse($0) }
        case .aPosition:
            // Die A im ÖPNV: dieselbe Fahrt wie bei dem, der sie gerade hält.
            guard let holder = lage.aHolder else { return nil }
            return transitCourse(of: .member(holder.id))
        default:
            return nil
        }
    }

    private func loadTripIfNeeded(for target: NavigationTarget) {
        let target: NavigationTarget = if case .aPosition = target, let holder = lage.aHolder { .member(holder.id) } else { target }
        guard case .member(let id) = target, let member = lage.members[id]?.data, member.fortbewegung == .oepnv,
              let tripId = member.oepnv?.linienId, memberTrips[tripId] == nil,
              !lage.mapObjects.values.contains(where: { $0.data.fahrt?.id == tripId }), let client else { return }
        Task { [weak self] in
            if let trip = try? await client.trip(id: tripId) { self?.memberTrips[tripId] = trip }
        }
    }

    func stopNavigation() {
        if route.target == .leapfrog { lage.leaveLeapfrog() }
        leapfrogBase = nil
        route.stop()
    }

    func resolve(_ target: NavigationTarget) -> (point: GeoPoint, title: String)? {
        switch target {
        case .aPosition:
            guard let holder = lage.aHolder, let position = lage.aPosition else { return nil }
            return (position.point, "A-Position (\(lage.label(of: holder.data)))")
        case .leapfrog:
            guard let stop = lage.myLeapfrogStop else { return nil }
            return (stop.point, "Haltestelle \(stop.name)")
        case .member(let id):
            guard let member = lage.members[id], let position = lage.positions[id] else { return nil }
            return (position.point, lage.label(of: member.data))
        case .vehicle(let id):
            guard let vehicle = lage.vehicles[id], let position = lage.position(ofVehicle: vehicle) else { return nil }
            return (position.point, vehicle.data.funkrufname)
        case .target(let id):
            guard let target = lage.targets[id], let position = lage.position(ofTarget: target) else { return nil }
            return (position.point, target.data.displayName)
        case .object(let id):
            guard let object = lage.mapObjects[id]?.data else { return nil }
            return (lage.position(ofObject: object), object.titel.isEmpty ? object.typ.title : object.titel)
        case .point(let point, let title):
            return (point, title)
        case .ahead(let base, let stops):
            // Fahrzeug schon angekommen oder Fahrt unbekannt: dann zum Ziel selbst.
            guard let stop = transitCourse(of: base)?.stop(ahead: stops) else { return resolve(base) }
            return (stop.point, "Haltestelle \(stop.name)")
        case .lead(let base), .parallel(let base):
            // Richtung oder Straße noch unbekannt (z. B. kurz nach dem Start): vorerst zum Ziel selbst.
            guard let here = resolve(base) else { return nil }
            guard let crossing = leadPlanner.crossing(for: base, at: here.point) else { return here }
            return (crossing.point, "Kreuzung \(crossing.name) vor \(here.title)")
        }
    }
}
