import SwiftUI

struct SessionsScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var items: [ChargeSession] = []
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
                        "Noch keine Ladevorgänge",
                        systemImage: "bolt.horizontal",
                        description: Text("Sobald du lädst, erscheint der Vorgang hier.")
                    )
                } else {
                    ForEach(items) { session in
                        SessionRow(session: session)
                            .accessibilityIdentifier("sessions.row")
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
            .navigationTitle("Ladevorgänge")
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
            let response = try await env.api.sessions(page: requestedPage)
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

private struct SessionRow: View {
    let session: ChargeSession
    @ScaledMetric(relativeTo: .body) private var amountColumnWidth: CGFloat = 130

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(session.deviceId + (session.connectorId.map { " · Stecker \($0)" } ?? ""))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)

                if let start = session.chargeStartDate {
                    Text(Format.dateTime(start))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                HStack(spacing: 16) {
                    if let energy = session.consumptionValue {
                        metric(icon: "bolt", text: Format.energyKWh(energy))
                    }
                    if let start = session.chargeStartDate {
                        metric(icon: "clock", text: Format.duration(from: start, to: session.chargeEndDate))
                    }
                }
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 4) {
                StatusBadge(status: session.lastStatus)
                amount
            }
            .frame(width: amountColumnWidth, alignment: .trailing)
        }
        .padding(.vertical, 6)
    }

    private var amount: some View {
        ViewThatFits(in: .horizontal) {
            amountText(.largeTitle)
            amountText(.title)
            amountText(.title2)
            amountText(.title3)
            amountText(.headline)
        }
    }

    private func amountText(_ font: Font) -> some View {
        Text(Format.currency(session.total, code: session.currency ?? "EUR"))
            .font(font.weight(.semibold))
            .monospacedDigit()
            .lineLimit(1)
    }

    private func metric(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption2)
                .frame(width: 12, alignment: .center)
            Text(text)
                .font(.caption)
                .monospacedDigit()
                .lineLimit(1)
        }
    }
}
