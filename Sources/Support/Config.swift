import Foundation

enum Config {
    static let apiBaseURL = URL(string: "https://api.amplicity.eu")!
    static let webSocketURL = URL(string: "wss://api.amplicity.eu/ws")!
    static let appURL = URL(string: "https://app.amplicity.eu")!
    static let termsURL = URL(string: "https://amplicity.eu/en/terms-of-service")!
    static let stripePublishableKey = "pk_live_51JqudlDtoLigUIf0lw11HzNWbAr4zvuvIMJyxAUBiO9g8EvorQig65kHXawsJp5h42XoVpzKAL4eyWSfmisVg4D800kbqNiqwx"
    static let stripeReturnURL = "ladepilot://stripe-redirect"
}
