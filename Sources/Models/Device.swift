import CoreLocation
import Foundation

struct Coordinate: Codable, Equatable {
    let lat: Double
    let lng: Double
}

struct Bounds: Codable, Equatable {
    let northEast: Coordinate
    let southWest: Coordinate
}

struct MapRequest: Codable, Equatable {
    let zoom: Int
    let bounds: Bounds
}

struct MapDevice: Decodable, Identifiable {
    let deviceId: String
    let deviceName: String?
    let deviceAddress: String?
    let devicePower: String?
    let latitude: Double
    let longitude: Double

    var id: String { deviceId }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var powerKW: Double? {
        Double((devicePower ?? "").prefix { $0.isNumber || $0 == "." })
    }
}

struct Connector: Decodable, Identifiable, Equatable {
    let connectorId: Int
    let evseId: String?
    let status: String?

    var id: Int { connectorId }
}

struct TariffStep: Decodable, Equatable {
    let startMinute: Int?
    let price: Double?
}

struct Tariffs: Decodable, Equatable {
    let pricesKwh: [TariffStep]?
    let pricesMinutes: [TariffStep]?
}

struct DeviceMapDetails: Decodable {
    let connectors: [Connector]?
    let pricePerKwh: Double?
    let startFee: Double?
    let deviceCurrency: String?
    let deviceTimeZone: String?
    let tariffs: Tariffs?
}

struct DeviceOwner: Decodable {
    let ownerId: String?
    let accountNumber: String?
    let vatPercentage: Double?
    let defaultOwner: Bool?
}

struct DeviceUISettings: Decodable {
    let showChargeByTime: Bool?
    let selectAmountComponentName: String?
}

struct DeviceInfo: Decodable {
    let deviceId: String
    let deviceName: String?
    let devicePower: String?
    let deviceAddress: String?
    let deviceDescription: String?
    let pricePerMinute: Double?
    let pricePerKwh: Double?
    let preauthorizeAmount: Double?
    let parkingPerMinute: Double?
    let preauthorizeParkingAmount: Double?
    let freeParkingMinutes: Int?
    let minimumTransactionAmount: Double?
    let startFee: Double?
    let deviceIdTag: String?
    let deviceOwner: DeviceOwner?
    let operatingCurrency: String?
    let deviceTimeZone: String?
    let pricePerMinuteNoDiscount: Double?
    let pricePerKwhNoDiscount: Double?
    let lastModified: Date?
    let latitude: Double?
    let longitude: Double?
    let deviceStatus: String?
    let deviceCity: String?
    let deviceCountryCode: String?
    let evseId: String?
    let tariffs: Tariffs?
    let deviceUiSettingsConfigId: String?
    let deviceUiSettings: DeviceUISettings?

    var maxPricePerKwh: Double {
        let prices = (tariffs?.pricesKwh ?? []).compactMap(\.price)
        return prices.max() ?? pricePerKwh ?? 0
    }

    var preauthorizationTotal: Double {
        (preauthorizeAmount ?? 0) + (startFee ?? 0) + (preauthorizeParkingAmount ?? 0)
    }

    func estimatedCost(units: Double) -> Double {
        maxPricePerKwh * units + (startFee ?? 0) + (preauthorizeParkingAmount ?? 0)
    }
}
