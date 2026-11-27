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
        case authorizedForTest(String)
        case failed(String)
    }

    private let api: APIClient
    private let auth: AuthStore
    private let active: ActiveSessionStore
    private let pending: PendingAuthorizationStore
    /// Debug-only: authorize the card, then stop before /charge/create.
    let isAuthorizationTest: Bool

    private var stomp: StompClient?
    private var validityTask: Task<Void, Never>?
    private var stopTimeoutTask: Task<Void, Never>?

    private(set) var phase: Phase = .idle
    private(set) var connectionID: String?
    private(set) var device: DeviceInfo?
    private(set) var details: DeviceMapDetails?
    private(set) var connectorStatus: String?
    private(set) var cards: [Card] = []
    private(set) var progress: ChargeProgress?
    private(set) var errorMessage: String?
    private(set) var isStopping = false
    private(set) var activeSession: ActiveSession?

    init(
        api: APIClient,
        auth: AuthStore,
        active: ActiveSessionStore,
        pending: PendingAuthorizationStore = PendingAuthorizationStore(),
        authorizationTest: Bool = false
    ) {
        self.api = api
        self.auth = auth
        self.active = active
        self.pending = pending
        self.isAuthorizationTest = authorizationTest
    }

    var isLoading: Bool {
        phase == .loading || phase == .paying || phase == .starting
    }

    var isConnectorAvailable: Bool {
        StatusDescription.isAvailable(connectorStatus)
    }

    func load(deviceID: String) async {
        Log.charge.info("load requested: \(deviceID)")
        // The device endpoint drops the connector suffix (ATGU11-2 comes back as
        // ATGU11), so the requested id must be kept for intent/create/cancel.
        guard let fullID = ChargeIdentifier.fullID(from: deviceID) else {
            Log.charge.error("load: invalid device id \(deviceID)")
            phase = .failed("Ungültige Geräte-ID")
            return
        }
        if phase == .charging {
            Log.charge.debug("load: already charging, skipping")
            return
        }

        connectionID = fullID
        phase = .loading
        errorMessage = nil
        connectorStatus = nil

        let parts = fullID.split(separator: "-")
        let baseID = parts.first.map(String.init) ?? fullID
        let connectorID = parts.count > 1 ? Int(parts[1]) ?? 1 : 1
        Log.charge.debug("load: full=\(fullID) base=\(baseID) connector=\(connectorID)")

        do {
            device = try await api.device(id: fullID)
            Log.charge.info(
                "load: device=\(device?.deviceId ?? "-") name=\(device?.deviceName ?? "-") status=\(device?.deviceStatus ?? "-") power=\(device?.devicePower ?? "-")"
            )

            do {
                let mapDetails = try await api.deviceMapDetails(id: baseID)
                details = mapDetails
                connectorStatus = mapDetails.connectors?
                    .first(where: { $0.connectorId == connectorID })?.status
                Log.charge.info(
                    "load: connector \(connectorID) status=\(connectorStatus ?? "unknown")"
                )
            } catch {
                details = nil
                Log.charge.error("load: map details failed for \(baseID): \(Log.describe(error))")
            }

            if auth.isSignedIn {
                do {
                    cards = try await api.cards()
                    Log.charge.debug("load: saved cards=\(cards.count)")
                } catch {
                    cards = []
                    Log.charge.error("load: saved cards failed: \(Log.describe(error))")
                }
            } else {
                cards = []
                Log.charge.debug("load: signed out, no saved cards")
            }
            phase = .ready
            Log.charge.info("load: ready for \(fullID)")
        } catch {
            Log.charge.error("load failed for \(fullID): \(Log.describe(error))")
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
        guard let connectionID else {
            Log.charge.error("start: no connection id")
            return
        }
        Log.charge.info("start requested: device=\(connectionID) units=\(units) unit=\(unitType)")

        guard device != nil else {
            Log.charge.error("start: device not loaded")
            return
        }
        guard isConnectorAvailable else {
            Log.charge.error("start blocked: connector status=\(connectorStatus ?? "unknown")")
            fail("Dieser Ladepunkt ist derzeit nicht verfügbar. Bitte wähle einen freien Ladepunkt.")
            return
        }
        guard auth.isSignedIn else {
            Log.charge.error("start blocked: not signed in")
            fail("Bitte melde dich an, um eine Ladung zu starten.")
            return
        }

        errorMessage = nil
        phase = .paying

        // The profile is needed for /charge/create. Load it before authorizing
        // so a profile failure cannot leave an authorized payment without a session.
        let profile: Profile
        if let existing = auth.profile {
            profile = existing
            Log.charge.debug("start: using cached profile")
        } else {
            do {
                Log.charge.info("start: loading profile before payment")
                profile = try await api.profile()
            } catch {
                Log.charge.error("start: profile load failed before payment: \(Log.describe(error))")
                fail(Self.message(for: error))
                return
            }
        }

        // A previous /charge/create can fail after the card was authorized. Try
        // that intent first instead of creating a new one and charging again.
        if !isAuthorizationTest,
           let pendingCharge = pending.current,
           pendingCharge.connectionID == connectionID,
           abs(pendingCharge.units - units) < 0.001,
           pendingCharge.unitType == unitType,
           pendingCharge.userName.isEmpty || pendingCharge.userName == (profile.userName ?? "") {
            Log.charge.notice(
                "start: retrying pending authorized intent pi=\(pendingCharge.intentID)"
            )
            do {
                let started = try await performCreateCharge(
                    intentID: pendingCharge.intentID,
                    profile: profile,
                    units: units,
                    unitType: unitType,
                    connectionID: connectionID
                )
                if started { return }
                return
            } catch let error as APIError {
                Log.charge.error("start: pending intent create failed: \(Log.describe(error))")
                if case .http(400, _, _) = error {
                    pending.clear()
                    // Fall through to a fresh /charge/intent.
                } else {
                    fail("Die Zahlung wurde autorisiert, aber die Ladung konnte nicht gestartet werden. Bitte prüfe dein Konto.")
                    return
                }
            } catch {
                Log.charge.error("start: pending intent create failed: \(Log.describe(error))")
                fail("Die Zahlung wurde autorisiert, aber die Ladung konnte nicht gestartet werden. Bitte prüfe dein Konto.")
                return
            }
        }

        var paymentDone = false
        do {
            Log.charge.info("start: creating payment intent")
            let intent = try await api.chargeIntent(
                deviceID: connectionID,
                units: units,
                unitType: unitType
            )
            let paymentIntentID = StripePaymentService.paymentIntentID(
                fromClientSecret: intent.clientToken
            ) ?? "unknown"
            Log.charge.info("start: payment intent created pi=\(paymentIntentID)")

            // The backend creates PaymentIntents with customer: null, so saved
            // cards (attached to a Stripe customer) cannot be confirmed directly.
            // PaymentSheet matches the web checkout and also handles 3DS.
            let intentID: String
            if let authorizedID = await StripePaymentService.authorizedIntentID(
                clientSecret: intent.clientToken
            ) {
                Log.charge.notice(
                    "start: reusing authorized intent pi=\(authorizedID), skipping payment sheet"
                )
                intentID = authorizedID
            } else {
                Log.charge.info("start: presenting payment sheet pi=\(paymentIntentID)")
                intentID = try await StripePaymentService.presentPaymentSheet(
                    clientSecret: intent.clientToken
                )
            }
            paymentDone = true
            Log.charge.notice("start: payment completed pi=\(intentID)")

            if isAuthorizationTest {
                Log.charge.notice(
                    "test mode: payment authorized pi=\(intentID); skipping /charge/create"
                )
                phase = .authorizedForTest(intentID)
                return
            }

            let started = try await performCreateCharge(
                intentID: intentID,
                profile: profile,
                units: units,
                unitType: unitType,
                connectionID: connectionID
            )
            if !started { return }
        } catch StripeError.canceled {
            Log.charge.info("start: payment canceled by user")
            phase = .ready
        } catch {
            Log.charge.error("start failed (paymentDone=\(paymentDone)): \(Log.describe(error))")
            if paymentDone {
                fail("Die Zahlung wurde autorisiert, aber die Ladung konnte nicht gestartet werden. Bitte prüfe dein Konto.")
            } else {
                fail(Self.message(for: error))
            }
        }
    }

    @discardableResult
    private func performCreateCharge(
        intentID: String,
        profile: Profile,
        units: Double,
        unitType: String,
        connectionID: String
    ) async throws -> Bool {
        phase = .starting
        pending.save(PendingAuthorization(
            intentID: intentID,
            connectionID: connectionID,
            units: units,
            unitType: unitType,
            userName: profile.userName ?? ""
        ))

        let request = profile.makeCreateRequest(
            nonce: intentID,
            deviceID: connectionID,
            units: units,
            unitType: unitType
        )
        Log.charge.info(
            "start: creating charge pi=\(intentID) device=\(connectionID) units=\(units) unit=\(unitType)"
        )
        let response = try await api.createCharge(request)
        Log.charge.info(
            "start: create response paymentSuccess=\(response.paymentSuccess) session=\(response.sessionId ?? "-")"
        )

        guard response.paymentSuccess, let sessionID = response.sessionId, !sessionID.isEmpty else {
            Log.charge.error("start: backend did not confirm payment or session")
            fail("Die Zahlung wurde nicht bestätigt.")
            return false
        }

        pending.clear()
        let session = ActiveSession(
            sessionID: sessionID,
            connectionID: connectionID,
            startedAt: Date()
        )
        activeSession = session
        active.save(session)
        progress = nil
        phase = .charging
        Log.charge.notice("start: charging session=\(sessionID) device=\(connectionID)")
        startLiveActivity(sessionID: sessionID, connectionID: connectionID, startedAt: session.startedAt)
        connect(sessionID: sessionID)
        startValidityChecks(sessionID: sessionID)
        return true
    }

    func stop() async {
        guard let session = activeSession else {
            Log.charge.info("stop ignored: no active session")
            return
        }
        Log.charge.info("stop requested: session=\(session.sessionID) device=\(session.connectionID)")
        isStopping = true
        errorMessage = nil

        do {
            try await api.cancelCharge(sessionID: session.sessionID, deviceID: session.connectionID)
            Log.charge.info("stop: cancel accepted, waiting for terminal status")
            stopTimeoutTask?.cancel()
            stopTimeoutTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(20))
                guard !Task.isCancelled, let self, self.phase == .charging else { return }
                Log.charge.error("stop: no terminal status after 20s, finishing locally")
                self.finishCharge()
            }
        } catch {
            Log.charge.error("stop failed: \(Log.describe(error))")
            isStopping = false
            errorMessage = Self.message(for: error)
        }
    }

    func resumeIfNeeded() async {
        guard auth.isSignedIn, let session = active.current else {
            Log.session.debug("resume: nothing to resume")
            return
        }
        if phase == .charging, activeSession?.sessionID == session.sessionID {
            Log.session.debug("resume: already attached to \(session.sessionID)")
            return
        }

        Log.session.info("resume: checking session=\(session.sessionID) device=\(session.connectionID)")
        do {
            let validity = try await api.sessionValid(
                sessionID: session.sessionID,
                connectionID: session.connectionID
            )
            guard validity.valid else {
                Log.session.info("resume: session no longer valid, clearing")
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
            Log.session.info("resume: session still valid, attaching")
            await attach(session)
        } catch {
            // Without a network answer the session stays resumable.
            Log.session.error("resume: validity check failed, keeping local session: \(Log.describe(error))")
            await attach(session)
        }
    }

    private func attach(_ session: ActiveSession) async {
        Log.session.info("attach: session=\(session.sessionID) device=\(session.connectionID)")
        activeSession = session
        connectionID = session.connectionID
        if device == nil {
            do {
                device = try await api.device(id: session.connectionID)
                Log.session.info("attach: device loaded \(device?.deviceName ?? "-")")
            } catch {
                Log.session.error("attach: device load failed: \(Log.describe(error))")
            }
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
        Log.charge.info("websocket: connecting for session=\(sessionID)")
        stomp?.disconnect()
        let client = StompClient()
        stomp = client
        client.onConnected = {
            Log.charge.info("websocket: connected, subscribing to /topic/\(sessionID)")
            client.subscribe(id: "charge", destination: "/topic/\(sessionID)")
        }
        client.onFrame = { [weak self] frame in
            guard frame.command == "MESSAGE" else { return }
            guard let data = frame.body.data(using: .utf8),
                  let update = try? APIClient.makeDecoder().decode(ChargeProgress.self, from: data)
            else {
                Log.charge.error("websocket: cannot decode frame: \(Log.truncate(frame.body, limit: 500))")
                return
            }
            self?.apply(update)
        }
        client.connect()
    }

    private func apply(_ update: ChargeProgress) {
        progress = update
        Log.charge.debug(
            "progress: status=\(update.status ?? "-") kWh=\(update.progressInKwh ?? -1) percent=\(update.overallProgressPercentage ?? -1)"
        )
        Task {
            await LiveActivityManager.shared.update(state: ChargeActivityAttributes.ContentState(
                status: update.status ?? "CHARGING",
                progressKWh: update.progressInKwh,
                progressPercent: update.overallProgressPercentage
            ))
        }
        if StatusDescription.isTerminal(update.status) {
            Log.charge.notice("progress: terminal status \(update.status ?? "-")")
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
                do {
                    let validity = try await self.api.sessionValid(
                        sessionID: sessionID,
                        connectionID: self.activeSession?.connectionID ?? ""
                    )
                    if !validity.valid {
                        Log.session.info("validity: session \(sessionID) is no longer valid")
                        self.finishCharge()
                        return
                    }
                } catch {
                    Log.session.error("validity: check failed for \(sessionID): \(Log.describe(error))")
                }
            }
        }
    }

    private func finishCharge() {
        let sessionID = activeSession?.sessionID ?? "-"
        Log.charge.notice("finish: session=\(sessionID) status=\(progress?.status ?? "-")")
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
        Log.charge.info("reset")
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
        connectorStatus = nil
        cards = []
        progress = nil
        errorMessage = nil
        isStopping = false
        activeSession = nil
    }

    private func fail(_ message: String) {
        Log.charge.error("failure: \(message)")
        errorMessage = message
        phase = .failed(message)
    }

    static func message(for error: Error) -> String {
        if case let APIError.http(statusCode, message, _) = error,
           statusCode == 400,
           message.localizedCaseInsensitiveContains("session that is in progress") {
            return "An diesem Standort ist bereits ein Ladevorgang aktiv. Eine neue Ladung ist erst nach dessen Ende möglich."
        }
        if let localized = error as? LocalizedError, let description = localized.errorDescription {
            return description
        }
        return error.localizedDescription
    }
}
