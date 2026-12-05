import Foundation

struct InvoiceSharePackage {
    let fileURLs: [URL]
    let directory: URL
    let subject: String
}

@MainActor
enum InvoiceShareBuilder {
    static func build(invoices: [Invoice], api: APIClient) async throws -> InvoiceSharePackage {
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyyMMdd-HHmmss"

        let directory = FileManager.default.temporaryDirectory
            .appending(path: "LadePilot-Rechnungen-\(stamp.string(from: Date()))", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        do {
            var files: [URL] = []
            for invoice in invoices {
                let data = try await api.invoicePDF(id: invoice.id)
                let url = directory.appending(path: fileName(for: invoice))
                try data.write(to: url, options: .atomic)
                try InvoiceReceipt.appendPage(for: invoice, to: url)
                files.append(url)
            }

            let jsonURL = directory.appending(path: "Rechnungen-Metadaten.json")
            try metadataJSON(invoices: invoices).write(to: jsonURL, options: .atomic)
            files.append(jsonURL)

            return InvoiceSharePackage(
                fileURLs: files,
                directory: directory,
                subject: "LadePilot-Rechnungen (\(invoices.count))"
            )
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    static func fileName(for invoice: Invoice) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<> ")
        let safe = invoice.reference
            .components(separatedBy: invalid)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
        return "Rechnung-\(safe).pdf"
    }

    static func metadataJSON(invoices: [Invoice], generatedAt: Date = Date()) throws -> Data {
        let entries = invoices.map { invoice in
            InvoiceMetadata.Entry(
                reference: invoice.reference,
                id: invoice.id,
                serial: invoice.serial,
                description: invoice.description,
                createDate: invoice.createDate.map(isoString),
                sessionStartDate: invoice.sessionStartDate.map(isoString),
                sessionEndDate: invoice.sessionEndDate.map(isoString),
                quantityKWh: invoice.quantity,
                pricePerKWh: invoice.price,
                fee: invoice.fee,
                startFee: invoice.startFee,
                parking: invoice.parking,
                discount: invoice.discount,
                minimumTransactionFee: invoice.minimumTransactionFee,
                vatPercentage: invoice.vatPercentage,
                total: invoice.total,
                currency: invoice.currency ?? "EUR",
                paid: invoice.isPaid,
                paymentId: invoice.paymentId,
                invoiceIndex: invoice.invoiceIndex
            )
        }

        let metadata = InvoiceMetadata(
            app: "LadePilot",
            source: "Amplicity",
            generatedAt: isoString(generatedAt),
            invoiceCount: invoices.count,
            totalSum: invoices.reduce(0) { $0 + $1.total },
            currency: invoices.first?.currency ?? "EUR",
            invoices: entries
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(metadata)
    }

    private static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static func isoString(_ date: Date) -> String {
        isoFormatter.string(from: date)
    }
}

private struct InvoiceMetadata: Encodable {
    struct Entry: Encodable {
        let reference: String
        let id: Int
        let serial: String?
        let description: String?
        let createDate: String?
        let sessionStartDate: String?
        let sessionEndDate: String?
        let quantityKWh: Double?
        let pricePerKWh: Double?
        let fee: Double?
        let startFee: Double?
        let parking: Double?
        let discount: Double?
        let minimumTransactionFee: Double?
        let vatPercentage: Double?
        let total: Double
        let currency: String
        let paid: Bool
        let paymentId: String?
        let invoiceIndex: Int?
    }

    let app: String
    let source: String
    let generatedAt: String
    let invoiceCount: Int
    let totalSum: Double
    let currency: String
    let invoices: [Entry]
}
