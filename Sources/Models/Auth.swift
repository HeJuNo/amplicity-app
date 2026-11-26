import Foundation

struct LoginRequest: Encodable {
    let username: String
    let password: String
}

struct LoginResponse: Decodable {
    let bearerToken: String
}

struct TokenRefreshRequest: Encodable {
    let bearerToken: String
}

struct JWTClaims: Decodable {
    struct Authority: Decodable {
        let authority: String
    }

    let exp: TimeInterval
    let sub: String?
    let authorities: [Authority]?
}

struct Profile: Decodable {
    let userName: String?
    let firstName: String?
    let lastName: String?
    let companyName: String?
    let vatNumber: String?
    let address: String?
    let postCode: String?
    let city: String?
    let country: String?
    let language: String?
    let alternativeEmail: String?

    var displayName: String {
        let parts = [firstName, lastName].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? (userName ?? "Konto") : parts.joined(separator: " ")
    }

    func makeCreateRequest(
        nonce: String,
        deviceID: String,
        units: Double,
        unitType: String,
        promoCode: String? = nil
    ) -> CreateChargeRequest {
        CreateChargeRequest(
            nonce: nonce,
            deviceId: deviceID,
            units: units,
            unitType: unitType,
            username: userName ?? "",
            firstName: firstName ?? "",
            lastName: lastName ?? "",
            companyName: companyName ?? "",
            vatNumber: vatNumber ?? "",
            address: address ?? "",
            postCode: postCode ?? "",
            city: city ?? "",
            country: country ?? "",
            language: language ?? "de",
            alternativeEmail: alternativeEmail ?? "",
            promoCode: promoCode
        )
    }
}
