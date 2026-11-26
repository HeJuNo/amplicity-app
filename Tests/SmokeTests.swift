import XCTest
@testable import LadePilot

@MainActor
final class SmokeTests: XCTestCase {
    func testConfigUsesAmplicityHost() {
        XCTAssertEqual(Config.apiBaseURL.host, "api.amplicity.eu")
        XCTAssertEqual(Config.webSocketURL.host, "api.amplicity.eu")
        XCTAssertTrue(Config.termsURL.absoluteString.contains("amplicity.eu"))
    }
}
