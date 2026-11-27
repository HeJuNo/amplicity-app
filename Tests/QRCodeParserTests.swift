import XCTest
@testable import LadePilot

@MainActor
final class QRCodeParserTests: XCTestCase {
    func testAcceptsChargeURL() {
        XCTAssertEqual(QRCodeParser.deviceID(from: "https://app.amplicity.eu/charge/ATGU11-2"), "ATGU11-2")
    }

    func testAcceptsScannedLowercaseChargeURL() {
        XCTAssertEqual(QRCodeParser.deviceID(from: "https://app.amplicity.eu/charge/atgu3-1"), "ATGU3-1")
    }

    func testNormalizesCaseAndQuery() {
        XCTAssertEqual(
            QRCodeParser.deviceID(from: "https://app.amplicity.eu/charge/atgu11-2?session=x"),
            "ATGU11-2"
        )
        XCTAssertEqual(QRCodeParser.deviceID(from: "HTTPS://APP.AMPLICITY.EU/charge/ATGU11-2"), "ATGU11-2")
    }

    func testAcceptsTrailingSlash() {
        XCTAssertEqual(QRCodeParser.deviceID(from: "https://app.amplicity.eu/charge/ATGU11-2/"), "ATGU11-2")
    }

    func testAcceptsPlainDeviceIDs() {
        XCTAssertEqual(QRCodeParser.deviceID(from: "ATGU11-2"), "ATGU11-2")
        XCTAssertEqual(QRCodeParser.deviceID(from: " atgu11 "), "ATGU11")
        XCTAssertEqual(QRCodeParser.deviceID(from: "ATGU11"), "ATGU11")
    }

    func testRejectsOtherTargets() {
        XCTAssertNil(QRCodeParser.deviceID(from: "https://example.com/charge/ATGU11-2"))
        XCTAssertNil(QRCodeParser.deviceID(from: "https://app.amplicity.eu/other/ATGU11-2"))
        XCTAssertNil(QRCodeParser.deviceID(from: "https://app.amplicity.eu/charge/../ATGU11-2"))
        XCTAssertNil(QRCodeParser.deviceID(from: "https://app.amplicity.eu/charge/ATGU11-2-3"))
        XCTAssertNil(QRCodeParser.deviceID(from: ""))
        XCTAssertNil(QRCodeParser.deviceID(from: "   "))
    }
}
