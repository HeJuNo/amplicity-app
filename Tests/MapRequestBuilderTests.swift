import MapKit
import XCTest
@testable import LadePilot

@MainActor
final class MapRequestBuilderTests: XCTestCase {
    func testAustriaRegionMapsToZoom5() {
        let region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 47.6, longitude: 13.7),
            span: MKCoordinateSpan(latitudeDelta: 6.0, longitudeDelta: 8.0)
        )

        let request = MapRequestBuilder.request(for: region)
        XCTAssertEqual(request.zoom, 5)
        XCTAssertEqual(request.bounds.northEast.lat, 50.6, accuracy: 0.001)
        XCTAssertEqual(request.bounds.southWest.lat, 44.6, accuracy: 0.001)
        XCTAssertEqual(request.bounds.northEast.lng, 17.7, accuracy: 0.001)
        XCTAssertEqual(request.bounds.southWest.lng, 9.7, accuracy: 0.001)
    }

    func testSmallSpanClampsToZoom18() {
        let region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 47.0, longitude: 15.0),
            span: MKCoordinateSpan(latitudeDelta: 0.0001, longitudeDelta: 0.0001)
        )
        XCTAssertEqual(MapRequestBuilder.request(for: region).zoom, 18)
    }

    func testUserRegionIsFiveKilometreRadius() {
        let coordinate = CLLocationCoordinate2D(latitude: 47.07, longitude: 15.44)
        let region = MapRegion.around(coordinate)

        XCTAssertEqual(region.center.latitude, 47.07, accuracy: 0.0001)
        XCTAssertEqual(region.center.longitude, 15.44, accuracy: 0.0001)
        XCTAssertEqual(region.span.latitudeDelta * 111, 10, accuracy: 1)
        XCTAssertEqual(MapRequestBuilder.request(for: region).zoom, 11)
    }

    func testUserRegionUsesConfiguredRadius() {
        let region = MapRegion.around(
            CLLocationCoordinate2D(latitude: 47.07, longitude: 15.44),
            radiusMeters: 10_000
        )
        XCTAssertEqual(region.span.latitudeDelta * 111, 20, accuracy: 2)
        XCTAssertEqual(MapRequestBuilder.request(for: region).zoom, 10)
    }

    func testHugeSpanClampsToZoom5() {
        let region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            span: MKCoordinateSpan(latitudeDelta: 170, longitudeDelta: 360)
        )
        XCTAssertEqual(MapRequestBuilder.request(for: region).zoom, 5)
    }

    func testLateResponseDoesNotReplaceNewerDevices() async throws {
        let loader = SlowLoader()
        let model = MapModel { request in
            await loader.load(request)
        }

        let regionA = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 47.0, longitude: 15.0),
            span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1)
        )
        let regionB = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 48.0, longitude: 16.0),
            span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)
        )

        let first = Task { await model.load(region: regionA) }
        try await Task.sleep(for: .milliseconds(100))

        let second = Task { await model.load(region: regionB) }
        await second.value
        XCTAssertEqual(model.devices.map(\.deviceId), ["FAST"])

        await loader.releaseFirst()
        await first.value
        XCTAssertEqual(model.devices.map(\.deviceId), ["FAST"])
    }
}

private actor SlowLoader {
    private var calls = 0
    private var firstContinuation: CheckedContinuation<Void, Never>?

    func load(_ request: MapRequest) async -> [MapDevice] {
        calls += 1
        if calls == 1 {
            await withCheckedContinuation { firstContinuation = $0 }
            return [device("SLOW")]
        }
        return [device("FAST")]
    }

    func releaseFirst() {
        firstContinuation?.resume()
        firstContinuation = nil
    }

    private func device(_ id: String) -> MapDevice {
        MapDevice(
            deviceId: id,
            deviceName: nil,
            deviceAddress: nil,
            devicePower: "11",
            latitude: 47,
            longitude: 15
        )
    }
}
