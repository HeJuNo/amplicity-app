import Foundation
import XCTest
@testable import LadePilot

final class DebugLogTests: XCTestCase {
    private func makeDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("DebugLogTests-\(UUID().uuidString)", isDirectory: true)
    }

    func testWritesAndExportsSingleLineEntries() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let log = DebugLog(directory: directory)

        log.write(level: "INFO", category: "test", message: "hello\nworld")

        let urls = log.exportURLs()
        XCTAssertEqual(urls.count, 1)
        let text = try String(contentsOf: urls[0], encoding: .utf8)
        XCTAssertTrue(text.contains("[INFO] [test] hello | world"))
    }

    func testRotatesAtSizeLimit() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let log = DebugLog(directory: directory, maxBytes: 40)

        log.write(level: "INFO", category: "test", message: String(repeating: "a", count: 50))
        log.write(level: "INFO", category: "test", message: "second line")

        let urls = log.exportURLs()
        XCTAssertEqual(urls.count, 2)
        let old = try String(contentsOf: urls[0], encoding: .utf8)
        let current = try String(contentsOf: urls[1], encoding: .utf8)
        XCTAssertTrue(old.contains("aaaa"))
        XCTAssertTrue(current.contains("second line"))
    }
}
