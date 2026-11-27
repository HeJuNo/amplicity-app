import Foundation
import MapKit
import Observation

@Observable
final class MapModel {
    private(set) var devices: [MapDevice] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    var loadDevices: (MapRequest) async throws -> [MapDevice]
    private var generation = 0

    init(loadDevices: @escaping (MapRequest) async throws -> [MapDevice]) {
        self.loadDevices = loadDevices
    }

    func load(region: MKCoordinateRegion) async {
        generation += 1
        let current = generation
        isLoading = true
        defer {
            if current == generation { isLoading = false }
        }

        let request = MapRequestBuilder.request(for: region)
        Log.map.info("map load: zoom=\(request.zoom) generation=\(current)")

        do {
            let result = try await loadDevices(request)
            guard current == generation else {
                Log.map.debug("map result \(current) superseded by \(generation)")
                return
            }
            devices = result
            errorMessage = nil
            Log.map.info("map loaded: devices=\(result.count)")
        } catch {
            guard current == generation else {
                Log.map.debug("map error \(current) superseded by \(generation)")
                return
            }
            Log.map.error("map load failed: \(Log.describe(error))")
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}
