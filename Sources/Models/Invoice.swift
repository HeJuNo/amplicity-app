import Foundation

struct InvoiceParty: Decodable {
    let companyName: String?
    let vatNumber: String?
    let firstName: String?
    let lastName: String?
    let address: String?
    let city: String?
    let postCode: String?
    let region: String?
    let country: String?
    let email: String?
    let phoneNumber: String?
    let additionalInfo: String?
    let alternativeEmail: String?
}

struct Invoice: Decodable, Identifiable {
    let id: Int
    let createDate: Date?
    let serial: String?
    let description: String?
    let currency: String?
    let total: Double
    let paid: Bool?
    let vatPercentage: Double?
    let quantity: Double?
    let price: Double?
    let fee: Double?
    let startFee: Double?
    let parking: Double?
    let discount: Double?
    let minimumTransactionFee: Double?
    let sessionStartDate: Date?
    let sessionEndDate: Date?
    let paymentId: String?
    let invoiceIndex: Int?
    let from: InvoiceParty?
    let to: InvoiceParty?

    var isPaid: Bool { paid ?? false }

    var reference: String {
        if let serial, !serial.isEmpty { return "\(serial)-\(id)" }
        return String(id)
    }
}
