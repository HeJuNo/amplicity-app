import SwiftUI

@main
struct LadePilotApp: App {
    @State private var env = AppEnvironment()

    init() {
        StripePaymentService.configure()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(env)
                .environment(env.auth)
                .task { await env.auth.restore() }
        }
    }
}
