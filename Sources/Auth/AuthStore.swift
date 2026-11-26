import Foundation
import Observation

@Observable
final class AuthStore {
    private let api: APIClient
    private let keychain: KeychainStore

    private(set) var isSignedIn = false
    private(set) var isRestoring = true
    private(set) var profile: Profile?

    var sessionExpiry: Date? {
        guard let token = keychain.read(), let exp = JWT.claims(from: token)?.exp else { return nil }
        return Date(timeIntervalSince1970: exp)
    }

    var sessionRoles: [String] {
        guard let token = keychain.read() else { return [] }
        return JWT.claims(from: token)?.authorities?.map(\.authority) ?? []
    }

    init(api: APIClient, keychain: KeychainStore = KeychainStore()) {
        self.api = api
        self.keychain = keychain
        api.onUnauthorized = { [weak self] in
            self?.signOut()
        }
    }

    func restore() async {
        defer { isRestoring = false }
        guard let stored = keychain.read() else { return }

        if JWT.isExpired(stored) {
            do {
                let refreshed = try await api.refreshToken(stored)
                try keychain.save(refreshed.bearerToken)
                api.bearerToken = refreshed.bearerToken
            } catch {
                keychain.delete()
                api.bearerToken = nil
                return
            }
        } else {
            api.bearerToken = stored
        }

        do {
            profile = try await api.profile()
            isSignedIn = true
        } catch APIError.http(let statusCode, _, _) where statusCode == 401 {
            signOut()
        } catch {
            // Token is valid; network problems must not discard the session.
            isSignedIn = true
        }
    }

    func signIn(username: String, password: String) async throws {
        let response = try await api.login(username: username, password: password)
        try keychain.save(response.bearerToken)
        api.bearerToken = response.bearerToken
        profile = try? await api.profile()
        isSignedIn = true
    }

    func signOut() {
        keychain.delete()
        api.bearerToken = nil
        profile = nil
        isSignedIn = false
    }
}
