import Foundation
import XCTest
@testable import LadePilot

@MainActor
final class JWTTests: XCTestCase {
    private func token(exp: TimeInterval) -> String {
        let header = Data(#"{"alg":"none","typ":"JWT"}"#.utf8).base64URLString
        let payload = Data("{\"exp\":\(Int(exp)),\"sub\":\"a@b.c\"}".utf8).base64URLString
        return "\(header).\(payload).signature"
    }

    func testReadsClaims() {
        let claims = JWT.claims(from: token(exp: 1_800_000_000))
        XCTAssertEqual(claims?.sub, "a@b.c")
        XCTAssertEqual(claims?.exp, 1_800_000_000)
    }

    func testExpiry() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertFalse(JWT.isExpired(token(exp: 1_700_003_600), now: now))
        XCTAssertTrue(JWT.isExpired(token(exp: 1_699_996_400), now: now))
        // 30 seconds left is inside the 60 second leeway.
        XCTAssertTrue(JWT.isExpired(token(exp: 1_700_000_030), now: now))
    }

    func testMalformedTokenIsExpired() {
        XCTAssertNil(JWT.claims(from: "abc.def"))
        XCTAssertTrue(JWT.isExpired("abc.def"))
    }
}

private extension Data {
    var base64URLString: String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
