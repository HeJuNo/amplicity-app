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
        self.charge = ChargeStore(api: api, auth: auth, active: active)
    }
}
