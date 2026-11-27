import SwiftUI

struct ChargeScreen: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    let deviceID: String
    var resume: Bool = false

    @State private var preauthorize = true
    @State private var kwh = 10.0
    @State private var acceptedTerms = false
    @State private var showStopConfirmation = false

    private var charge: ChargeStore { env.charge }

    var body: some View {
        NavigationStack {
            Group {
                switch charge.phase {
                case .idle, .loading:
                    loadingView
                case .ready, .paying, .starting:
                    readyView
                case .charging:
                    chargingView
                case .finished:
                    finishedView
                case let .authorizedForTest(intentID):
                    authorizedTestView(intentID)
                case let .failed(message):
                    failedView(message)
                }
            }
            .navigationTitle("Laden")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen") { close() }
                        .disabled(charge.phase == .paying || charge.phase == .starting)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await charge.load(deviceID: deviceID) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("Status aktualisieren")
                    .disabled(!canRefresh)
                }
            }
            .task { await setup() }
            .onDisappear {
                if shouldResetOnClose {
                    charge.reset()
                }
            }
            .confirmationDialog("Ladevorgang stoppen?", isPresented: $showStopConfirmation) {
                Button("Stoppen", role: .destructive) {
                    Task { await charge.stop() }
                }
            } message: {
                Text("Die Ladung wird am Ladepunkt beendet.")
            }
        }
    }

    private var loadingView: some View {
        VStack(spacing: 16) {
            if charge.phase == .idle {
                ContentUnavailableView(
                    "Keine aktive Ladung",
                    systemImage: "bolt.slash",
                    description: Text("Der Ladevorgang ist bereits beendet.")
                )
            } else {
                ProgressView("Ladepunkt wird geladen …")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var readyView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let device = charge.device {
                    deviceHeader(device)

                    if charge.isAuthorizationTest {
                        Label(
                            "Testmodus: Die Karte wird echt autorisiert, aber es wird kein Ladevorgang gestartet.",
                            systemImage: "testtube.2"
                        )
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    }

                    if let status = charge.connectorStatus, !charge.isConnectorAvailable {
                        Label(
                            "Dieser Ladepunkt ist derzeit nicht verfügbar (\(StatusDescription.label(status))).",
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    }

                    priceCard(device)

                    paymentCard(device)

                    termsCard

                    Button {
                        Task {
                            if preauthorize, device.preauthorizeAmount != nil {
                                await charge.start(preauthorize: true)
                            } else {
                                await charge.start(kwh: kwh)
                            }
                        }
                    } label: {
                        HStack {
                            if charge.isLoading {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Image(systemName: "bolt.fill")
                            }
                            Text(startButtonTitle(device))
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!acceptedTerms || charge.isLoading || !charge.isConnectorAvailable)
                    .accessibilityIdentifier("charge.start")

                    if let error = charge.errorMessage {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 60)
                }
            }
            .padding()
        }
        .overlay {
            if charge.phase == .paying || charge.phase == .starting {
                ZStack {
                    Color.black.opacity(0.15).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView()
                        Text(charge.phase == .paying ? "Zahlung wird vorbereitet …" : "Ladung wird gestartet …")
                            .font(.footnote)
                    }
                    .padding(20)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
    }

    private func deviceHeader(_ device: DeviceInfo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(device.deviceName ?? device.deviceId)
                    .font(.title3.bold())
                Spacer()
                StatusBadge(status: charge.connectorStatus ?? device.deviceStatus)
            }
            if let address = device.deviceAddress, !address.isEmpty {
                Text(address)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Text("\(device.devicePower ?? "–") kW · \(charge.connectionID ?? device.deviceId)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func priceCard(_ device: DeviceInfo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if device.maxPricePerKwh > 0 {
                HStack {
                    Text("Pro kWh")
                    Spacer()
                    Text(Format.currency(device.maxPricePerKwh, code: device.operatingCurrency ?? "EUR"))
                        .monospacedDigit()
                }
            }
            if let fee = device.startFee {
                HStack {
                    Text("Startgebühr")
                    Spacer()
                    Text(Format.currency(fee, code: device.operatingCurrency ?? "EUR"))
                        .monospacedDigit()
                }
            }
            if device.preauthorizeAmount != nil {
                Text("Höchstbetrag — Restguthaben wird erstattet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
        .padding(14)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
    }

    private func paymentCard(_ device: DeviceInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Zahlung")
                .font(.headline)

            if !charge.cards.isEmpty {
                ForEach(charge.cards) { card in
                    HStack {
                        Image(systemName: "creditcard")
                            .foregroundStyle(.secondary)
                        Text(card.displayName)
                        Spacer()
                        if let month = card.expMonth, let year = card.expYear {
                            Text(String(format: "%02d/%02d", month, year % 100))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Text("Hinterlegte Karten können für Ladungen derzeit nicht direkt verwendet werden. Die Zahlung erfolgt über Stripe.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Du zahlst beim Start mit einer Karte über Stripe.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if device.preauthorizeAmount != nil {
                Toggle(isOn: $preauthorize) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Vorautorisierung")
                        Text(Format.currency(device.preauthorizationTotal, code: device.operatingCurrency ?? "EUR"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if !preauthorize || device.preauthorizeAmount == nil {
                Stepper(value: $kwh, in: 1...100, step: 1) {
                    HStack {
                        Text("Menge")
                        Spacer()
                        Text(Format.kwh(kwh))
                            .monospacedDigit()
                    }
                }
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
    }

    private var termsCard: some View {
        Toggle(isOn: $acceptedTerms) {
            Text("Ich habe die [Nutzungsbedingungen](\(Config.termsURL.absoluteString)) gelesen und akzeptiere sie.")
                .font(.footnote)
        }
        .accessibilityIdentifier("charge.terms")
    }

    private func startButtonTitle(_ device: DeviceInfo) -> String {
        if !charge.isConnectorAvailable {
            return "Ladepunkt nicht verfügbar"
        }
        if charge.isAuthorizationTest {
            return "Zahlung autorisieren (Test)"
        }
        if preauthorize, device.preauthorizeAmount != nil {
            return "Laden starten · ca. \(Format.currency(device.preauthorizationTotal, code: device.operatingCurrency ?? "EUR"))"
        }
        return "Laden starten · ca. \(Format.currency(device.estimatedCost(units: kwh), code: device.operatingCurrency ?? "EUR"))"
    }

    private var chargingView: some View {
        VStack(spacing: 20) {
            Spacer()

            ZStack {
                Circle()
                    .stroke(.quaternary, lineWidth: 14)
                Circle()
                    .trim(from: 0, to: min(max((charge.progress?.overallProgressPercentage ?? 0) / 100, 0), 1))
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 4) {
                    Text(Format.percent(charge.progress?.overallProgressPercentage ?? 0))
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    if let kwh = charge.progress?.progressInKwh {
                        Text(Format.kwh(kwh))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(width: 220, height: 220)

            StatusBadge(status: charge.progress?.status)

            if let device = charge.device {
                Text(device.deviceName ?? device.deviceId)
                    .font(.headline)
            }

            if let start = charge.activeSession?.startedAt {
                Text("Seit \(Format.duration(from: start, to: nil))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if charge.progress == nil {
                Text("Warte auf Fortschritt vom Ladepunkt …")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if let error = charge.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }

            Button(role: .destructive) {
                showStopConfirmation = true
            } label: {
                HStack {
                    if charge.isStopping { ProgressView() }
                    Text(charge.isStopping ? "Wird beendet …" : "Ladevorgang stoppen")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
            .buttonStyle(.bordered)
            .disabled(charge.isStopping)
        }
        .padding(24)
    }

    private var finishedView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.green)
            Text("Ladevorgang beendet")
                .font(.title3.bold())
            if let kwh = charge.progress?.progressInKwh {
                Text(Format.kwh(kwh))
                    .foregroundStyle(.secondary)
            }
            Text("Die Abrechnung erscheint unter Rechnungen.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Fertig") {
                charge.reset()
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 24)
        }
    }

    private func authorizedTestView(_ intentID: String) -> some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 64))
                .foregroundStyle(.green)
            Text("Zahlung autorisiert")
                .font(.title3.bold())
            Text("Testmodus: Es wurde kein Ladevorgang gestartet.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Text(intentID)
                .font(.caption.monospaced())
                .textSelection(.enabled)
                .padding(8)
                .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
            Text("Die Vorautorisierung bleibt bestehen, bis sie bei Stripe/Amplicity freigegeben wird oder abläuft.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Spacer()
            Button("Fertig") {
                charge.reset()
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 24)
        }
        .padding(24)
    }

    private func failedView(_ message: String) -> some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 52))
                .foregroundStyle(.orange)
            Text(message)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Button("Erneut versuchen") {
                Task { await charge.load(deviceID: deviceID) }
            }
            .buttonStyle(.borderedProminent)
            Button("Schließen") { dismiss() }
            Spacer()
        }
    }

    private func setup() async {
        if resume {
            if charge.phase != .charging {
                await charge.resumeIfNeeded()
            }
            return
        }
        if charge.phase == .charging, charge.activeSession != nil {
            return
        }
        if charge.phase == .finished {
            charge.reset()
        }
        await charge.load(deviceID: deviceID)
    }

    private var canRefresh: Bool {
        switch charge.phase {
        case .ready, .failed(_):
            true
        default:
            false
        }
    }

    private var shouldResetOnClose: Bool {
        if case .finished = charge.phase { return true }
        if case .authorizedForTest(_) = charge.phase { return true }
        return false
    }

    private func close() {
        if shouldResetOnClose {
            charge.reset()
        }
        dismiss()
    }
}
