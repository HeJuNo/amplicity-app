import SwiftUI

struct PaymentsScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var items: [Invoice] = []
    @State private var page = 0
    @State private var totalPages = 0
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var isSelecting = false
    @State private var selected: Set<Int> = []
    @State private var isPreparingShare = false
    @State private var shareError: String?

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
                        systemImage: "creditcard",
                        description: Text("Bezahlte und offene Ladevorgänge erscheinen hier.")
                    )
                } else {
                    ForEach(items) { invoice in
                        if isSelecting {
                            Button {
                                toggleSelection(invoice)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: selected.contains(invoice.id) ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(
                                            selected.contains(invoice.id) ? Color.accentColor : .secondary
                                        )
                                    PaymentRow(invoice: invoice)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(
                                selected.contains(invoice.id) ? .isSelected : AccessibilityTraits()
                            )
                            .accessibilityIdentifier("payments.row")
                        } else {
                            NavigationLink {
                                InvoiceDetailScreen(invoice: invoice)
                            } label: {
                                PaymentRow(invoice: invoice)
                            }
                            .accessibilityIdentifier("payments.row")
                        }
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
            .overlay {
                if isPreparingShare {
                    ZStack {
                        Color.black.opacity(0.15)
                            .ignoresSafeArea()
                        ProgressView("Rechnungen werden vorbereitet …")
                            .padding(18)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .navigationTitle("Rechnungen")
            .toolbar {
                if isSelecting {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Abbrechen") {
                            cancelSelection()
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            Task { await shareSelected() }
                        } label: {
                            Label(
                                selected.isEmpty ? "Teilen" : "Teilen (\(selected.count))",
                                systemImage: "square.and.arrow.up"
                            )
                        }
                        .disabled(selected.isEmpty || isPreparingShare)
                        .accessibilityIdentifier("payments.share")
                    }
                } else {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Auswählen") {
                            isSelecting = true
                        }
                        .disabled(items.isEmpty)
                        .accessibilityIdentifier("payments.select")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        AccountMenu()
                    }
                }
            }
            .refreshable { await load(page: 0) }
            .task {
                if items.isEmpty {
                    await load(page: 0)
                }
            }
            .alert("Teilen nicht möglich", isPresented: Binding(
                get: { shareError != nil },
                set: { if !$0 { shareError = nil } }
            )) {
                Button("OK", role: .cancel) { shareError = nil }
            } message: {
                Text(shareError ?? "")
            }
        }
    }

    private func load(page requestedPage: Int) async {
        Log.share.info("payments load: page=\(requestedPage)")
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
            Log.share.info("payments loaded: page=\(page)/\(totalPages) items=\(items.count)")
        } catch {
            Log.share.error("payments load failed: \(Log.describe(error))")
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func toggleSelection(_ invoice: Invoice) {
        if selected.contains(invoice.id) {
            selected.remove(invoice.id)
        } else {
            selected.insert(invoice.id)
        }
    }

    private func cancelSelection() {
        isSelecting = false
        selected.removeAll()
    }

    private func shareSelected() async {
        let chosen = items.filter { selected.contains($0.id) }
        guard !chosen.isEmpty else { return }
        Log.share.info("payments share: invoices=\(chosen.map(\.id))")

        isPreparingShare = true
        defer { isPreparingShare = false }

        do {
            let package = try await InvoiceShareBuilder.build(invoices: chosen, api: env.api)
            Log.share.info("payments share: files=\(package.fileURLs.count)")
            let presented = SharePresenter.present(
                items: package.fileURLs,
                subject: package.subject
            ) {
                try? FileManager.default.removeItem(at: package.directory)
            }

            if presented {
                isSelecting = false
                selected.removeAll()
            } else {
                Log.share.error("payments share: share sheet could not be presented")
                try? FileManager.default.removeItem(at: package.directory)
                shareError = "Die Teilen-Ansicht konnte nicht geöffnet werden."
            }
        } catch {
            Log.share.error("payments share failed: \(Log.describe(error))")
            shareError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

private struct PaymentRow: View {
    let invoice: Invoice

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)

                if let date = invoice.createDate ?? invoice.sessionStartDate {
                    Text(Format.dateTime(date))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let paymentID = invoice.paymentId {
                    Text(paymentID)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 4) {
                Text(invoice.isPaid ? "Bezahlt" : "Offen")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(statusColor.opacity(0.15), in: Capsule())
                    .foregroundStyle(.primary)

                Text(Format.currency(invoice.total, code: invoice.currency ?? "EUR"))
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var statusColor: Color {
        invoice.isPaid ? .green : .orange
    }

    private var title: String {
        guard let description = invoice.description else { return "Ladevorgang" }
        let parts = description.split(separator: " ")
        if let index = parts.firstIndex(where: {
            String($0).caseInsensitiveCompare("device") == .orderedSame
        }),
           parts.indices.contains(index + 1) {
            return "Ladevorgang \(parts[index + 1])"
        }
        return "Ladevorgang"
    }
}
