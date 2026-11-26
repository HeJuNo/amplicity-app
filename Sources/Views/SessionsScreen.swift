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

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(session.deviceId + (session.connectorId.map { " · Stecker \($0)" } ?? ""))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                StatusBadge(status: session.lastStatus)
            }

            if let start = session.chargeStartDate {
                Text(Format.dateTime(start))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                if let energy = session.consumptionValue {
                    Label(Format.energyKWh(energy), systemImage: "bolt")
                }
                if let start = session.chargeStartDate {
                    Label(Format.duration(from: start, to: session.chargeEndDate), systemImage: "clock")
                }
                Spacer()
                Text(Format.currency(session.total, code: session.currency ?? "EUR"))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}
