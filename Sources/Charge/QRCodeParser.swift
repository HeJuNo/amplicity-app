import Foundation

enum QRCodeParser {
    static func deviceID(from payload: String) -> String? {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 200 else { return nil }

        if let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            guard url.host?.lowercased() == "app.amplicity.eu" else { return nil }
            let parts = url.pathComponents.filter { $0 != "/" }
            guard parts.count == 2, parts[0].lowercased() == "charge" else { return nil }
            return normalized(parts[1])
        }

        return normalized(trimmed)
    }

    static func normalized(_ raw: String) -> String? {
        let candidate = raw.uppercased()
        guard candidate.range(of: #"^[A-Z0-9]{2,20}(-[0-9]{1,2})?$"#, options: .regularExpression) != nil else {
            return nil
        }
        return candidate
    }
}

enum ChargeIdentifier {
    /// A bare device id addresses connector 1.
    static func fullID(from raw: String) -> String? {
        guard let normalized = QRCodeParser.normalized(raw) else { return nil }
        return normalized.contains("-") ? normalized : normalized + "-1"
    }
}
