import SwiftUI

struct DeviceSheet: View {
    let device: MapDevice
    let onCharge: (String) -> Void

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    @State private var details: DeviceMapDetails?
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(deviceTitle)
                            .font(.headline)
                        Text("Ladepunkt-ID: \(device.deviceId)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if let address = device.deviceAddress, !address.isEmpty {
                            Text(address)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        if let power = device.devicePower, !power.isEmpty {
                            Label("\(power) kW", systemImage: "bolt")
                                .font(.subheadline)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if isLoading {
                    Section {
                        HStack {
                            Spacer()
                            ProgressView()
                            Spacer()
                        }
                    }
                } else if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                        Button("Erneut laden") {
                            Task { await load() }
                        }
                    }
                } else if let details {
                    Section("Preise") {
                        if let price = details.pricePerKwh {
                            LabeledContent("Pro kWh", value: Format.currency(
                                price,
                                code: details.deviceCurrency ?? "EUR"
                            ))
                        }
                        if let fee = details.startFee {
                            LabeledContent("Startgebühr", value: Format.currency(
                                fee,
                                code: details.deviceCurrency ?? "EUR"
                            ))
                        }
                    }

                    Section("Stecker") {
                        if let connectors = details.connectors, !connectors.isEmpty {
                            ForEach(connectors) { connector in
                                HStack(alignment: .top, spacing: 10) {
                                    Circle()
                                        .fill(StatusDescription.color(connector.status))
                                        .frame(width: 8, height: 8)
                                        .padding(.top, 5)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(deviceTitle)
                                            .font(.subheadline.weight(.semibold))
                                        Text("Stecker \(connector.connectorId)" + (connector.evseId.map { " · \($0)" } ?? ""))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        Text(StatusDescription.label(connector.status))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button("Laden") {
                                        start(connectorID: connector.connectorId)
                                    }
                                    .buttonStyle(.bordered)
                                    .accessibilityLabel("Laden an Stecker \(connector.connectorId)")
                                    .disabled(!StatusDescription.isAvailable(connector.status))
                                }
                            }
                        } else {
                            Text("Keine Steckerinformationen verfügbar.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    Button {
                        start(connectorID: nil)
                    } label: {
                        Label("Ladung starten", systemImage: "bolt.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canStartDefaultConnector)
                }
            }
            .navigationTitle(deviceTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen") { dismiss() }
                }
            }
            .task { await load() }
        }
        .presentationDetents([.medium, .large])
    }

    private var deviceTitle: String {
        let name = device.deviceName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? device.deviceId : name
    }

    /// The bare device id starts connector 1; without connector data, let the backend decide.
    private var canStartDefaultConnector: Bool {
        guard let connector = details?.connectors?.first(where: { $0.connectorId == 1 }) else {
            return true
        }
        return StatusDescription.isAvailable(connector.status)
    }

    private func start(connectorID: Int?) {
        let fullID = connectorID.map { "\(device.deviceId)-\($0)" } ?? device.deviceId
        Log.map.info("device sheet: start \(fullID)")
        onCharge(fullID)
        dismiss()
    }

    private func load() async {
        Log.map.info("device sheet: load details for \(device.deviceId)")
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let details = try await env.api.deviceMapDetails(id: device.deviceId)
            self.details = details
            let connectors = details.connectors ?? []
            Log.map.info(
                "device sheet: \(connectors.count) connectors " +
                connectors.map { "\($0.connectorId)=\($0.status ?? "-")" }.joined(separator: ",")
            )
        } catch {
            Log.map.error("device sheet: details failed for \(device.deviceId): \(Log.describe(error))")
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}
