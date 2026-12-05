import CoreImage
import PDFKit
import UIKit

/// Appends a generated "Ladebeleg" page with QR code to shared invoice PDFs.
enum InvoiceReceipt {
    enum ReceiptError: LocalizedError {
        case invalidPDF
        case writeFailed

        var errorDescription: String? {
            switch self {
            case .invalidPDF: "Die Rechnungs-PDF konnte nicht verarbeitet werden."
            case .writeFailed: "Die Rechnungs-PDF konnte nicht gespeichert werden."
            }
        }
    }

    /// Appends the receipt page to the PDF at `url` (the temporary share copy).
    static func appendPage(for invoice: Invoice, to url: URL) throws {
        guard let document = PDFDocument(url: url) else { throw ReceiptError.invalidPDF }
        guard let receipt = PDFDocument(data: pageData(for: invoice)),
              let page = receipt.page(at: 0) else { throw ReceiptError.invalidPDF }
        document.insert(page, at: document.pageCount)
        guard document.write(to: url) else { throw ReceiptError.writeFailed }
    }

    /// JSON encoded into the QR code. Keys are stable; bump `v` when they change.
    static func qrPayloadData(for invoice: Invoice) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(Payload(invoice))
    }

    static func pageData(for invoice: Invoice) -> Data {
        let pageRect = CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format(for: invoice))

        return renderer.pdfData { context in
            context.beginPage()
            context.cgContext.setFillColor(UIColor.white.cgColor)
            context.cgContext.fill(pageRect)

            draw("Ladebeleg", at: CGPoint(x: 40, y: 40),
                 font: .systemFont(ofSize: 24, weight: .bold), width: 515)
            draw("Anlage zur Rechnung \(invoice.reference) – erzeugt von LadePilot",
                 at: CGPoint(x: 40, y: 74), font: .systemFont(ofSize: 10),
                 color: .darkGray, width: 515)

            if let qr = qrImage(for: try? qrPayloadData(for: invoice)) {
                qr.draw(in: CGRect(x: 187.5, y: 110, width: 220, height: 220))
            }
            draw("QR-Code enthält die Rechnungsdaten als JSON (Format v1).",
                 at: CGPoint(x: 40, y: 338), font: .systemFont(ofSize: 9),
                 color: .darkGray, width: 515, alignment: .center)

            var y: CGFloat = 370
            for row in rows(for: invoice) {
                draw(row.label, at: CGPoint(x: 40, y: y),
                     font: .systemFont(ofSize: 10, weight: .semibold), width: 160)
                draw(row.value, at: CGPoint(x: 210, y: y),
                     font: .systemFont(ofSize: 10), width: 345)
                y += 20
            }

            draw("Diese Seite wurde von LadePilot erzeugt und ist nicht Bestandteil der Originalrechnung.",
                 at: CGPoint(x: 40, y: 790), font: .systemFont(ofSize: 9),
                 color: .darkGray, width: 515)
        }
    }

    private struct Row {
        let label: String
        let value: String
    }

    private static func rows(for invoice: Invoice) -> [Row] {
        let currency = invoice.currency ?? "EUR"
        func money(_ value: Double?) -> String {
            value.map { Format.currency($0, code: currency) } ?? "–"
        }

        var rows = [
            Row(label: "Rechnungsnummer", value: invoice.reference),
            Row(label: "Rechnungs-ID", value: "\(invoice.id)"),
            Row(label: "Rechnungsdatum", value: invoice.createDate.map(Format.dateTime) ?? "–"),
            Row(label: "Beschreibung", value: invoice.description ?? "–"),
            Row(label: "Ladebeginn", value: invoice.sessionStartDate.map(Format.dateTime) ?? "–"),
            Row(label: "Ladeende", value: invoice.sessionEndDate.map(Format.dateTime) ?? "–"),
            Row(label: "Menge", value: invoice.quantity.map(Format.kwh) ?? "–"),
            Row(label: "Preis pro kWh", value: money(invoice.price)),
            Row(label: "Gebühr", value: money(invoice.fee)),
            Row(label: "Startgebühr", value: money(invoice.startFee)),
            Row(label: "Parken", value: money(invoice.parking)),
            Row(label: "Rabatt", value: money(invoice.discount)),
            Row(label: "Mindestgebühr", value: money(invoice.minimumTransactionFee)),
            Row(label: "Umsatzsteuer", value: invoice.vatPercentage.map(Format.percent) ?? "–"),
            Row(label: "Betrag", value: Format.currency(invoice.total, code: currency)),
            Row(label: "Bezahlt", value: invoice.isPaid ? "Ja" : "Nein"),
            Row(label: "Zahlungs-ID", value: invoice.paymentId ?? "–"),
        ]
        if let customer = customerName(invoice.to) {
            rows.append(Row(label: "Kunde", value: customer))
        }
        return rows
    }

    private static func customerName(_ party: InvoiceParty?) -> String? {
        guard let party else { return nil }
        let company = party.companyName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !company.isEmpty { return company }
        let person = [party.firstName, party.lastName]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return person.isEmpty ? nil : person
    }

    private static func qrImage(for data: Data?) -> UIImage? {
        guard let data,
              let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 16, y: 16))
        guard let cgImage = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    private static func draw(
        _ text: String,
        at point: CGPoint,
        font: UIFont,
        color: UIColor = .black,
        width: CGFloat,
        alignment: NSTextAlignment = .left
    ) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        paragraph.lineBreakMode = .byTruncatingTail
        (text as NSString).draw(
            in: CGRect(x: point.x, y: point.y, width: width, height: font.lineHeight + 2),
            withAttributes: [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: paragraph,
            ]
        )
    }

    private static func format(for invoice: Invoice) -> UIGraphicsPDFRendererFormat {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: "Ladebeleg \(invoice.reference)",
            kCGPDFContextCreator as String: "LadePilot",
        ]
        return format
    }

    private struct Payload: Encodable {
        let v = 1
        let typ = "ladepilot-ladebeleg"
        let id: Int
        let rechnung: String
        let seriennummer: String?
        let beschreibung: String?
        let datum: String?
        let beginn: String?
        let ende: String?
        let kwh: Double?
        let preisProKWh: Double?
        let gebuehr: Double?
        let startgebuehr: Double?
        let parken: Double?
        let rabatt: Double?
        let mindestgebuehr: Double?
        let ustProzent: Double?
        let betrag: Double
        let waehrung: String
        let bezahlt: Bool
        let paymentId: String?
        let rechnungsIndex: Int?

        init(_ invoice: Invoice) {
            id = invoice.id
            rechnung = invoice.reference
            seriennummer = invoice.serial
            beschreibung = invoice.description
            datum = invoice.createDate.map(isoString)
            beginn = invoice.sessionStartDate.map(isoString)
            ende = invoice.sessionEndDate.map(isoString)
            kwh = invoice.quantity
            preisProKWh = invoice.price
            gebuehr = invoice.fee
            startgebuehr = invoice.startFee
            parken = invoice.parking
            rabatt = invoice.discount
            mindestgebuehr = invoice.minimumTransactionFee
            ustProzent = invoice.vatPercentage
            betrag = invoice.total
            waehrung = invoice.currency ?? "EUR"
            bezahlt = invoice.isPaid
            paymentId = invoice.paymentId
            rechnungsIndex = invoice.invoiceIndex
        }
    }

    private static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    private static func isoString(_ date: Date) -> String {
        isoFormatter.string(from: date)
    }
}
