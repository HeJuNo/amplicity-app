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

        do {
            let result = try await loadDevices(MapRequestBuilder.request(for: region))
            guard current == generation else { return }
            devices = result
            errorMessage = nil
        } catch {
            guard current == generation else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}
