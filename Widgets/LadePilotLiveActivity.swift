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
                            .foregroundStyle(statusColor(context.state.status))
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
                        .tint(statusColor(context.state.status))
                }

                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 10) {
                        Text(statusLabel(context.state.status))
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
                    .foregroundStyle(statusColor(context.state.status))
            } compactTrailing: {
                Text(percentText(context.state.progressPercent))
                    .font(.caption2)
                    .monospacedDigit()
            } minimal: {
                Image(systemName: "bolt.fill")
                    .foregroundStyle(statusColor(context.state.status))
            }
            .keylineTint(statusColor(context.state.status))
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
                    Text(statusLabel(context.state.status))
                        .font(.caption)
                        .foregroundStyle(statusColor(context.state.status))
                }

                Spacer()

                Text(percentText(context.state.progressPercent))
                    .font(.title2.bold())
                    .monospacedDigit()
            }

            ProgressView(value: progressValue(context.state.progressPercent))
                .tint(statusColor(context.state.status))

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

private func statusColor(_ status: String) -> Color {
    switch status {
    case "COMPLETED", "AVAILABLE": .green
    case "CHARGING", "PREPARING", "AUTHORIZED", "RECONNECT": .blue
    case "SUSPENDED_EV", "SUSPENDED_EVSE", "SUSPENDED": .orange
    case "FAULTED", "REJECTED", "EXPIRED", "CANCELLED": .red
    default: .secondary
    }
}

private func statusLabel(_ status: String) -> String {
    switch status {
    case "AVAILABLE": "Frei"
    case "CHARGING": "Lädt"
    case "OCCUPIED": "Belegt"
    case "PREPARING": "Startet"
    case "AUTHORIZED": "Autorisiert"
    case "SUSPENDED_EV", "SUSPENDED_EVSE", "SUSPENDED": "Pausiert"
    case "COMPLETED": "Abgeschlossen"
    case "CANCELLED": "Beendet"
    case "EXPIRED": "Abgelaufen"
    case "REJECTED": "Abgelehnt"
    case "FAULTED": "Fehler"
    case "RECONNECT": "Verbinde"
    default: status
    }
}
