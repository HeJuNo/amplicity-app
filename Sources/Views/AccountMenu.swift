import SwiftUI

struct AccountMenu: View {
    @Environment(AppEnvironment.self) private var env
    @State private var confirmSignOut = false
    @State private var sheet: AccountSheet?

    private enum AccountSheet: String, Identifiable {
        case info
        case settings

        var id: String { rawValue }
    }

    var body: some View {
        Menu {
            if let profile = env.auth.profile {
                Text(profile.displayName)
                if let email = profile.userName {
                    Text(email)
                }
                Divider()
            }
            Button {
                sheet = .info
            } label: {
                Label("Kontoinformationen", systemImage: "person.text.rectangle")
            }
            Button {
                sheet = .settings
            } label: {
                Label("Einstellungen", systemImage: "gearshape")
            }
            Divider()
            Link("Amplicity-Netz", destination: Config.appURL)
            Button("Abmelden", role: .destructive) {
                confirmSignOut = true
            }
        } label: {
            Image(systemName: "person.crop.circle")
        }
        .accessibilityIdentifier("account.menu")
        .accessibilityLabel("Konto")
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .info:
                AccountInfoScreen()
            case .settings:
                SettingsScreen()
            }
        }
        .confirmationDialog("Abmelden?", isPresented: $confirmSignOut) {
            Button("Abmelden", role: .destructive) {
                env.charge.reset()
                env.active.clear()
                env.auth.signOut()
            }
        } message: {
            Text("Eine laufende Ladung läuft am Ladepunkt weiter.")
        }
    }
}
