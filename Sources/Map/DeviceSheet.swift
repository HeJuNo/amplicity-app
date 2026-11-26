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
                        Text(device.deviceName ?? device.deviceId)
                            .font(.headline)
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
                                HStack {
                                    Circle()
                                        .fill(StatusDescription.color(connector.status))
                                        .frame(width: 8, height: 8)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Stecker \(connector.connectorId)")
                                        Text(StatusDescription.label(connector.status))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button("Laden") {
                                        start(connectorID: connector.connectorId)
                                    }
                                    .buttonStyle(.bordered)
                                    .disabled(connector.status == "CHARGING" || connector.status == "FAULTED")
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
                }
            }
            .navigationTitle("Ladepunkt")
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

    private func start(connectorID: Int?) {
        let fullID = connectorID.map { "\(device.deviceId)-\($0)" } ?? device.deviceId
        onCharge(fullID)
        dismiss()
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            details = try await env.api.deviceMapDetails(id: device.deviceId)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}
