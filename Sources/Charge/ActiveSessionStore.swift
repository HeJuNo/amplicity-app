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
        do {
            return try JSONDecoder().decode(ActiveSession.self, from: data)
        } catch {
            Log.session.error("stored active session cannot be decoded: \(Log.describe(error))")
            return nil
        }
    }

    func save(_ session: ActiveSession) {
        do {
            let data = try JSONEncoder().encode(session)
            defaults.set(data, forKey: key)
            Log.session.info(
                "store active session=\(session.sessionID) device=\(session.connectionID)"
            )
        } catch {
            Log.session.error("saving active session failed: \(Log.describe(error))")
        }
    }

    func clear() {
        if let session = current {
            Log.session.info(
                "clear active session=\(session.sessionID) device=\(session.connectionID)"
            )
        }
        defaults.removeObject(forKey: key)
    }
}
