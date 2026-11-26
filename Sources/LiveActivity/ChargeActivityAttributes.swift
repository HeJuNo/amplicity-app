import ActivityKit
import Foundation

nonisolated struct ChargeActivityAttributes: ActivityAttributes, Sendable {
    nonisolated struct ContentState: Codable, Hashable, Sendable {
        var status: String
        var progressKWh: Double?
        var progressPercent: Double?
    }

    var sessionID: String
    var deviceName: String
    var connectionID: String
    var startedAt: Date
}
