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
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            Log.liveActivity.info("start skipped: Live Activities disabled")
            return
        }

        let content = ActivityContent(
            state: state,
            staleDate: Date().addingTimeInterval(15 * 60)
        )

        if let existing = Activity<ChargeActivityAttributes>.activities
            .first(where: { $0.attributes.sessionID == sessionID }) {
            Log.liveActivity.debug("update existing activity for session=\(sessionID)")
            await existing.update(content)
            return
        }

        for activity in Activity<ChargeActivityAttributes>.activities {
            Log.liveActivity.debug("end previous activity \(activity.attributes.sessionID)")
            await activity.end(nil, dismissalPolicy: .immediate)
        }

        let attributes = ChargeActivityAttributes(
            sessionID: sessionID,
            deviceName: deviceName,
            connectionID: connectionID,
            startedAt: startedAt
        )

        do {
            _ = try Activity.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
            Log.liveActivity.notice("started activity for session=\(sessionID)")
        } catch {
            Log.liveActivity.error("starting activity failed: \(Log.describe(error))")
        }
    }

    func update(state: ChargeActivityAttributes.ContentState) async {
        let activities = Activity<ChargeActivityAttributes>.activities
        guard !activities.isEmpty else {
            Log.liveActivity.debug("update skipped: no activity")
            return
        }
        let content = ActivityContent(
            state: state,
            staleDate: Date().addingTimeInterval(15 * 60)
        )
        Log.liveActivity.debug(
            "update \(activities.count) activity(ies) status=\(state.status) percent=\(state.progressPercent ?? -1)"
        )
        for activity in activities {
            await activity.update(content)
        }
    }

    func end(state: ChargeActivityAttributes.ContentState) async {
        let activities = Activity<ChargeActivityAttributes>.activities
        Log.liveActivity.info("end \(activities.count) activity(ies) status=\(state.status)")
        for activity in activities {
            await activity.end(
                ActivityContent(state: state, staleDate: nil),
                dismissalPolicy: .immediate
            )
        }
    }
}
