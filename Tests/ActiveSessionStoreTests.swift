import Foundation
import XCTest
@testable import LadePilot

@MainActor
final class ActiveSessionStoreTests: XCTestCase {
    private let suiteName = "eu.ladepilot.tests.session.\(UUID().uuidString)"
    private lazy var defaults = UserDefaults(suiteName: suiteName)!

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testSaveLoadClear() {
        let store = ActiveSessionStore(defaults: defaults)
        XCTAssertNil(store.current)

        let session = ActiveSession(
            sessionID: "session-1",
            connectionID: "ATGU11-2",
            startedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
        store.save(session)
        XCTAssertEqual(store.current, session)

        store.clear()
        XCTAssertNil(store.current)
    }
}
