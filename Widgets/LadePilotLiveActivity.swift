import ActivityKit
import SwiftUI
import WidgetKit

@main
struct LadePilotWidgets: WidgetBundle {
    var body: some Widget {
        ChargeLiveActivity()
    }
}

struct ChargeLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ChargeActivityAttributes.self) { context in
            ChargeLockScreenView(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 4) {
                        Image(systemName: "bolt.fill")
                            .foregroundStyle(StatusDescription.color(context.state.status))
                        Text(context.attributes.deviceName)
                            .font(.caption)
                            .lineLimit(1)
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    Text(percentText(context.state.progressPercent))
                        .font(.title3.bold())
                        .monospacedDigit()
                }

                DynamicIslandExpandedRegion(.center) {
                    ProgressView(value: progressValue(context.state.progressPercent))
                        .tint(StatusDescription.color(context.state.status))
                }

                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 10) {
                        Text(StatusDescription.label(context.state.status))
                        Spacer()
                        Text(kwhText(context.state.progressKWh))
                        Text("Seit")
                        Text(context.attributes.startedAt, style: .timer)
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            } compactLeading: {
                Image(systemName: "bolt.fill")
                    .foregroundStyle(StatusDescription.color(context.state.status))
            } compactTrailing: {
                Text(percentText(context.state.progressPercent))
                    .font(.caption2)
                    .monospacedDigit()
            } minimal: {
                Image(systemName: "bolt.fill")
                    .foregroundStyle(StatusDescription.color(context.state.status))
            }
            .keylineTint(StatusDescription.color(context.state.status))
        }
    }
}

private struct ChargeLockScreenView: View {
    let context: ActivityViewContext<ChargeActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.deviceName)
                        .font(.headline)
                        .lineLimit(1)
                    Text(StatusDescription.label(context.state.status))
                        .font(.caption)
                        .foregroundStyle(StatusDescription.color(context.state.status))
                }

                Spacer()

                Text(percentText(context.state.progressPercent))
                    .font(.title2.bold())
                    .monospacedDigit()
            }

            ProgressView(value: progressValue(context.state.progressPercent))
                .tint(StatusDescription.color(context.state.status))

            HStack(spacing: 8) {
                Text(kwhText(context.state.progressKWh))
                Spacer()
                Text("Seit")
                Text(context.attributes.startedAt, style: .timer)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .colorScheme(.dark)
        .activityBackgroundTint(Color.black.opacity(0.85))
        .activitySystemActionForegroundColor(.white)
    }
}

private func progressValue(_ percent: Double?) -> Double {
    min(max((percent ?? 0) / 100, 0), 1)
}

private func percentText(_ percent: Double?) -> String {
    "\(Int((percent ?? 0).rounded())) %"
}

private func kwhText(_ value: Double?) -> String {
    guard let value else { return "– kWh" }
    return String(format: "%.2f kWh", value)
}

