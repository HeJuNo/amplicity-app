import Foundation
import XCTest
@testable import LadePilot

@MainActor
final class PendingAuthorizationStoreTests: XCTestCase {
    func testSaveAndClear() {
        let defaults = UserDefaults(suiteName: "PendingAuthorizationTests-\(UUID().uuidString)")!
        let store = PendingAuthorizationStore(defaults: defaults)
        XCTAssertNil(store.current)

        let pending = PendingAuthorization(
            intentID: "pi_test",
            connectionID: "ATGU3-1",
            units: 3,
            unitType: "KWH",
            userName: "u@example.com"
        )
        store.save(pending)
        XCTAssertEqual(store.current, pending)

        store.clear()
        XCTAssertNil(store.current)
    }
}
