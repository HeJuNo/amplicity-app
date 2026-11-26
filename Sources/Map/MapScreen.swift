import MapKit
import SwiftUI

struct MapScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var position: MapCameraPosition = .region(MapScreen.austria)
    @State private var selected: MapDevice?
    @State private var showScanner = false
    @State private var chargeTarget: ChargeTarget?
    @State private var pendingChargeID: String?

    private struct ChargeTarget: Identifiable {
        let id: String
    }

    static let austria = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 47.6, longitude: 13.7),
        span: MKCoordinateSpan(latitudeDelta: 6.0, longitudeDelta: 8.0)
    )

    var body: some View {
        NavigationStack {
            Map(position: $position) {
                ForEach(env.map.devices) { device in
                    Annotation("", coordinate: device.coordinate) {
                        Button {
                            selected = device
                        } label: {
                            marker(for: device)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(device.deviceName ?? device.deviceId)
                        .accessibilityIdentifier("map.marker")
                    }
                }
            }
            .mapStyle(.standard)
            .onMapCameraChange(frequency: .onEnd) { context in
                Task { await env.map.load(region: context.region) }
            }
            .overlay(alignment: .top) {
                if env.map.isLoading {
                    ProgressView()
                        .padding(8)
                        .background(.thinMaterial, in: Capsule())
                        .padding(.top, 8)
                }
            }
            .overlay(alignment: .bottom) {
                if let message = env.map.errorMessage {
                    HStack {
                        Text(message)
                            .font(.footnote)
                        Spacer()
                        Button("Erneut") {
                            Task { await env.map.load(region: Self.austria) }
                        }
                        .font(.footnote.bold())
                    }
                    .padding(10)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
                    .padding()
                }
            }
            .navigationTitle("Karte")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showScanner = true
                    } label: {
                        Label("QR-Code scannen", systemImage: "qrcode.viewfinder")
                    }
                    .accessibilityIdentifier("map.scan")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    AccountMenu()
                }
            }
            .task {
                if env.map.devices.isEmpty {
                    await env.map.load(region: Self.austria)
                }
            }
            .sheet(item: $selected, onDismiss: {
                if let id = pendingChargeID {
                    pendingChargeID = nil
                    chargeTarget = ChargeTarget(id: id)
                }
            }) { device in
                DeviceSheet(device: device) { fullID in
                    pendingChargeID = fullID
                    selected = nil
                }
            }
            .fullScreenCover(isPresented: $showScanner) {
                ScannerScreen(
                    onFound: { id in
                        showScanner = false
                        chargeTarget = ChargeTarget(id: id)
                    },
                    onCancel: { showScanner = false }
                )
            }
            .fullScreenCover(item: $chargeTarget) { target in
                ChargeScreen(deviceID: target.id)
            }
        }
    }

    private func marker(for device: MapDevice) -> some View {
        let power = device.powerKW ?? 11
        let color: Color = power <= 11 ? .green : (power <= 22 ? .blue : .purple)

        return Image(systemName: "bolt.fill")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(.white)
            .padding(9)
            .background(color, in: Circle())
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .shadow(radius: 3)
    }
}
