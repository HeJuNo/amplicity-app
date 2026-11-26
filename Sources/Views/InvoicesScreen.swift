import SwiftUI

struct InvoicesScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var items: [Invoice] = []
    @State private var page = 0
    @State private var totalPages = 0
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                        Button("Erneut laden") {
                            Task { await load(page: 0) }
                        }
                    }
                }

                if items.isEmpty && !isLoading && errorMessage == nil {
                    ContentUnavailableView(
                        "Noch keine Rechnungen",
                        systemImage: "doc.text",
                        description: Text("Abrechnungen erscheinen hier, sobald sie erstellt wurden.")
                    )
                } else {
                    ForEach(items) { invoice in
                        NavigationLink {
                            InvoiceDetailScreen(invoice: invoice)
                        } label: {
                            InvoiceRow(invoice: invoice)
                        }
                        .accessibilityIdentifier("invoices.row")
                    }

                    if let next = Paging.nextPage(current: page, totalPages: totalPages) {
                        Section {
                            Button {
                                Task { await load(page: next) }
                            } label: {
                                HStack {
                                    Spacer()
                                    if isLoading {
                                        ProgressView()
                                    } else {
                                        Text("Mehr laden")
                                    }
                                    Spacer()
                                }
                            }
                        }
                    }
                }
            }
            .overlay {
                if isLoading && items.isEmpty {
                    ProgressView()
                }
            }
            .navigationTitle("Rechnungen")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    AccountMenu()
                }
            }
            .refreshable { await load(page: 0) }
            .task {
                if items.isEmpty {
                    await load(page: 0)
                }
            }
        }
    }

    private func load(page requestedPage: Int) async {
        isLoading = true
        defer { isLoading = false }
        do {
            let response = try await env.api.invoices(page: requestedPage)
            if requestedPage == 0 {
                items = response.data
            } else {
                items.append(contentsOf: response.data)
            }
            page = response.pageNumber
            totalPages = response.totalPages
            errorMessage = nil
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

private struct InvoiceRow: View {
    let invoice: Invoice

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(invoice.description ?? "Ladevorgang")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text(Format.currency(invoice.total, code: invoice.currency ?? "EUR"))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }

            HStack {
                if let date = invoice.createDate {
                    Text(Format.dateTime(date))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(invoice.isPaid ? "Bezahlt" : "Offen")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        (invoice.isPaid ? Color.green : Color.orange).opacity(0.15),
                        in: Capsule()
                    )
                    .foregroundStyle(invoice.isPaid ? .green : .orange)
            }
        }
        .padding(.vertical, 3)
    }
}
