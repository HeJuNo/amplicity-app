import Foundation
import Observation

@Observable
final class ChargeStore {
    enum Phase: Equatable {
        case idle
        case loading
        case ready
        case paying
        case starting
        case charging
        case finished
        case failed(String)
    }

    private let api: APIClient
    private let auth: AuthStore
    private let active: ActiveSessionStore

    private var stomp: StompClient?
    private var validityTask: Task<Void, Never>?
    private var stopTimeoutTask: Task<Void, Never>?

    private(set) var phase: Phase = .idle
    private(set) var connectionID: String?
    private(set) var device: DeviceInfo?
    private(set) var details: DeviceMapDetails?
    private(set) var cards: [Card] = []
    var selectedCardID: String?
    private(set) var progress: ChargeProgress?
    private(set) var errorMessage: String?
    private(set) var isStopping = false
    private(set) var activeSession: ActiveSession?
    private(set) var paymentNotice: String?

    init(api: APIClient, auth: AuthStore, active: ActiveSessionStore) {
        self.api = api
        self.auth = auth
        self.active = active
    }

    var isLoading: Bool {
        phase == .loading || phase == .paying || phase == .starting
    }

    func load(deviceID: String) async {
        // The device endpoint drops the connector suffix (ATGU11-2 comes back as
        // ATGU11), so the requested id must be kept for intent/create/cancel.
        guard let fullID = ChargeIdentifier.fullID(from: deviceID) else {
            phase = .failed("Ungültige Geräte-ID")
            return
        }
        if phase == .charging { return }

        connectionID = fullID
        phase = .loading
        errorMessage = nil
        paymentNotice = nil

        do {
            device = try await api.device(id: fullID)
            details = try? await api.deviceMapDetails(id: fullID)
            if auth.isSignedIn {
                cards = (try? await api.cards()) ?? []
                selectedCardID = cards.first(where: { $0.preferred == true })?.id ?? cards.first?.id
            } else {
                cards = []
                selectedCardID = nil
            }
            phase = .ready
        } catch {
            phase = .failed(Self.message(for: error))
        }
    }

    func start(preauthorize: Bool) async {
        await start(units: preauthorize ? 0 : 10, unitType: "KWH")
    }

    func start(kwh: Double) async {
        await start(units: kwh, unitType: "KWH")
    }

    private func start(units: Double, unitType: String) async {
        guard device != nil, let connectionID else { return }
        guard auth.isSignedIn else {
            fail("Bitte melde dich an, um eine Ladung zu starten.")
            return
        }

        errorMessage = nil
        paymentNotice = nil
        phase = .paying

        var paymentDone = false
        do {
            let intent = try await api.chargeIntent(
                deviceID: connectionID,
                units: units,
                unitType: unitType
            )

            let intentID: String
            if let cardID = selectedCardID {
                do {
                    intentID = try await StripePaymentService.confirmSavedCard(
                        clientSecret: intent.clientToken,
                        paymentMethodID: cardID
                    )
                    paymentNotice = "Zahlung mit gespeicherter Karte"
                } catch StripeError.canceled {
                    phase = .ready
                    return
                } catch {
                    intentID = try await StripePaymentService.presentPaymentSheet(
                        clientSecret: intent.clientToken
                    )
                }
            } else {
                intentID = try await StripePaymentService.presentPaymentSheet(
                    clientSecret: intent.clientToken
                )
            }
            paymentDone = true

            phase = .starting

            let profile: Profile
            if let existing = auth.profile {
                profile = existing
            } else {
                profile = try await api.profile()
            }

            let request = profile.makeCreateRequest(
                nonce: intentID,
                deviceID: connectionID,
                units: units,
                unitType: unitType
            )
            let response = try await api.createCharge(request)

            guard response.paymentSuccess, let sessionID = response.sessionId, !sessionID.isEmpty else {
                fail("Die Zahlung wurde nicht bestätigt.")
                return
            }

            let session = ActiveSession(
                sessionID: sessionID,
                connectionID: connectionID,
                startedAt: Date()
            )
            activeSession = session
            active.save(session)
            progress = nil
            phase = .charging
            startLiveActivity(sessionID: sessionID, connectionID: connectionID, startedAt: session.startedAt)
            connect(sessionID: sessionID)
            startValidityChecks(sessionID: sessionID)
        } catch StripeError.canceled {
            phase = .ready
        } catch {
            if paymentDone {
                fail("Die Zahlung wurde autorisiert, aber die Ladung konnte nicht gestartet werden. Bitte prüfe dein Konto.")
            } else {
                fail(Self.message(for: error))
            }
        }
    }

