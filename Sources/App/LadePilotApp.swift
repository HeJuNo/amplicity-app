import StripePaymentSheet
import SwiftUI

@main
struct LadePilotApp: App {
    @State private var env = AppEnvironment()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        StripePaymentService.configure()
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        Log.app.notice(
            "Start LadePilot \(version) (\(build)) · iOS \(ProcessInfo.processInfo.operatingSystemVersionString) · \(Locale.current.identifier)"
        )
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(env)
                .environment(env.auth)
                .task { await env.auth.restore() }
                .onChange(of: scenePhase) { _, phase in
                    Log.app.info("scene phase \(String(describing: phase))")
                }
                .onOpenURL { url in
                    Log.app.info("URL callback: scheme=\(url.scheme ?? "-") host=\(url.host ?? "-")")
                    let handled = StripeAPI.handleURLCallback(with: url)
                    Log.app.info("Stripe URL callback handled=\(handled)")
                }
        }
    }
}
