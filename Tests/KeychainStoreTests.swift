import Foundation
import Security
import XCTest
@testable import LadePilot

@MainActor
final class KeychainStoreTests: XCTestCase {
    private let service = "eu.ladepilot.tests.\(UUID().uuidString)"
    private lazy var store = KeychainStore(service: service, account: "bearer")

    override func tearDown() {
        store.delete()
        super.tearDown()
    }

    func testSaveReadOverwriteDelete() throws {
        XCTAssertNil(store.read())

        do {
            try store.save("first")
        } catch let error as KeychainError where error.status == errSecMissingEntitlement {
            throw XCTSkip("Keychain needs a signed app host.")
        }
        XCTAssertEqual(store.read(), "first")

        try store.save("second")
        XCTAssertEqual(store.read(), "second")

        store.delete()
        XCTAssertNil(store.read())
    }
}
