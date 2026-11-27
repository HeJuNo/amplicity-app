import AVFoundation
import SwiftUI
import VisionKit

struct ScannerScreen: View {
    let onFound: (String) -> Void
    let onCancel: () -> Void

    @State private var manualID = ""
    @State private var errorMessage: String?

    private var isCameraAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    var body: some View {
        NavigationStack {
            Group {
                if isCameraAvailable {
                    ScannerRepresentable { id in
                        onFound(id)
                    }
                    .ignoresSafeArea(edges: .bottom)
                } else {
                    manualEntry
                }
            }
            .navigationTitle("QR-Code scannen")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                Log.scanner.info("scanner: cameraAvailable=\(isCameraAvailable)")
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", action: onCancel)
                }
            }
        }
    }

    private var manualEntry: some View {
        VStack(spacing: 16) {
            Image(systemName: "qrcode.viewfinder")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)

            Text("Kamera nicht verfügbar")
                .font(.headline)

            Text("Gib die Geräte-ID vom Ladepunkt ein, zum Beispiel ATGU11-2.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if AVCaptureDevice.authorizationStatus(for: .video) == .denied {
                Text("Der Kamerazugriff ist gesperrt. Du kannst ihn in den Einstellungen erlauben.")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }

            TextField("ATGU11-2", text: $manualID)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("scanner.manualID")

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            Button("Laden") {
                if let id = QRCodeParser.deviceID(from: manualID) {
                    Log.scanner.info("scanner: manual id=\(id)")
                    onFound(id)
                } else {
                    Log.scanner.error("scanner: invalid manual id=\(Log.truncate(manualID, limit: 160))")
                    errorMessage = "Diese Geräte-ID ist ungültig."
                }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("scanner.submit")
        }
        .padding(24)
    }
}

private struct ScannerRepresentable: UIViewControllerRepresentable {
    let onFound: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: true,
            isHighlightingEnabled: true
        )
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        if !controller.isScanning {
            try? controller.startScanning()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onFound: onFound)
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private let onFound: (String) -> Void
        private var handled = false

        init(onFound: @escaping (String) -> Void) {
            self.onFound = onFound
        }

        func dataScanner(
            _ dataScanner: DataScannerViewController,
            didAdd addedItems: [RecognizedItem],
            allItems: [RecognizedItem]
        ) {
            handle(addedItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            handle([item])
        }

        private func handle(_ items: [RecognizedItem]) {
            guard !handled else { return }
            for item in items {
                guard case let .barcode(barcode) = item else { continue }
                guard let payload = barcode.payloadStringValue else {
                    Log.scanner.error("scanner: barcode has no payload")
                    continue
                }
                guard let id = QRCodeParser.deviceID(from: payload) else {
                    Log.scanner.error(
                        "scanner: invalid payload \(Log.truncate(payload, limit: 200))"
                    )
                    continue
                }
                Log.scanner.info("scanner: scanned id=\(id)")
                handled = true
                onFound(id)
                return
            }
        }
    }
}
