import Foundation
import Observation

@Observable
final class AuthStore {
    private struct Credentials: Codable {
        let username: String
        let password: String
    }

    private enum Renewal: Sendable {
        case renewed, rejected, unavailable
    }

    private let api: APIClient
    private let keychain: KeychainStore
    private let credentialsKeychain: KeychainStore
    private var renewalTask: Task<Renewal, Never>?
    private var isRecovering = false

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
        self.credentialsKeychain = KeychainStore(
            service: keychain.service,
            account: "credentials",
            accessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        )
        api.onUnauthorized = { [weak self] in
            self?.handleUnauthorized()
        }
    }

    func restore() async {
        Log.auth.info("restore start")
        defer { isRestoring = false }

        if let stored = keychain.read(), !JWT.isExpired(stored) {
            api.bearerToken = stored
        } else {
            // The API only refreshes tokens that are still valid, so a session
            // that sat longer than the token lifetime needs a fresh login.
            switch await renewSession() {
            case .renewed:
                break
            case .rejected:
                signOut()
                return
            case .unavailable:
                Log.auth.error("restore: silent login failed")
                return
            }
        }

        do {
            profile = try await api.profile()
            isSignedIn = true
            Log.auth.notice("restore: signed in")
        } catch APIError.http(let statusCode, _, _) where statusCode == 401 {
            Log.auth.error("restore: profile returned 401")
            switch await renewSession() {
            case .renewed:
                if let profile = try? await api.profile() {
                    self.profile = profile
                    isSignedIn = true
                } else {
                    signOut()
                }
            case .rejected:
                signOut()
            case .unavailable:
                break
            }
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
            saveCredentials(username: username, password: password)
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
        renewalTask?.cancel()
        renewalTask = nil
        keychain.delete()
        credentialsKeychain.delete()
        api.bearerToken = nil
        profile = nil
        isSignedIn = false
    }

    private func saveCredentials(username: String, password: String) {
        guard let data = try? JSONEncoder().encode(Credentials(username: username, password: password))
        else { return }
        try? credentialsKeychain.save(String(decoding: data, as: UTF8.self))
    }

    private func handleUnauthorized() {
        guard !isRestoring, !isRecovering else { return }
        Log.auth.notice("unauthorized response")
        isRecovering = true
        Task {
            defer { isRecovering = false }
            switch await renewSession() {
            case .renewed:
                profile = try? await api.profile()
                isSignedIn = true
            case .rejected:
                signOut()
            case .unavailable:
                Log.auth.error("unauthorized: silent login failed")
            }
        }
    }

    private func renewSession() async -> Renewal {
        if let renewalTask { return await renewalTask.value }

        let task = Task {
            guard let raw = credentialsKeychain.read(),
                  let data = raw.data(using: .utf8),
                  let credentials = try? JSONDecoder().decode(Credentials.self, from: data)
            else {
                Log.auth.info("renew: no saved credentials")
                return Renewal.rejected
            }

            do {
                let response = try await api.login(
                    username: credentials.username,
                    password: credentials.password
                )
                guard !Task.isCancelled else { return Renewal.rejected }
                try keychain.save(response.bearerToken)
                api.bearerToken = response.bearerToken
                Log.auth.notice("renew: signed in again with saved credentials")
                return .renewed
            } catch APIError.http(let statusCode, _, _) where statusCode == 400 || statusCode == 401 {
                Log.auth.error("renew: saved credentials rejected (\(statusCode))")
                credentialsKeychain.delete()
                keychain.delete()
                return .rejected
            } catch {
                Log.auth.error("renew: failed: \(Log.describe(error))")
                return .unavailable
            }
        }
        renewalTask = task
        let result = await task.value
        renewalTask = nil
        return result
    }
}
