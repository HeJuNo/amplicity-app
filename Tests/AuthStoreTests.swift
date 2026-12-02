import Foundation
import XCTest
@testable import LadePilot

@MainActor
final class AuthStoreTests: XCTestCase {
    private let service = "eu.ladepilot.auth.tests.\(UUID().uuidString)"
    private lazy var tokenStore = KeychainStore(service: service)
    private lazy var credentialsStore = KeychainStore(service: service, account: "credentials")

    private let credentials = #"{"username":"u@example.com","password":"secret"}"#

    override func tearDown() {
        tokenStore.delete()
        credentialsStore.delete()
        MockURLProtocol.handler = nil
        super.tearDown()
    }

    private func makeAPI() -> APIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        return APIClient(
            baseURL: URL(string: "https://api.example.test")!,
            session: URLSession(configuration: configuration)
        )
    }

    private func token(expiresIn seconds: TimeInterval) throws -> String {
        let payload = try JSONSerialization.data(withJSONObject: [
            "exp": Int(Date().timeIntervalSince1970 + seconds),
        ])
        var encoded = payload.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        encoded = encoded.isEmpty ? "e30" : encoded
        return "e30.\(encoded).sig"
    }

    func testRestoreLogsInAgainWithSavedCredentialsWhenTokenExpired() async throws {
        try tokenStore.save(try token(expiresIn: -3_600))
        try credentialsStore.save(credentials)
        let fresh = try token(expiresIn: 3_600)

        MockURLProtocol.handler = { request in
            switch request.url?.path {
            case "/auth/token":
                let body = MockURLProtocol.bodyData(from: request)
                let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: String])
                XCTAssertEqual(json["username"], "u@example.com")
                XCTAssertEqual(json["password"], "secret")
                return MockURLProtocol.response(status: 200, body: #"{"bearerToken":"\#(fresh)"}"#)
            case "/user/profile":
                XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(fresh)")
                return MockURLProtocol.response(status: 200, body: #"{"userName":"u@example.com"}"#)
            default:
                return MockURLProtocol.response(status: 400, body: #"{"message":"unexpected path"}"#)
            }
        }

        let auth = AuthStore(api: makeAPI(), keychain: tokenStore)
        await auth.restore()

        XCTAssertTrue(auth.isSignedIn)
        XCTAssertEqual(tokenStore.read(), fresh)
    }

    func testRestoreKeepsCredentialsWhenLoginIsUnavailable() async throws {
        try tokenStore.save(try token(expiresIn: -3_600))
        try credentialsStore.save(credentials)

        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }

        let auth = AuthStore(api: makeAPI(), keychain: tokenStore)
        await auth.restore()

        XCTAssertFalse(auth.isSignedIn)
        XCTAssertNotNil(credentialsStore.read())
    }

    func testSignOutForgetsSavedCredentials() throws {
        try credentialsStore.save(credentials)
        let auth = AuthStore(api: makeAPI(), keychain: tokenStore)

        auth.signOut()

        XCTAssertNil(credentialsStore.read())
        XCTAssertNil(tokenStore.read())
    }
}
