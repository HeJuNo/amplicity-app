import Foundation
import XCTest
@testable import LadePilot

@MainActor
final class ModelDecodingTests: XCTestCase {
    private let decoder = APIClient.makeDecoder()

    func testDecodesChargeSession() throws {
        let json = #"""
        {
          "sessionId": "00000000-0000-0000-0000-000000000001",
          "transactionId": 123,
          "customerId": "test@example.com",
          "consumptionValue": 16258.0,
          "consumptionUnit": "WH",
          "deviceId": "ATGU11",
          "connectorId": 1,
          "cost": 6.34,
          "chargeUnit": "WH",
          "lastStatus": "CANCELLED",
          "authenticationType": "QR",
          "chargeStartDate": "2026-11-26T06:46:08.053+00:00",
          "chargeEndDate": "2026-11-26T13:47:37.950+00:00",
          "rfidSerial": "TEST-RFID",
          "meterStartValueWh": 19692848.0,
          "meterEndValueWh": 19709106.0,
          "startFee": 0.35,
          "currency": "EUR",
          "idleSeconds": 7533,
          "isScheduledBilling": false
        }
        """#

        let session = try decoder.decode(ChargeSession.self, from: Data(json.utf8))
        XCTAssertEqual(session.sessionId, "00000000-0000-0000-0000-000000000001")
        XCTAssertEqual(session.deviceId, "ATGU11")
        XCTAssertEqual(session.connectorId, 1)
        XCTAssertEqual(session.consumptionValue, 16258.0)
        XCTAssertEqual(session.consumptionUnit, "WH")
        XCTAssertEqual(session.cost, 6.34)
        XCTAssertEqual(session.total, 6.69, accuracy: 0.001)
        XCTAssertEqual(session.lastStatus, "CANCELLED")
        XCTAssertEqual(session.chargeStartDate?.timeIntervalSince1970 ?? 0, 1_795_675_568.053, accuracy: 0.001)
        XCTAssertEqual(session.chargeEndDate?.timeIntervalSince1970 ?? 0, 1_795_700_857.95, accuracy: 0.001)
    }

    func testDecodesInvoice() throws {
        let json = #"""
        {
          "createDate": "2026-11-26T13:48:04.451+00:00",
          "fromCompanyId": "mga_tech_gmbh",
          "serial": "TEST-INST",
          "currency": "EUR",
          "description": "Charge session for device ATGU11 billed in KWH",
          "sessionStartDate": "2026-11-26T06:46:08.053+00:00",
          "sessionEndDate": "2026-11-26T13:47:37.950+00:00",
          "sessionTimeZone": "Europe/Vienna",
          "vatPercentage": 20.0,
          "quantity": 16.258,
          "price": 0.39,
          "discount": 0.0,
          "fee": 0.35,
          "total": 6.69,
          "parking": 0.0,
          "startFee": 0.35,
          "minimumTransactionFee": 0.0,
          "language": "de",
          "paymentId": "pi_test",
          "paid": true,
          "id": 12345,
          "invoiceIndex": 1
        }
        """#

        let invoice = try decoder.decode(Invoice.self, from: Data(json.utf8))
        XCTAssertEqual(invoice.id, 12345)
        XCTAssertEqual(invoice.total, 6.69)
        XCTAssertEqual(invoice.vatPercentage, 20.0)
        XCTAssertEqual(invoice.quantity, 16.258)
        XCTAssertTrue(invoice.isPaid)
        XCTAssertEqual(invoice.createDate?.timeIntervalSince1970 ?? 0, 1_795_700_884.451, accuracy: 0.001)
        XCTAssertEqual(invoice.reference, "TEST-INST-12345")
    }

    func testDecodesCards() throws {
        let json = #"""
        [{
          "id": "pm_test1",
          "customerId": "cus_test",
          "cardType": "debit",
          "cardBrand": "mastercard",
          "last4": "4242",
          "expMonth": 12,
          "expYear": 2030,
          "paymentProvider": "STRIPE",
          "preferred": false
        }]
        """#

        let cards = try decoder.decode([Card].self, from: Data(json.utf8))
        XCTAssertEqual(cards.count, 1)
        XCTAssertEqual(cards[0].displayName, "Mastercard •••• 4242")
        XCTAssertEqual(cards[0].preferred, false)
    }

    func testUnknownCardBrandUsesGenericLabel() throws {
        let json = #"{"id":"pm_test2","cardBrand":"19120","cardType":"AT","last4":"9999","preferred":false}"#
        let card = try decoder.decode(Card.self, from: Data(json.utf8))
        XCTAssertEqual(card.displayName, "Karte •••• 9999")
    }

    func testDecodesDeviceAndComputesPrices() throws {
        let json = #"""
        {
          "deviceId": "ATGU11-2",
          "deviceName": "Technopark Raaba - Parkplatz TPR 7",
          "devicePower": "11",
          "deviceAddress": "Johann Schreiner Straße 3, 8074 Raaba\n",
          "deviceDescription": null,
          "pricePerMinute": 0.09,
          "pricePerKwh": 0.39,
          "preauthorizeAmount": 29.65,
          "parkingPerMinute": null,
          "preauthorizeParkingAmount": null,
          "freeParkingMinutes": 0,
          "minimumTransactionAmount": null,
          "startFee": 0.35,
          "deviceIdTag": "ATGU112024",
          "deviceOwner": {"ownerId": "mga_tech_gmbh", "accountNumber": null, "vatPercentage": 20.0, "defaultOwner": true},
          "operatingCurrency": "EUR",
          "deviceTimeZone": "Europe/Vienna",
          "pricePerMinuteNoDiscount": null,
          "pricePerKwhNoDiscount": null,
          "lastModified": "2026-11-18T20:45:53.786Z",
          "latitude": 47.0282934,
          "longitude": 15.4870087,
          "deviceStatus": "AVAILABLE",
          "deviceCity": "Raaba",
          "deviceCountryCode": "AT",
          "evseId": "AT*MGA*EATGU00112",
          "tariffs": {
            "pricesKwh": [{"startMinute": 0, "price": 0.39}],
            "pricesMinutes": [{"startMinute": 0, "price": 0.09}]
          },
          "deviceUiSettingsConfigId": "no_minutes",
          "deviceUiSettings": {"showChargeByTime": false, "selectAmountComponentName": "slider"}
        }
        """#

        let device = try decoder.decode(DeviceInfo.self, from: Data(json.utf8))
        XCTAssertEqual(device.deviceId, "ATGU11-2")
        XCTAssertEqual(device.deviceStatus, "AVAILABLE")
        XCTAssertEqual(device.maxPricePerKwh, 0.39, accuracy: 0.0001)
        XCTAssertEqual(device.preauthorizationTotal, 30.0, accuracy: 0.0001)
        XCTAssertEqual(device.estimatedCost(units: 10), 4.25, accuracy: 0.0001)
    }

    func testChargeIdentifierKeepsRequestedConnector() {
        XCTAssertEqual(ChargeIdentifier.fullID(from: "ATGU11-2"), "ATGU11-2")
        XCTAssertEqual(ChargeIdentifier.fullID(from: "atgu11"), "ATGU11-1")
        XCTAssertNil(ChargeIdentifier.fullID(from: "https://app.amplicity.eu/charge/ATGU11-2"))
    }

    func testDecodesMapDevices() throws {
        let json = #"""
        [
          {"deviceId":"ATGR2","deviceName":"Hotel Süd Tiefgarage","deviceAddress":"Stemmerweg 10, 8054 Graz","devicePower":"11","latitude":47.0248082,"longitude":15.3986144},
          {"deviceId":"ATGR3","deviceName":"TOMO-TEC Immo GmbH","deviceAddress":"Liebenauer Hauptstraße 320a, 8041 Graz","devicePower":"22","latitude":47.0186669,"longitude":47.0186669}
        ]
        """#

        let devices = try decoder.decode([MapDevice].self, from: Data(json.utf8))
        XCTAssertEqual(devices.count, 2)
        XCTAssertEqual(devices[0].deviceName, "Hotel Süd Tiefgarage")
        XCTAssertEqual(devices[1].powerKW, 22)
    }

    func testDecodesMapDetailsWithConnectors() throws {
        let json = #"""
        {
          "connectors": [
            {"connectorId": 1, "evseId": "AT*MGA*EATGR00021", "status": "AVAILABLE"},
            {"connectorId": 2, "evseId": "AT*MGA*EATGR00022", "status": "CHARGING"}
          ],
          "pricePerKwh": 0.48,
          "startFee": 0.35,
          "deviceCurrency": "EUR",
          "deviceTimeZone": "Europe/Vienna",
          "tariffs": {
            "pricesKwh": [{"startMinute": 0, "price": 0.48}],
            "pricesMinutes": [{"startMinute": 0, "price": 0.08}]
          }
        }
        """#

        let details = try decoder.decode(DeviceMapDetails.self, from: Data(json.utf8))
        XCTAssertEqual(details.connectors?.count, 2)
        XCTAssertEqual(details.connectors?[1].status, "CHARGING")
        XCTAssertEqual(details.pricePerKwh, 0.48)
    }

    func testDecodesErrorBody() throws {
        let json = #"{"status":"BAD_REQUEST","statusCode":400,"timestamp":"26-11-2026 22:08:32","message":"Credentials are invalid"}"#
        let body = try decoder.decode(APIErrorBody.self, from: Data(json.utf8))
        XCTAssertEqual(body.statusCode, 400)
        XCTAssertEqual(body.message, "Credentials are invalid")
    }

    func testProfileBuildsCreateChargeRequest() throws {
        let json = #"""
        {
          "userName": "u@example.com",
          "firstName": "Alex",
          "lastName": "Test",
          "companyName": null,
          "vatNumber": null,
          "address": "Teststraße 1",
          "postCode": "8010",
          "city": "Graz",
          "country": "Österreich",
          "language": "de",
          "alternativeEmail": null
        }
        """#

        let profile = try decoder.decode(Profile.self, from: Data(json.utf8))
        let request = profile.makeCreateRequest(
            nonce: "pi_test",
            deviceID: "ATGU11-2",
            units: 0,
            unitType: "KWH"
        )

        XCTAssertEqual(request.nonce, "pi_test")
        XCTAssertEqual(request.deviceId, "ATGU11-2")
        XCTAssertEqual(request.units, 0)
        XCTAssertEqual(request.unitType, "KWH")
        XCTAssertEqual(request.username, "u@example.com")
        XCTAssertEqual(request.companyName, "")
        XCTAssertEqual(request.language, "de")
        XCTAssertEqual(request.alternativeEmail, "u@example.com")
    }

    func testProfilePrefersValidAlternativeEmail() throws {
        let json = #"""
        {
          "userName": "u@example.com",
          "alternativeEmail": "invoice@example.com"
        }
        """#

        let profile = try decoder.decode(Profile.self, from: Data(json.utf8))
        let request = profile.makeCreateRequest(
            nonce: "pi_test",
            deviceID: "ATGU3-1",
            units: 3,
            unitType: "KWH"
        )

        XCTAssertEqual(request.alternativeEmail, "invoice@example.com")
    }

    func testDecodesChargeProgress() throws {
        let json = #"{"overallProgressPercentage":42.5,"progressInKwh":4.2,"status":"CHARGING","transactionId":99}"#
        let progress = try decoder.decode(ChargeProgress.self, from: Data(json.utf8))
        XCTAssertEqual(progress.overallProgressPercentage, 42.5)
        XCTAssertEqual(progress.progressInKwh, 4.2)
        XCTAssertEqual(progress.status, "CHARGING")
    }
}
