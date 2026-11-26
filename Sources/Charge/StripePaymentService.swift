import Foundation
import UIKit
@preconcurrency import StripePaymentSheet
@preconcurrency import StripePayments

enum StripeError: LocalizedError {
    case noViewController
    case canceled
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .noViewController:
            "Die Zahlung kann gerade nicht angezeigt werden."
        case .canceled:
            "Die Zahlung wurde abgebrochen."
        case let .failed(message):
            message
        }
    }
}

@MainActor
enum StripePaymentService {
    static func configure() {
        StripeAPI.defaultPublishableKey = Config.stripePublishableKey
    }

    static func paymentIntentID(fromClientSecret secret: String) -> String? {
        guard secret.hasPrefix("pi_"), let range = secret.range(of: "_secret_") else { return nil }
        return String(secret[..<range.lowerBound])
    }

    static func confirmSavedCard(clientSecret: String, paymentMethodID: String) async throws -> String {
        guard let viewController = topViewController() else { throw StripeError.noViewController }
        guard let intentID = paymentIntentID(fromClientSecret: clientSecret) else {
            throw StripeError.failed("Ungültiger Zahlungsauftrag")
        }

        let params = STPPaymentIntentConfirmParams(clientSecret: clientSecret)
        params.paymentMethodId = paymentMethodID
        params.returnURL = Config.stripeReturnURL

        let context = AuthenticationContext(viewController)
        let (status, _, error) = await STPPaymentHandler.shared().confirmPaymentIntent(
            params: params,
            authenticationContext: context
        )

        switch status {
        case .succeeded:
            return intentID
        case .canceled:
            throw StripeError.canceled
        case .failed:
            throw StripeError.failed(error?.localizedDescription ?? "Zahlung fehlgeschlagen")
        @unknown default:
            throw StripeError.failed("Unbekannter Zahlungsstatus")
        }
    }

    static func presentPaymentSheet(clientSecret: String) async throws -> String {
        guard let viewController = topViewController() else { throw StripeError.noViewController }
        guard let intentID = paymentIntentID(fromClientSecret: clientSecret) else {
            throw StripeError.failed("Ungültiger Zahlungsauftrag")
        }

        var configuration = PaymentSheet.Configuration()
        configuration.merchantDisplayName = "LadePilot"
        configuration.returnURL = Config.stripeReturnURL
        configuration.allowsDelayedPaymentMethods = false

        let sheet = PaymentSheet(paymentIntentClientSecret: clientSecret, configuration: configuration)
        let result = await sheet.present(from: viewController)

        switch result {
        case .completed:
            return intentID
        case .canceled:
            throw StripeError.canceled
        case let .failed(error):
            throw StripeError.failed(error.localizedDescription)
        }
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else {
            return nil
        }
        let window = scene.windows.first(where: \.isKeyWindow) ?? scene.windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

@MainActor
private final class AuthenticationContext: NSObject, STPAuthenticationContext {
    private let viewController: UIViewController

    init(_ viewController: UIViewController) {
        self.viewController = viewController
        super.init()
    }

    func authenticationPresentingViewController() -> UIViewController {
        viewController
    }
}
