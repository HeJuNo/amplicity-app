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
        Log.auth.info("restore start")
        defer { isRestoring = false }
        guard let stored = keychain.read() else {
            Log.auth.info("restore: no stored token")
            return
        }

        let expired = JWT.isExpired(stored)
        Log.auth.info("restore: stored token present, expired=\(expired)")

        if expired {
            do {
                let refreshed = try await api.refreshToken(stored)
                try keychain.save(refreshed.bearerToken)
                api.bearerToken = refreshed.bearerToken
                Log.auth.info("restore: token refreshed")
            } catch {
                Log.auth.error("restore: token refresh failed: \(Log.describe(error))")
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
            Log.auth.notice("restore: signed in")
        } catch APIError.http(let statusCode, _, _) where statusCode == 401 {
            Log.auth.error("restore: profile returned 401")
            signOut()
        } catch {
            // Token is valid; network problems must not discard the session.
            Log.auth.error("restore: profile failed, keeping session: \(Log.describe(error))")
            isSignedIn = true
        }
    }

    func signIn(username: String, password: String) async throws {
        Log.auth.info("signIn start")
        do {
            let response = try await api.login(username: username, password: password)
            try keychain.save(response.bearerToken)
            api.bearerToken = response.bearerToken
            profile = try? await api.profile()
            isSignedIn = true
            Log.auth.notice("signIn: signed in, profile=\(profile != nil)")
        } catch {
            Log.auth.error("signIn failed: \(Log.describe(error))")
            throw error
        }
    }

    func signOut() {
        Log.auth.notice("signOut")
        keychain.delete()
        api.bearerToken = nil
        profile = nil
        isSignedIn = false
    }
}
