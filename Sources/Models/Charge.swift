import Foundation

struct ChargeSession: Decodable, Identifiable {
    let sessionId: String
    let transactionId: Int?
    let customerId: String?
    let consumptionValue: Double?
    let consumptionUnit: String?
    let deviceId: String
    let connectorId: Int?
    let cost: Double?
    let chargeUnit: String?
    let lastStatus: String?
    let authenticationType: String?
    let chargeStartDate: Date?
    let chargeEndDate: Date?
    let rfidSerial: String?
    let meterStartValueWh: Double?
    let meterEndValueWh: Double?
    let startFee: Double?
    let currency: String?
    let idleSeconds: Int?
    let isScheduledBilling: Bool?

    var id: String { sessionId }

    var total: Double {
        (cost ?? 0) + (startFee ?? 0)
    }
}

struct Card: Decodable, Identifiable, Equatable {
    let id: String
    let customerId: String?
    let cardType: String?
    let cardBrand: String?
    let last4: String?
    let expMonth: Int?
    let expYear: Int?
    let paymentProvider: String?
    let preferred: Bool?

    var displayName: String {
        let raw = (cardBrand ?? "").lowercased()
        let known = ["visa", "mastercard", "amex", "american express", "discover",
                     "diners", "diners club", "jcb", "unionpay", "maestro", "cartes bancaires"]
        let label = known.contains(raw) ? raw.capitalized : "Karte"
        return "\(label) •••• \(last4 ?? "????")"
    }
}

struct ChargeIntentRequest: Encodable {
    let deviceId: String
    let units: Double
    let unitType: String
    let promoCode: String?
}

struct ChargeIntentResponse: Decodable {
    let clientToken: String
}

struct CreateChargeRequest: Encodable {
    let nonce: String
    let deviceId: String
    let units: Double
    let unitType: String
    let username: String
    let firstName: String
    let lastName: String
    let companyName: String
    let vatNumber: String
    let address: String
    let postCode: String
    let city: String
    let country: String
    let language: String
    let alternativeEmail: String
    let promoCode: String?
}

struct CreateChargeResponse: Decodable {
    let paymentSuccess: Bool
    let sessionId: String?
}

struct CancelChargeRequest: Encodable {
    let sessionId: String
    let deviceId: String
}

struct SessionValidity: Decodable {
    let valid: Bool
}

struct ChargeProgress: Decodable, Equatable {
    let overallProgressPercentage: Double?
    let progressInKwh: Double?
    let status: String?
    let transactionId: Int?
}
