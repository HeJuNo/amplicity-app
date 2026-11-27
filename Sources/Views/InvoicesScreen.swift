import SwiftUI

struct InvoicesScreen: View {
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
                        systemImage: "doc.text",
                        description: Text("Abrechnungen erscheinen hier, sobald sie erstellt wurden.")
                    )
                } else {
                    ForEach(items) { invoice in
                        if isSelecting {
                            Button {
                                toggleSelection(invoice)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: selectionIcon(for: invoice))
                                        .font(.title3)
                                        .foregroundStyle(
                                            selected.contains(invoice.id) ? Color.accentColor : .secondary
                                        )
                                    InvoiceRow(invoice: invoice)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("invoices.row")
                        } else {
                            NavigationLink {
                                InvoiceDetailScreen(invoice: invoice)
                            } label: {
                                InvoiceRow(invoice: invoice)
                            }
                            .accessibilityIdentifier("invoices.row")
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
                        .accessibilityIdentifier("invoices.share")
                    }
                } else {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Auswählen") {
                            isSelecting = true
                        }
                        .disabled(items.isEmpty)
                        .accessibilityIdentifier("invoices.select")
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
                Button("OK", role: .cancel) {
                    shareError = nil
                }
            } message: {
                Text(shareError ?? "")
            }
        }
    }

    private func selectionIcon(for invoice: Invoice) -> String {
        selected.contains(invoice.id) ? "checkmark.circle.fill" : "circle"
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
        Log.share.info("invoice share: invoices=\(chosen.map(\.id))")

        isPreparingShare = true
        defer { isPreparingShare = false }

        do {
            let package = try await InvoiceShareBuilder.build(invoices: chosen, api: env.api)
            Log.share.info("invoice share: files=\(package.fileURLs.count)")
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
                Log.share.error("invoice share: share sheet could not be presented")
                try? FileManager.default.removeItem(at: package.directory)
                shareError = "Die Teilen-Ansicht konnte nicht geöffnet werden."
            }
        } catch {
            Log.share.error("invoice share failed: \(Log.describe(error))")
            shareError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func load(page requestedPage: Int) async {
        Log.share.info("invoices load: page=\(requestedPage)")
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
            Log.share.info(
                "invoices loaded: page=\(page)/\(totalPages) items=\(items.count)"
            )
        } catch {
            Log.share.error("invoices load failed: \(Log.describe(error))")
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
