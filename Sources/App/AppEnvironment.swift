import Foundation
import Observation

@Observable
final class AppEnvironment {
    let api: APIClient
    let auth: AuthStore
    let active: ActiveSessionStore
    let map: MapModel
    let charge: ChargeStore

    init() {
        let api = APIClient()
        let auth = AuthStore(api: api)
        let active = ActiveSessionStore()
        self.api = api
        self.auth = auth
        self.active = active
        self.map = MapModel { request in
            try await api.mapDevices(request)
        }
        #if DEBUG
        let authorizationTest = ProcessInfo.processInfo.arguments.contains("-chargeAuthorizationOnly")
        if let raw = ProcessInfo.processInfo.arguments
            .first(where: { $0.hasPrefix("-recoverCharge=") }) {
            let value = raw.replacingOccurrences(of: "-recoverCharge=", with: "")
            let parts = value.split(separator: "|").map(String.init)
            if parts.count == 4, let units = Double(parts[2]) {
                PendingAuthorizationStore().save(PendingAuthorization(
                    intentID: parts[0],
                    connectionID: parts[1].uppercased(),
                    units: units,
                    unitType: parts[3],
                    userName: ""
                ))
                Log.charge.notice("recovery pending authorization seeded pi=\(parts[0])")
            } else {
                Log.charge.error("invalid -recoverCharge argument")
            }
        }
        #else
        let authorizationTest = false
        #endif
        self.charge = ChargeStore(
            api: api,
            auth: auth,
            active: active,
            authorizationTest: authorizationTest
        )
        if authorizationTest {
            Log.charge.notice("authorization-only test mode active")
        }
    }
}
