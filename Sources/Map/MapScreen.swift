import MapKit
import SwiftUI

struct MapScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var position: MapCameraPosition = .region(MapScreen.austria)
    @State private var selected: MapDevice?
    @State private var showScanner = false
    @State private var chargeTarget: ChargeTarget?
    @State private var pendingChargeID: String?
    @State private var locationProvider = LocationProvider()
    @State private var didCenterOnUser = false
    @AppStorage("mapDefaultRadiusKM") private var defaultRadiusKM = 5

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
                UserAnnotation()

                ForEach(env.map.devices) { device in
                    Annotation("", coordinate: device.coordinate) {
                        Button {
                            selected = device
                        } label: {
                            marker(for: device)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(markerLabel(device))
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
                        Button("Erneut laden") {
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
                if ProcessInfo.processInfo.arguments.contains("-uiTestDisableLocation") {
                    Log.map.info("map: UI test location disabled")
                    if env.map.devices.isEmpty {
                        await env.map.load(region: Self.austria)
                    }
                    return
                }
                locationProvider.requestCurrentLocation()
                let deadline = Date().addingTimeInterval(3)
                while locationProvider.coordinate == nil, !locationProvider.isResolved, Date() < deadline {
                    try? await Task.sleep(for: .milliseconds(100))
                }
                if let coordinate = locationProvider.coordinate {
                    centerOnUser(coordinate)
                } else if env.map.devices.isEmpty {
                    Log.map.info("map: no user location, loading Austria fallback")
                    await env.map.load(region: Self.austria)
                }
            }
            .onChange(of: locationProvider.coordinate?.latitude) { _, _ in
                centerOnUserIfReady()
            }
            .onChange(of: locationProvider.coordinate?.longitude) { _, _ in
                centerOnUserIfReady()
            }
            .onChange(of: defaultRadiusKM) { _, _ in
                guard let coordinate = locationProvider.coordinate else { return }
                didCenterOnUser = true
                let region = regionAroundUser(coordinate)
                position = .region(region)
                Task { await env.map.load(region: region) }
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
                        Log.scanner.info("scanner found \(id)")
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

    private func centerOnUserIfReady() {
        guard let coordinate = locationProvider.coordinate else { return }
        centerOnUser(coordinate)
    }

    private func centerOnUser(_ coordinate: CLLocationCoordinate2D) {
        guard !didCenterOnUser else { return }
        didCenterOnUser = true
        Log.map.info("map: centering on user, radius=\(defaultRadiusKM) km")
        let region = regionAroundUser(coordinate)
        position = .region(region)
        Task { await env.map.load(region: region) }
    }

    private func regionAroundUser(_ coordinate: CLLocationCoordinate2D) -> MKCoordinateRegion {
        MapRegion.around(coordinate, radiusMeters: Double(defaultRadiusKM) * 1_000)
    }

    private func markerLabel(_ device: MapDevice) -> String {
        let name = device.deviceName ?? device.deviceId
        guard let power = device.devicePower, !power.isEmpty else { return name }
        return "\(name), \(power) kW"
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
