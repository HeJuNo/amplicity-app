import SwiftUI
import QuickLook

struct InvoiceDetailScreen: View {
    let invoice: Invoice

    @Environment(AppEnvironment.self) private var env
    @State private var pdfURL: URL?
    @State private var isLoadingPDF = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                LabeledContent("Betrag", value: Format.currency(invoice.total, code: invoice.currency ?? "EUR"))
                LabeledContent("Status", value: invoice.isPaid ? "Bezahlt" : "Offen")
                LabeledContent("Rechnungsnummer", value: invoice.reference)
                if let date = invoice.createDate {
                    LabeledContent("Datum", value: Format.dateTime(date))
                }
            }

            if invoice.sessionStartDate != nil || invoice.sessionEndDate != nil {
                Section("Ladevorgang") {
                    if let start = invoice.sessionStartDate {
                        LabeledContent("Beginn", value: Format.dateTime(start))
                    }
                    if let end = invoice.sessionEndDate {
                        LabeledContent("Ende", value: Format.dateTime(end))
                    }
                }
            }

            Section("Aufschlüsselung") {
                if let quantity = invoice.quantity, let price = invoice.price {
                    LabeledContent("Menge", value: Format.kwh(quantity))
                    LabeledContent("Preis pro kWh", value: Format.currency(price, code: invoice.currency ?? "EUR"))
                }
                if let startFee = invoice.startFee {
                    LabeledContent("Startgebühr", value: Format.currency(startFee, code: invoice.currency ?? "EUR"))
                }
                if let parking = invoice.parking, parking != 0 {
                    LabeledContent("Parken", value: Format.currency(parking, code: invoice.currency ?? "EUR"))
                }
                if let discount = invoice.discount, discount != 0 {
                    LabeledContent("Rabatt", value: Format.currency(discount, code: invoice.currency ?? "EUR"))
                }
                if let vat = invoice.vatPercentage {
                    LabeledContent("Umsatzsteuer", value: Format.percent(vat))
                }
            }

            if let paymentID = invoice.paymentId {
                Section("Zahlung") {
                    LabeledContent("Zahlungs-ID", value: paymentID)
                }
            }

            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            Section {
                Button {
                    Task { await openPDF() }
                } label: {
                    HStack {
                        Spacer()
                        if isLoadingPDF {
                            ProgressView()
                        } else {
                            Label("Rechnung als PDF öffnen", systemImage: "doc.richtext")
                        }
                        Spacer()
                    }
                }
                .disabled(isLoadingPDF)
            }
        }
        .navigationTitle("Rechnung")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let pdfURL {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: pdfURL)
                }
            }
        }
        .quickLookPreview($pdfURL)
    }

    private func openPDF() async {
        isLoadingPDF = true
        defer { isLoadingPDF = false }
        do {
            let data = try await env.api.invoicePDF(id: invoice.id)
            let url = FileManager.default.temporaryDirectory
                .appending(path: "Rechnung-\(invoice.id).pdf")
            try data.write(to: url, options: .atomic)
            try InvoiceReceipt.appendPage(for: invoice, to: url)
            pdfURL = url
            errorMessage = nil
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}
