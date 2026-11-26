import XCTest
@testable import LadePilot

@MainActor
final class InvoiceShareBuilderTests: XCTestCase {
    private let decoder = APIClient.makeDecoder()

    func testMetadataJSONContainsInvoiceData() throws {
        let data = try InvoiceShareBuilder.metadataJSON(
            invoices: [try invoice()],
            generatedAt: Date(timeIntervalSince1970: 0)
        )
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

        XCTAssertEqual(root["app"] as? String, "LadePilot")
        XCTAssertEqual(root["source"] as? String, "Amplicity")
        XCTAssertEqual(root["invoiceCount"] as? Int, 1)
        XCTAssertEqual(root["totalSum"] as? Double, 6.69)
        XCTAssertEqual(root["currency"] as? String, "EUR")
        XCTAssertEqual(root["generatedAt"] as? String, "1970-01-01T00:00:00.000Z")

        let entries = try XCTUnwrap(root["invoices"] as? [[String: Any]])
        let entry = try XCTUnwrap(entries.first)
        XCTAssertEqual(entry["reference"] as? String, "TEST-INST-12345")
        XCTAssertEqual(entry["description"] as? String, "Charge; \"Test\"")
        XCTAssertEqual(entry["quantityKWh"] as? Double, 16.258)
        XCTAssertEqual(entry["pricePerKWh"] as? Double, 0.39)
        XCTAssertEqual(entry["startFee"] as? Double, 0.35)
        XCTAssertEqual(entry["total"] as? Double, 6.69)
        XCTAssertEqual(entry["currency"] as? String, "EUR")
        XCTAssertEqual(entry["paid"] as? Bool, true)
        XCTAssertEqual(entry["paymentId"] as? String, "pi_test")
    }

    func testFileNameSanitizesReference() throws {
        XCTAssertEqual(
            InvoiceShareBuilder.fileName(for: try invoice()),
            "Rechnung-TEST-INST-12345.pdf"
        )

        let unsafe = try invoice(serial: "TEST/INST 1", id: 7)
        let name = InvoiceShareBuilder.fileName(for: unsafe)
        XCTAssertFalse(name.contains("/"))
        XCTAssertFalse(name.contains(" "))
    }

    private func invoice(serial: String = "TEST-INST", id: Int = 12345) throws -> Invoice {
        let json = #"""
        {
          "id": \#(id),
          "createDate": "2026-11-26T13:48:04.451+00:00",
          "serial": "\#(serial)",
          "description": "Charge; \"Test\"",
          "currency": "EUR",
          "total": 6.69,
          "paid": true,
          "vatPercentage": 20.0,
          "quantity": 16.258,
          "price": 0.39,
          "startFee": 0.35,
          "parking": 0.0,
          "discount": 0.0,
          "sessionStartDate": "2026-11-26T06:46:08.053+00:00",
          "sessionEndDate": "2026-11-26T13:47:37.950+00:00",
          "paymentId": "pi_test"
        }
        """#
        return try decoder.decode(Invoice.self, from: Data(json.utf8))
    }
}
