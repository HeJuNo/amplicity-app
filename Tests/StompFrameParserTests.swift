import Foundation
import XCTest
@testable import LadePilot

@MainActor
final class StompFrameParserTests: XCTestCase {
    func testParsesMessageFrameAndIgnoresHeartbeat() {
        var parser = StompFrameParser()
        parser.append(Data("\nMESSAGE\ndestination:/topic/s1\n\n{\"status\":\"CHARGING\"}\0".utf8))

        XCTAssertEqual(
            parser.next(),
            StompFrame(
                command: "MESSAGE",
                headers: ["destination": "/topic/s1"],
                body: #"{"status":"CHARGING"}"#
            )
        )
        XCTAssertNil(parser.next())
    }

    func testFrameSplitAcrossChunks() {
        var parser = StompFrameParser()
        parser.append(Data("CONNECTED\nversion:1.2\n\n".utf8))
        XCTAssertNil(parser.next())
        parser.append(Data("\0".utf8))

        XCTAssertEqual(
            parser.next(),
            StompFrame(command: "CONNECTED", headers: ["version": "1.2"], body: "")
        )
    }

    func testBodyKeepsNewlines() {
        var parser = StompFrameParser()
        parser.append(Data("MESSAGE\ndestination:/t\n\n{\"x\":\n1}\0".utf8))

        XCTAssertEqual(parser.next()?.body, "{\"x\":\n1}")
    }

    func testParsesMultipleFrames() {
        var parser = StompFrameParser()
        parser.append(Data("MESSAGE\n\nA\0MESSAGE\n\nB\0".utf8))

        XCTAssertEqual(parser.next()?.body, "A")
        XCTAssertEqual(parser.next()?.body, "B")
        XCTAssertNil(parser.next())
    }

    func testHandlesCRLF() {
        var parser = StompFrameParser()
        parser.append(Data("CONNECTED\r\nversion:1.2\r\n\r\n\0".utf8))
        XCTAssertEqual(parser.next()?.headers["version"], "1.2")
    }
}
