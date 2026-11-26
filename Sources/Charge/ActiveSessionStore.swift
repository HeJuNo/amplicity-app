import Foundation

struct ActiveSession: Codable, Equatable {
    let sessionID: String
    let connectionID: String
    let startedAt: Date
}

final class ActiveSessionStore {
    private let defaults: UserDefaults
    private let key = "activeSession"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var current: ActiveSession? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(ActiveSession.self, from: data)
    }

    func save(_ session: ActiveSession) {
        guard let data = try? JSONEncoder().encode(session) else { return }
        defaults.set(data, forKey: key)
    }

    func clear() {
        defaults.removeObject(forKey: key)
    }
}
