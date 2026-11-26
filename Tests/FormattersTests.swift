import Foundation
import XCTest
@testable import LadePilot

@MainActor
final class FormattersTests: XCTestCase {
    func testCurrencyUsesAustrianComma() {
        let text = Format.currency(6.69)
        XCTAssertTrue(text.contains("6,69"), text)
        XCTAssertTrue(text.contains("€"), text)
    }

    func testEnergyUsesKilowattHours() {
        XCTAssertEqual(Format.energyKWh(16258), "16,26 kWh")
    }

    func testDuration() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(Format.duration(from: start, to: start.addingTimeInterval(7 * 3600 + 60)), "7 h 1 min")
        XCTAssertEqual(Format.duration(from: start, to: start.addingTimeInterval(43 * 60)), "43 min")
        XCTAssertEqual(Format.duration(from: start, to: start.addingTimeInterval(3 * 3600)), "3 h")
    }

    func testDateTimeUsesViennaWinterTime() {
        let date = Date(timeIntervalSince1970: 1_795_675_568.053)
        XCTAssertTrue(Format.dateTime(date).contains("7:46"), Format.dateTime(date))
    }
}
