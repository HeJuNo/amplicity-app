import MapKit

enum MapRequestBuilder {
    static func request(for region: MKCoordinateRegion) -> MapRequest {
        let longitudeDelta = max(region.span.longitudeDelta, 0.000001)
        let zoom = Int(log2(360.0 / longitudeDelta).rounded())
        let clampedZoom = min(max(zoom, 5), 18)

        let latHalf = region.span.latitudeDelta / 2
        let lngHalf = region.span.longitudeDelta / 2

        return MapRequest(
            zoom: clampedZoom,
            bounds: Bounds(
                northEast: Coordinate(
                    lat: region.center.latitude + latHalf,
                    lng: region.center.longitude + lngHalf
                ),
                southWest: Coordinate(
                    lat: region.center.latitude - latHalf,
                    lng: region.center.longitude - lngHalf
                )
            )
        )
    }
}
