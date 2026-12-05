import CoreImage
import PDFKit
import UIKit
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

    func testReceiptQRContainsInvoiceAndChargeData() throws {
        let data = try InvoiceReceipt.qrPayloadData(for: try invoice())
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

        XCTAssertEqual(root["v"] as? Int, 1)
        XCTAssertEqual(root["typ"] as? String, "ladepilot-ladebeleg")
        XCTAssertEqual(root["rechnung"] as? String, "TEST-INST-12345")
        XCTAssertEqual(root["id"] as? Int, 12345)
        XCTAssertEqual(root["kwh"] as? Double, 16.258)
        XCTAssertEqual(root["betrag"] as? Double, 6.69)
        XCTAssertEqual(root["waehrung"] as? String, "EUR")
        XCTAssertEqual(root["bezahlt"] as? Bool, true)
        XCTAssertEqual(root["paymentId"] as? String, "pi_test")
        XCTAssertEqual(root["beginn"] as? String, "2026-11-26T06:46:08Z")
        XCTAssertEqual(root["ende"] as? String, "2026-11-26T13:47:37Z")
        XCTAssertEqual(root["datum"] as? String, "2026-11-26T13:48:04Z")
    }

    func testReceiptPageIsAppendedToInvoicePDF() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "invoice-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        try Self.singlePagePDF().write(to: url)

        try InvoiceReceipt.appendPage(for: try invoice(), to: url)

        let document = try XCTUnwrap(PDFDocument(url: url))
        XCTAssertEqual(document.pageCount, 2)
        let text = try XCTUnwrap(document.page(at: 1)?.string)
        XCTAssertTrue(text.contains("Ladebeleg"))
        XCTAssertTrue(text.contains("TEST-INST-12345"))
        XCTAssertTrue(text.contains("16,26 kWh"))
    }

    func testReceiptPageQRDecodesToPayload() throws {
        let invoice = try invoice()
        let data = InvoiceReceipt.pageData(for: invoice)

        let page = try XCTUnwrap(PDFDocument(data: data)?.page(at: 0))
        let bounds = page.bounds(for: .mediaBox)
        let scale: CGFloat = 3
        let renderer = UIGraphicsImageRenderer(
            size: CGSize(width: bounds.width * scale, height: bounds.height * scale)
        )
        let image = renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: bounds.width * scale, height: bounds.height * scale))
            context.cgContext.translateBy(x: 0, y: bounds.height * scale)
            context.cgContext.scaleBy(x: scale, y: -scale)
            page.draw(with: .mediaBox, to: context.cgContext)
        }

        let ciImage = try XCTUnwrap(CIImage(image: image))
        let detector = try XCTUnwrap(CIDetector(
            ofType: CIDetectorTypeQRCode,
            context: nil,
            options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
        ))
        let features = try XCTUnwrap(detector.features(in: ciImage) as? [CIQRCodeFeature])

        XCTAssertEqual(
            features.first?.messageString,
            String(data: try InvoiceReceipt.qrPayloadData(for: invoice), encoding: .utf8)
        )
    }

    private static func singlePagePDF() -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842))
        return renderer.pdfData { context in
            context.beginPage()
            "Rechnung".draw(
                at: CGPoint(x: 40, y: 40),
                withAttributes: [.font: UIFont.systemFont(ofSize: 12)]
            )
        }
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
