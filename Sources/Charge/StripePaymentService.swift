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
        let mode = Config.stripePublishableKey.hasPrefix("pk_live_") ? "live" : "test"
        Log.stripe.info("configure: Stripe publishable key mode=\(mode)")
    }

    static func paymentIntentID(fromClientSecret secret: String) -> String? {
        guard secret.hasPrefix("pi_"), let range = secret.range(of: "_secret_") else {
            Log.stripe.error("invalid PaymentIntent client secret format")
            return nil
        }
        return String(secret[..<range.lowerBound])
    }

    /// A retry can get the same PaymentIntent back after a failed /charge/create.
    /// If it is already authorized, reuse it instead of opening PaymentSheet again.
    static func authorizedIntentID(clientSecret: String) async -> String? {
        guard let intentID = paymentIntentID(fromClientSecret: clientSecret),
              let retrieved = try? await STPAPIClient.shared.retrievePaymentIntent(
                  withClientSecret: clientSecret
              ),
              isAuthorized(retrieved.status)
        else {
            return nil
        }
        Log.stripe.notice(
            "intent already authorized pi=\(intentID) status=\(String(describing: retrieved.status))"
        )
        return intentID
    }

    static func presentPaymentSheet(clientSecret: String) async throws -> String {
        guard let viewController = topViewController() else {
            Log.stripe.error("payment sheet: no presenting view controller")
            throw StripeError.noViewController
        }
        guard let intentID = paymentIntentID(fromClientSecret: clientSecret) else {
            throw StripeError.failed("Ungültiger Zahlungsauftrag")
        }

        var configuration = PaymentSheet.Configuration()
        configuration.merchantDisplayName = "LadePilot"
        configuration.returnURL = Config.stripeReturnURL
        configuration.allowsDelayedPaymentMethods = false

        Log.stripe.info(
            "payment sheet: presenting pi=\(intentID) return=\(Config.stripeReturnURL)"
        )
        let sheet = PaymentSheet(paymentIntentClientSecret: clientSecret, configuration: configuration)
        let result = await sheet.present(from: viewController)

        switch result {
        case .completed:
            Log.stripe.notice("payment sheet completed pi=\(intentID)")
            return intentID
        case .canceled:
            Log.stripe.info("payment sheet canceled pi=\(intentID)")
            throw StripeError.canceled
        case let .failed(error):
            Log.stripe.error(
                "payment sheet failed pi=\(intentID): \(Log.describe(error))"
            )
            // The sheet can fail because the intent was already authorized by
            // an earlier attempt; continue with that intent instead of failing.
            if let retrieved = try? await STPAPIClient.shared.retrievePaymentIntent(
                withClientSecret: clientSecret
            ) {
                Log.stripe.info(
                    "payment sheet: retrieved intent status=\(String(describing: retrieved.status))"
                )
                if isAuthorized(retrieved.status) {
                    Log.stripe.notice(
                        "payment sheet: intent already authorized, continuing pi=\(intentID)"
                    )
                    return intentID
                }
            }
            throw StripeError.failed(error.localizedDescription)
        }
    }

    static func isAuthorized(_ status: STPPaymentIntentStatus) -> Bool {
        status == .requiresCapture || status == .succeeded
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
