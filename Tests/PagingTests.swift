import XCTest
@testable import LadePilot

@MainActor
final class PagingTests: XCTestCase {
    func testNextPageOnlyWhileBelowTotalPages() {
        XCTAssertEqual(Paging.nextPage(current: 0, totalPages: 3), 1)
        XCTAssertEqual(Paging.nextPage(current: 1, totalPages: 3), 2)
        XCTAssertNil(Paging.nextPage(current: 2, totalPages: 3))
        XCTAssertNil(Paging.nextPage(current: 3, totalPages: 3))
        XCTAssertNil(Paging.nextPage(current: 0, totalPages: 0))
    }
}
