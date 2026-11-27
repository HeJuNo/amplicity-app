import Foundation
import Security
import XCTest
@testable import LadePilot

private final class RequestLog: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []

    func append(_ path: String) {
        lock.lock()
        defer { lock.unlock() }
        storage.append(path)
    }

    var paths: [String] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

@MainActor
final class ChargeStoreTests: XCTestCase {
    private var keychains: [KeychainStore] = []

    override func tearDown() {
        for keychain in keychains {
            keychain.delete()
        }
        keychains.removeAll()
        MockURLProtocol.handler = nil
        super.tearDown()
    }

    private func makeStore(log: RequestLog) -> (ChargeStore, AuthStore, KeychainStore) {
        MockURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            log.append(path)
            switch path {
            case "/auth/token":
                return MockURLProtocol.response(status: 200, body: #"{"bearerToken":"tok"}"#)
            case "/user/profile":
                return MockURLProtocol.response(
                    status: 500,
                    body: #"{"message":"profile unavailable"}"#
                )
            case "/device/ATGU11-1", "/device/ATGU11-2":
                return MockURLProtocol.response(
                    status: 200,
                    body: #"{"deviceId":"ATGU11","deviceName":"Technopark Raaba","deviceStatus":"AVAILABLE"}"#
                )
            case "/device/map/details/ATGU11":
                return MockURLProtocol.response(
                    status: 200,
                    body: #"{"connectors":[{"connectorId":1,"status":"AVAILABLE"},{"connectorId":2,"status":"CHARGING"}]}"#
                )
            case "/payment/list-cards":
                return MockURLProtocol.response(status: 200, body: "[]")
            default:
                return MockURLProtocol.response(status: 500, body: #"{"message":"unexpected"}"#)
            }
        }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let api = APIClient(
            baseURL: URL(string: "https://api.example.test")!,
            session: URLSession(configuration: configuration)
        )
        let keychain = KeychainStore(service: "eu.ladepilot.tests.\(UUID().uuidString)")
        keychains.append(keychain)
        let auth = AuthStore(api: api, keychain: keychain)
        let defaults = UserDefaults(suiteName: "ChargeStoreTests-\(UUID().uuidString)")!
        let store = ChargeStore(api: api, auth: auth, active: ActiveSessionStore(defaults: defaults))
        return (store, auth, keychain)
    }

    func testLoadFetchesDetailsForBaseDeviceAndDetectsOccupiedConnector() async {
        let log = RequestLog()
        let (store, _, _) = makeStore(log: log)

        await store.load(deviceID: "ATGU11-2")

        XCTAssertTrue(log.paths.contains("/device/ATGU11-2"))
        XCTAssertTrue(log.paths.contains("/device/map/details/ATGU11"))
        XCTAssertFalse(log.paths.contains("/device/map/details/ATGU11-2"))
        XCTAssertEqual(store.connectorStatus, "CHARGING")
        XCTAssertFalse(store.isConnectorAvailable)
        XCTAssertEqual(store.phase, .ready)
    }

    func testOccupiedConnectorBlocksStartWithoutPaymentIntent() async {
        let log = RequestLog()
        let (store, _, _) = makeStore(log: log)
        await store.load(deviceID: "ATGU11-2")

        await store.start(kwh: 10)

        XCTAssertFalse(log.paths.contains("/charge/intent"))
        guard case let .failed(message) = store.phase else {
            return XCTFail("Expected failed phase, got \(store.phase)")
        }
        XCTAssertTrue(message.contains("nicht verfügbar"))
    }

    func testProfileFailureStopsBeforePaymentIntent() async throws {
        let log = RequestLog()
        let (store, auth, _) = makeStore(log: log)

        do {
            try await auth.signIn(username: "u@example.com", password: "secret")
        } catch let error as KeychainError where error.status == errSecMissingEntitlement {
            throw XCTSkip("Keychain needs a signed app host.")
        }
        XCTAssertTrue(auth.isSignedIn)
        XCTAssertNil(auth.profile)

        await store.load(deviceID: "ATGU11-1")
        XCTAssertTrue(store.isConnectorAvailable)

        await store.start(kwh: 10)

        XCTAssertFalse(log.paths.contains("/charge/intent"))
        guard case let .failed(message) = store.phase else {
            return XCTFail("Expected failed phase, got \(store.phase)")
        }
        XCTAssertTrue(message.contains("profile unavailable"))
    }

    func testSessionInProgressErrorIsExplainedInGerman() {
        let error = APIError.http(
            statusCode: 400,
            message: "Cannot create a new payment intent for a session that is in progress.",
            fields: [:]
        )
        XCTAssertEqual(
            ChargeStore.message(for: error),
            "An diesem Standort ist bereits ein Ladevorgang aktiv. Eine neue Ladung ist erst nach dessen Ende möglich."
        )
    }

    func testStatusDescriptionAllowsTransientPreparingButBlocksOccupied() {
        XCTAssertTrue(StatusDescription.isAvailable("AVAILABLE"))
        XCTAssertTrue(StatusDescription.isAvailable("PREPARING"))
        XCTAssertTrue(StatusDescription.isAvailable(nil))
        XCTAssertFalse(StatusDescription.isAvailable("CHARGING"))
        XCTAssertFalse(StatusDescription.isAvailable("AUTHORIZED"))
        XCTAssertFalse(StatusDescription.isAvailable("SUSPENDED_EV"))
        XCTAssertFalse(StatusDescription.isAvailable("UNAVAILABLE"))
        XCTAssertFalse(StatusDescription.isAvailable("FAULTED"))
    }
}
