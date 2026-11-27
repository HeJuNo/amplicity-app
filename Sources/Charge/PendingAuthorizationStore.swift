import Foundation

struct PendingAuthorization: Codable, Equatable {
    let intentID: String
    let connectionID: String
    let units: Double
    let unitType: String
    let userName: String
}

/// Remembers an authorized PaymentIntent when /charge/create fails, so a retry
/// can reuse the existing card authorization instead of creating a new intent.
final class PendingAuthorizationStore {
    private let defaults: UserDefaults
    private let key = "pendingAuthorizedCharge"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var current: PendingAuthorization? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(PendingAuthorization.self, from: data)
    }

    func save(_ value: PendingAuthorization) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
        Log.charge.info(
            "pending authorization saved pi=\(value.intentID) device=\(value.connectionID) units=\(value.units)"
        )
    }

    func clear() {
        if let value = current {
            Log.charge.info("pending authorization cleared pi=\(value.intentID)")
        }
        defaults.removeObject(forKey: key)
    }
}
