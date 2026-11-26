@preconcurrency import ActivityKit
import Foundation

nonisolated final class LiveActivityManager: Sendable {
    static let shared = LiveActivityManager()

    private init() {}

    func startOrUpdate(
        sessionID: String,
        deviceName: String,
        connectionID: String,
        startedAt: Date,
        state: ChargeActivityAttributes.ContentState
    ) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let content = ActivityContent(
            state: state,
            staleDate: Date().addingTimeInterval(15 * 60)
        )

        if let existing = Activity<ChargeActivityAttributes>.activities
            .first(where: { $0.attributes.sessionID == sessionID }) {
            await existing.update(content)
            return
        }

        for activity in Activity<ChargeActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }

        let attributes = ChargeActivityAttributes(
            sessionID: sessionID,
            deviceName: deviceName,
            connectionID: connectionID,
            startedAt: startedAt
        )

        _ = try? Activity.request(
            attributes: attributes,
            content: content,
            pushType: nil
        )
    }

    func update(state: ChargeActivityAttributes.ContentState) async {
        let content = ActivityContent(
            state: state,
            staleDate: Date().addingTimeInterval(15 * 60)
        )
        for activity in Activity<ChargeActivityAttributes>.activities {
            await activity.update(content)
        }
    }

    func end(state: ChargeActivityAttributes.ContentState) async {
        for activity in Activity<ChargeActivityAttributes>.activities {
            await activity.end(
                ActivityContent(state: state, staleDate: nil),
                dismissalPolicy: .immediate
            )
        }
    }
}
