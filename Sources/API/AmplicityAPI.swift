import Foundation

extension APIClient {
    func login(username: String, password: String) async throws -> LoginResponse {
        bearerToken = nil
        return try await post("/auth/token", body: LoginRequest(username: username, password: password))
    }

    func refreshToken(_ token: String) async throws -> LoginResponse {
        bearerToken = token
        return try await post("/auth/token-refresh", body: TokenRefreshRequest(bearerToken: token))
    }

    func profile() async throws -> Profile {
        try await get("/user/profile")
    }

    func mapDevices(_ request: MapRequest) async throws -> [MapDevice] {
        try await post("/device/map", body: request)
    }

    func deviceMapDetails(id: String) async throws -> DeviceMapDetails {
        try await get("/device/map/details/\(encodePath(id))")
    }

    func device(id: String) async throws -> DeviceInfo {
        try await get("/device/\(encodePath(id))")
    }

    func sessions(page: Int) async throws -> PagedResponse<ChargeSession> {
        try await get("/charge/history", query: [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "onlyRfidResults", value: "false"),
            URLQueryItem(name: "onlyBillableSessions", value: "false"),
        ])
    }

    func invoices(page: Int) async throws -> PagedResponse<Invoice> {
        try await get("/invoice/page/\(page)")
    }

    func invoicePDF(id: Int) async throws -> Data {
        try await getData("/invoice/download/id/\(id)")
    }

    func cards() async throws -> [Card] {
        try await get("/payment/list-cards")
    }

    func chargeIntent(deviceID: String, units: Double, unitType: String) async throws -> ChargeIntentResponse {
        try await post("/charge/intent", body: ChargeIntentRequest(
            deviceId: deviceID,
            units: units,
            unitType: unitType,
            promoCode: nil
        ))
    }

    func createCharge(_ request: CreateChargeRequest) async throws -> CreateChargeResponse {
        try await post("/charge/create", body: request)
    }

    func cancelCharge(sessionID: String, deviceID: String) async throws {
        try await postNoContent("/charge/cancel", body: CancelChargeRequest(
            sessionId: sessionID,
            deviceId: deviceID
        ))
    }

    func sessionValid(sessionID: String, connectionID: String) async throws -> SessionValidity {
        try await get("/session/valid", query: [
            URLQueryItem(name: "sessionId", value: sessionID),
            URLQueryItem(name: "connectionId", value: connectionID.uppercased()),
        ])
    }

    private func encodePath(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? value
    }
}
