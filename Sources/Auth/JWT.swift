import Foundation

enum JWT {
    static func claims(from token: String) -> JWTClaims? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }

        var base64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64 += "=" }

        guard let data = Data(base64Encoded: base64) else { return nil }
        return try? JSONDecoder().decode(JWTClaims.self, from: data)
    }

    static func isExpired(_ token: String, now: Date = Date(), leeway: TimeInterval = 60) -> Bool {
        guard let exp = claims(from: token)?.exp else { return true }
        return Date(timeIntervalSince1970: exp - leeway) <= now
    }
}
