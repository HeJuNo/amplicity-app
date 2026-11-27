import StripePayments
import XCTest
@testable import LadePilot

@MainActor
final class StripePaymentServiceTests: XCTestCase {
    func testOnlyAuthorizedIntentsAreTreatedAsPaid() {
        XCTAssertTrue(StripePaymentService.isAuthorized(.requiresCapture))
        XCTAssertTrue(StripePaymentService.isAuthorized(.succeeded))
        XCTAssertFalse(StripePaymentService.isAuthorized(.requiresPaymentMethod))
        XCTAssertFalse(StripePaymentService.isAuthorized(.requiresAction))
        XCTAssertFalse(StripePaymentService.isAuthorized(.processing))
        XCTAssertFalse(StripePaymentService.isAuthorized(.canceled))
    }

    func testStripeReturnURLUsesRegisteredScheme() {
        XCTAssertEqual(URL(string: Config.stripeReturnURL)?.scheme, "ladepilot")
    }
}
