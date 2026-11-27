import SwiftUI

enum Paging {
    static func nextPage(current: Int, totalPages: Int) -> Int? {
        guard current + 1 < totalPages else { return nil }
        return current + 1
    }
}

enum StatusDescription {
    static func label(_ status: String?) -> String {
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
        case nil: "Unbekannt"
        default: status ?? "Unbekannt"
        }
    }

    static func color(_ status: String?) -> Color {
        switch status {
        case "AVAILABLE", "COMPLETED": .green
        case "CHARGING", "PREPARING", "AUTHORIZED", "RECONNECT": .blue
        case "SUSPENDED_EV", "SUSPENDED_EVSE", "SUSPENDED": .orange
        case "FAULTED", "REJECTED", "EXPIRED": .red
        default: .secondary
        }
    }

    static func isTerminal(_ status: String?) -> Bool {
        ["COMPLETED", "CANCELLED", "EXPIRED", "REJECTED", "FAULTED"].contains(status ?? "")
    }

    /// Transient states such as PREPARING can still accept a start; the backend
    /// validates the final state, so only clearly blocking states disable it.
    static func isAvailable(_ status: String?) -> Bool {
        guard let status else { return true }
        let blocked = [
            "CHARGING", "FAULTED", "UNAVAILABLE", "OCCUPIED", "RESERVED",
            "SUSPENDED_EV", "SUSPENDED_EVSE", "SUSPENDED", "AUTHORIZED",
        ]
        return !blocked.contains(status)
    }
}

struct StatusBadge: View {
    let status: String?

    var body: some View {
        Text(StatusDescription.label(status))
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(StatusDescription.color(status).opacity(0.15), in: Capsule())
            .foregroundStyle(StatusDescription.color(status))
    }
}