    func stop() async {
        guard let session = activeSession else { return }
        isStopping = true
        errorMessage = nil

        do {
            try await api.cancelCharge(sessionID: session.sessionID, deviceID: session.connectionID)
            stopTimeoutTask?.cancel()
            stopTimeoutTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(20))
                guard !Task.isCancelled, let self, self.phase == .charging else { return }
                self.finishCharge()
            }
        } catch {
            isStopping = false
            errorMessage = Self.message(for: error)
        }
    }

    func resumeIfNeeded() async {
        guard auth.isSignedIn, let session = active.current else { return }
        if phase == .charging, activeSession?.sessionID == session.sessionID { return }

        do {
            let validity = try await api.sessionValid(
                sessionID: session.sessionID,
                connectionID: session.connectionID
            )
            guard validity.valid else {
                active.clear()
                activeSession = nil
                Task {
                    await LiveActivityManager.shared.end(state: ChargeActivityAttributes.ContentState(
                        status: "COMPLETED",
                        progressKWh: nil,
                        progressPercent: nil
                    ))
                }
                if phase != .finished { phase = .idle }
                return
            }
            await attach(session)
        } catch {
            // Without a network answer the session stays resumable.
            await attach(session)
        }
    }

    private func attach(_ session: ActiveSession) async {
        activeSession = session
        connectionID = session.connectionID
        if device == nil {
            device = try? await api.device(id: session.connectionID)
            details = try? await api.deviceMapDetails(id: session.connectionID)
        }
        phase = .charging
        startLiveActivity(
            sessionID: session.sessionID,
            connectionID: session.connectionID,
            startedAt: session.startedAt
        )
        connect(sessionID: session.sessionID)
        startValidityChecks(sessionID: session.sessionID)
    }

    private func connect(sessionID: String) {
        stomp?.disconnect()
        let client = StompClient()
        stomp = client
        client.onConnected = {
            client.subscribe(id: "charge", destination: "/topic/\(sessionID)")
        }
        client.onFrame = { [weak self] frame in
            guard frame.command == "MESSAGE",
                  let data = frame.body.data(using: .utf8),
                  let update = try? APIClient.makeDecoder().decode(ChargeProgress.self, from: data)
            else { return }
            self?.apply(update)
        }
        client.connect()
    }

    private func apply(_ update: ChargeProgress) {
        progress = update
        Task {
            await LiveActivityManager.shared.update(state: ChargeActivityAttributes.ContentState(
                status: update.status ?? "CHARGING",
                progressKWh: update.progressInKwh,
                progressPercent: update.overallProgressPercentage
            ))
        }
        if StatusDescription.isTerminal(update.status) {
            finishCharge()
        }
    }

    private func startLiveActivity(sessionID: String, connectionID: String, startedAt: Date) {
        let state = ChargeActivityAttributes.ContentState(
            status: progress?.status ?? "CHARGING",
            progressKWh: progress?.progressInKwh,
            progressPercent: progress?.overallProgressPercentage ?? 0
        )
        let name = device?.deviceName ?? connectionID
        Task {
            await LiveActivityManager.shared.startOrUpdate(
                sessionID: sessionID,
                deviceName: name,
                connectionID: connectionID,
                startedAt: startedAt,
                state: state
            )
        }
    }

    private func startValidityChecks(sessionID: String) {
        validityTask?.cancel()
        validityTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled, let self, self.phase == .charging else { return }
                if let validity = try? await self.api.sessionValid(
                    sessionID: sessionID,
                    connectionID: self.activeSession?.connectionID ?? ""
                ), !validity.valid {
                    self.finishCharge()
                    return
                }
            }
        }
    }

    private func finishCharge() {
        let finalState = ChargeActivityAttributes.ContentState(
            status: progress?.status ?? "COMPLETED",
            progressKWh: progress?.progressInKwh,
            progressPercent: progress?.overallProgressPercentage
        )
        Task {
            await LiveActivityManager.shared.end(state: finalState)
        }
        validityTask?.cancel()
        stopTimeoutTask?.cancel()
        validityTask = nil
        stopTimeoutTask = nil
        stomp?.disconnect()
        stomp = nil
        active.clear()
        activeSession = nil
        isStopping = false
        phase = .finished
    }

    func reset() {
        let finalState = ChargeActivityAttributes.ContentState(
            status: progress?.status ?? "CANCELLED",
            progressKWh: progress?.progressInKwh,
            progressPercent: progress?.overallProgressPercentage
        )
        Task {
            await LiveActivityManager.shared.end(state: finalState)
        }
        validityTask?.cancel()
        stopTimeoutTask?.cancel()
        validityTask = nil
        stopTimeoutTask = nil
        stomp?.disconnect()
        stomp = nil
        phase = .idle
        connectionID = nil
        device = nil
        details = nil
        cards = []
        selectedCardID = nil
        progress = nil
        errorMessage = nil
        isStopping = false
        activeSession = nil
        paymentNotice = nil
    }

    private func fail(_ message: String) {
        errorMessage = message
        phase = .failed(message)
    }

    private static func message(for error: Error) -> String {
        if let localized = error as? LocalizedError, let description = localized.errorDescription {
            return description
        }
        return error.localizedDescription
    }
}
